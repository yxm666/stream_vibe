import Foundation

/// Central registry for terminal adapters.
/// Adapters register themselves with their capabilities, and the registry
/// routes operations to the right backend.
@MainActor
final class AdapterRegistry {
    static let shared = AdapterRegistry()

    private struct Entry {
        let adapter: any TerminalAdapter
        let capabilities: TerminalCapability
    }

    private var entries: [Entry] = []

    private init() {}

    // MARK: - Registration

    /// Register an adapter with its declared capabilities.
    func register(_ adapter: some TerminalAdapter, capabilities: TerminalCapability) {
        // Replace existing adapter of the same type
        entries.removeAll { $0.adapter.terminalType == adapter.terminalType }
        entries.append(Entry(adapter: adapter, capabilities: capabilities))
    }

    /// Unregister an adapter by terminal type.
    func unregister(_ type: TerminalType) {
        entries.removeAll { $0.adapter.terminalType == type }
    }

    // MARK: - Discovery

    /// Get all registered adapters.
    var adapters: [any TerminalAdapter] {
        entries.map(\.adapter)
    }

    /// Get capabilities for a specific terminal type.
    func capabilities(for type: TerminalType) -> TerminalCapability {
        entries.first(where: { $0.adapter.terminalType == type })?.capabilities ?? []
    }

    /// Check if a terminal type is registered.
    func isRegistered(_ type: TerminalType) -> Bool {
        entries.contains { $0.adapter.terminalType == type }
    }

    /// Find the adapter for a given session.
    func adapter(for session: Session) -> (any TerminalAdapter)? {
        entries.first(where: { $0.adapter.terminalType == session.terminalType })?.adapter
    }

    /// Get all sessions from all registered adapters.
    func discoverAllSessions() async -> [Session] {
        await withTaskGroup(of: [Session].self) { group in
            for entry in entries {
                group.addTask {
                    await entry.adapter.discoverSessions()
                }
            }
            var all: [Session] = []
            for await sessions in group {
                all.append(contentsOf: sessions)
            }
            return all
        }
    }

    // MARK: - Auto-detection

    /// Scan for available terminals and register built-in adapters.
    func autoDiscover() {
        // CLI-based terminals
        if Self.isInPath("wezterm") {
            register(WezTermAdapter(), capabilities: WezTermAdapter.capabilities)
        }
        if Self.isInPath("tmux") {
            register(TmuxAdapter(), capabilities: TmuxAdapter.capabilities)
        }

        // GUI terminals
        if Self.isAppInstalled("Ghostty") {
            register(GhosttyAdapter(), capabilities: GhosttyAdapter.capabilities)
        }
        if Self.isAppInstalled("iTerm2") {
            register(ITerm2Adapter(), capabilities: ITerm2Adapter.capabilities)
        }
        if Self.isAppInstalled("Warp") {
            register(WarpAdapter(), capabilities: WarpAdapter.capabilities)
        }

        // Editor terminals
        if Self.isAppInstalled("Visual Studio Code") || Self.isAppInstalled("VSCode") {
            register(VSCursorAdapter(terminalType: .vscode, appName: "Visual Studio Code"),
                     capabilities: VSCursorAdapter.capabilities)
        }
        if Self.isAppInstalled("Cursor") {
            register(VSCursorAdapter(terminalType: .cursor, appName: "Cursor"),
                     capabilities: VSCursorAdapter.capabilities)
        }
    }

    // MARK: - Helpers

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
