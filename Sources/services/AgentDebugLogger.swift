import Foundation

enum AgentDebugLogger {
    static var baseDirectory: URL = AppSupportPaths.baseDirectory

    private static var logURL: URL {
        baseDirectory.appendingPathComponent("debug.log", isDirectory: false)
    }

    static func log(_ message: String) {
        let timestamp = ISO8601DateFormatter().string(from: .now)
        let line = "[\(timestamp)] \(message)\n"

        do {
            try FileManager.default.createDirectory(
                at: logURL.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )

            guard let data = line.data(using: .utf8) else { return }

            if !FileManager.default.fileExists(atPath: logURL.path) {
                try data.write(to: logURL, options: .atomic)
                return
            }

            let handle = try FileHandle(forWritingTo: logURL)
            defer { try? handle.close() }
            try handle.seekToEnd()
            try handle.write(contentsOf: data)
        } catch {
            NSLog("StreamVibe: failed to write debug log: \(error.localizedDescription)")
        }
    }
}
