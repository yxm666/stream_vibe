import Foundation

/// Aggregates multiple TerminalAdapter instances into a unified session view.
final class CompositeAdapter {
    private let adapters: [any TerminalAdapter]
    private(set) var allSessions: [Session] = []

    init(adapters: [any TerminalAdapter]) {
        self.adapters = adapters
    }

    /// Convenience factory: auto-detect available terminals
    static func autoDetect() -> Self {
        var detected: [any TerminalAdapter] = []
        if isInPath("wezterm") { detected.append(WezTermAdapter()) }
        if isInPath("tmux") { detected.append(TmuxAdapter()) }
        if isAppInstalled("Ghostty") { detected.append(GhosttyAdapter()) }
        return self.init(adapters: detected)
    }

    /// Refresh all sessions from all adapters.
    func refreshAll() async {
        let results = await withTaskGroup(of: [(any TerminalAdapter, [Session])].self) { group in
            var collected: [(any TerminalAdapter, [Session])] = []
            for adapter in adapters {
                group.addTask {
                    let sessions = await adapter.discoverSessions()
                    return [(adapter, sessions)]
                }
            }
            for await batch in group {
                collected.append(contentsOf: batch)
            }
            return collected
        }

        allSessions = results.flatMap { $0.1 }
    }

    /// Find session by ID across all adapters.
    func findSession(id: String) -> Session? {
        allSessions.first { $0.id == id }
    }

    /// Get the adapter responsible for a session.
    func adapter(for session: Session) -> (any TerminalAdapter)? {
        adapters.first { $0.terminalType == session.terminalType }
    }

    private static func isInPath(_ command: String) -> Bool {
        let process = Process()
        process.executableURL = URL(filePath: "/usr/bin/env")
        process.arguments = ["which", command]
        process.standardOutput = Pipe()
        try? process.run()
        process.waitUntilExit()
        return process.terminationStatus == 0
    }

    private static func isAppInstalled(_ appName: String) -> Bool {
        FileManager.default.fileExists(atPath: "/Applications/\(appName).app")
            || FileManager.default.fileExists(atPath: NSHomeDirectory() + "/Applications/\(appName).app")
    }
}
