import Foundation

/// Appends action responses to a JSONL outbox for external helpers to consume.
final class AgentResponseWriter {
    let outboxURL: URL

    init(baseDirectory: URL = AppSupportPaths.baseDirectory) {
        self.outboxURL = baseDirectory.appendingPathComponent("bridge-outbox.jsonl", isDirectory: false)
    }

    func write(_ response: AgentBridgeResponse) {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        encoder.dateEncodingStrategy = .iso8601

        do {
            try FileManager.default.createDirectory(
                at: outboxURL.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            let payload = try encoder.encode(response)
            guard let line = String(data: payload, encoding: .utf8) else { return }

            if !FileManager.default.fileExists(atPath: outboxURL.path) {
                FileManager.default.createFile(atPath: outboxURL.path, contents: nil)
            }

            let handle = try FileHandle(forWritingTo: outboxURL)
            defer { try? handle.close() }
            try handle.seekToEnd()
            if let data = "\(line)\n".data(using: .utf8) {
                try handle.write(contentsOf: data)
            }
        } catch {
            NSLog("ClaudeIsland: failed to write response outbox: \(error.localizedDescription)")
        }
    }
}
