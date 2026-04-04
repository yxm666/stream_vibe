import Darwin
import Foundation

enum AppSupportPaths {
    private static let applicationSupportDirectory: URL = {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support", isDirectory: true)
        return appSupport
    }()

    static func baseDirectory(named appFolderName: String) -> URL {
        applicationSupportDirectory.appendingPathComponent(appFolderName, isDirectory: true)
    }

    static let baseDirectory = baseDirectory(named: "StreamVibe")
}

/// Minimal Unix domain socket server for agent lifecycle events.
final class AgentBridgeServer {
    let socketURL: URL
    var onMessage: ((AgentBridgeMessage) -> Void)?

    private static let fractionalFormatter: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter
    }()

    private static let basicFormatter: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        return formatter
    }()

    private var listenFD: Int32 = -1
    private var acceptTask: Task<Void, Never>?

    init(baseDirectory: URL = AppSupportPaths.baseDirectory) {
        self.socketURL = baseDirectory.appendingPathComponent("agent-bridge.sock", isDirectory: false)
    }

    func start() {
        guard listenFD == -1 else { return }

        do {
            try FileManager.default.createDirectory(at: socketURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? FileManager.default.removeItem(at: socketURL)
            AgentDebugLogger.log("bridge.start socket=\(socketURL.path)")

            let fd = socket(AF_UNIX, SOCK_STREAM, 0)
            guard fd >= 0 else { throw POSIXError(.EIO) }

            var address = sockaddr_un()
            address.sun_len = UInt8(MemoryLayout<sockaddr_un>.size)
            address.sun_family = sa_family_t(AF_UNIX)

            let pathBytes = Array(socketURL.path.utf8)
            let maxLength = MemoryLayout.size(ofValue: address.sun_path)
            guard pathBytes.count < maxLength else {
                close(fd)
                throw CocoaError(.fileWriteInvalidFileName)
            }

            withUnsafeMutableBytes(of: &address.sun_path) { rawBuffer in
                rawBuffer.initializeMemory(as: UInt8.self, repeating: 0)
                rawBuffer.baseAddress?.copyMemory(from: pathBytes, byteCount: pathBytes.count)
            }

            let addressLength = socklen_t(MemoryLayout.size(ofValue: address))
            let bindResult = withUnsafePointer(to: &address) { pointer in
                pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { sockaddrPointer in
                    bind(fd, sockaddrPointer, addressLength)
                }
            }
            guard bindResult == 0 else {
                close(fd)
                throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
            }

            guard listen(fd, 8) == 0 else {
                close(fd)
                throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
            }

            listenFD = fd
            acceptTask = Task.detached(priority: .background) { [weak self] in
                await self?.acceptLoop()
            }
        } catch {
            AgentDebugLogger.log("bridge.start.error \(error.localizedDescription)")
            NSLog("StreamVibe: failed to start bridge server: \(error.localizedDescription)")
        }
    }

    func stop() {
        AgentDebugLogger.log("bridge.stop")
        acceptTask?.cancel()
        acceptTask = nil

        if listenFD >= 0 {
            close(listenFD)
            listenFD = -1
        }

        try? FileManager.default.removeItem(at: socketURL)
    }

    deinit {
        stop()
    }

    private func acceptLoop() async {
        while !Task.isCancelled, listenFD >= 0 {
            let clientFD = accept(listenFD, nil, nil)
            if clientFD < 0 {
                if errno == EINTR { continue }
                if errno == EBADF { break }
                continue
            }

            let payload = readAll(from: clientFD)
            close(clientFD)
            AgentDebugLogger.log("bridge.accept bytes=\(payload.count)")
            handle(payload: payload)
        }
    }

    private func readAll(from fd: Int32) -> Data {
        var buffer = [UInt8](repeating: 0, count: 4096)
        var data = Data()

        while true {
            let count = recv(fd, &buffer, buffer.count, 0)
            if count <= 0 { break }
            data.append(buffer, count: count)
        }

        return data
    }

    private func handle(payload: Data) {
        guard let text = String(data: payload, encoding: .utf8) else { return }
        AgentDebugLogger.log("bridge.payload \(text.replacingOccurrences(of: "\n", with: "\\n"))")

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            let value = try container.decode(String.self)

            if let date = Self.fractionalFormatter.date(from: value) ?? Self.basicFormatter.date(from: value) {
                return date
            }

            throw DecodingError.dataCorruptedError(
                in: container,
                debugDescription: "Unsupported ISO8601 date: \(value)"
            )
        }

        for line in text.split(whereSeparator: \.isNewline) {
            do {
                let message = try decoder.decode(AgentBridgeMessage.self, from: Data(line.utf8))
                AgentDebugLogger.log("bridge.message type=\(message.type.rawValue) run=\(message.runID)")
                onMessage?(message)
                AgentDebugLogger.log("bridge.dispatched run=\(message.runID)")
            } catch {
                AgentDebugLogger.log("bridge.decode.error \(error.localizedDescription)")
                NSLog("StreamVibe: failed to decode bridge message: \(error.localizedDescription)")
            }
        }
    }
}
