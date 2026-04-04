import Foundation

/// Central session registry. Owns the master state and coordinates monitoring.
@MainActor
final class SessionManager: ObservableObject {
    @Published var sessions: [Session] = []
    @Published var selectedSession: Session?

    private var monitorTask: Task<Void, Never>?

    init() {}

    /// Start continuous monitoring. Call once at app launch.
    func startMonitoring() {
        Task { [weak self] in
            guard let self else { return }
            while true {
                sessions = await AdapterRegistry.shared.discoverAllSessions()
                sessions.sort { a, b in
                    a.state.hashValue < b.state.hashValue
                }
                try? await Task.sleep(for: .seconds(2))
            }
        }
    }

    /// Stop monitoring.
    func stopMonitoring() {
        monitorTask?.cancel()
        monitorTask = nil
    }

    /// Execute a quick command in a session.
    func execute(_ command: QuickCommand, in session: Session) async {
        guard let adapter = AdapterRegistry.shared.adapter(for: session) else { return }
        let result = await adapter.execute(command, in: session)
        if result.success {
            sessions = await AdapterRegistry.shared.discoverAllSessions()
        }
    }

    /// Jump to a session in the actual terminal.
    func focus(_ session: Session) async {
        guard let adapter = AdapterRegistry.shared.adapter(for: session) else { return }
        await adapter.focusSession(session)
    }
}
