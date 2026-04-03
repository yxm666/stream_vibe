import Foundation

/// Central session registry. Owns the master state and coordinates monitoring.
@MainActor
final class SessionManager: ObservableObject {
    @Published var sessions: [Session] = []
    @Published var selectedSession: Session?

    private let composite: CompositeAdapter
    private var monitorTask: Task<Void, Never>?

    init(composite: CompositeAdapter) {
        self.composite = composite
    }

    /// Start continuous monitoring. Call once at app launch.
    func startMonitoring() {
        Task { [weak self] in
            guard let self else { return }
            while true {
                await composite.refreshAll()
                sessions = composite.allSessions.sorted { a, b in
                    // Idle sessions first, then running, then error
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
        guard let adapter = composite.adapter(for: session) else { return }
        let result = await adapter.execute(command, in: session)
        if result.success {
            // Re-discover to pick up state change
            await composite.refreshAll()
            sessions = composite.allSessions
        }
    }

    /// Jump to a session in the actual terminal.
    func focus(_ session: Session) async {
        guard let adapter = composite.adapter(for: session) else { return }
        await adapter.focusSession(session)
    }
}
