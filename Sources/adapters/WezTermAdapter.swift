import Foundation

/// Adapter for WezTerm terminal emulator.
/// Uses `wezterm cli` for session discovery and pane-level command injection.
final class WezTermAdapter: BaseAdapter, TerminalAdapter {
    let terminalType: TerminalType = .wezterm

    static let capabilities: TerminalCapability = [
        .discoverSessions, .sendKeys, .focusToPane,
        .monitorRealTime, .killSession
    ]

    private struct WezPaneInfo: Codable {
        let tab_id: UUID
        let pane_id: UInt64
        let window_id: UUID
        let title: String
        let foreground_text_label: String?
        let is_active: Bool
        let current_working_dir: String?
    }

    // MARK: - Session Discovery

    func discoverSessions() async -> [Session] {
        do {
            let json = try await shell("wezterm", "cli", "list", "--format", "json")
            guard !json.isEmpty, json != "null" else { return [] }

            let panes = try JSONDecoder().decode([WezPaneInfo].self, from: Data(json.utf8))

            return panes.map { pane in
                Session(
                    id: "wez-\(pane.pane_id)",
                    label: deriveLabel(from: pane),
                    terminalType: .wezterm,
                    shellPID: nil,
                    state: .idle,
                    lastActivity: .now,
                    currentProcess: pane.foreground_text_label?.isEmpty == false ? pane.foreground_text_label : nil,
                    workingDirectory: normalizeWorkingDirectory(pane.current_working_dir),
                    windowTitle: pane.title
                )
            }
        } catch {
            return []
        }
    }

    // MARK: - Change Monitoring

    func monitorChanges() -> AsyncStream<[Session]> {
        AsyncStream { continuation in
            let timer = Timer.scheduledTimer(withTimeInterval: 2.0, repeats: true) { _ in
                Task {
                    let sessions = await self.discoverSessions()
                    continuation.yield(sessions)
                }
            }
            RunLoop.current.add(timer, forMode: .common)
        }
    }

    // MARK: - Command Execution

    func execute(_ command: QuickCommand, in session: Session) async -> CommandResult {
        let paneID = session.id.replacingOccurrences(of: "wez-", with: "")

        do {
            switch command.template {
            case .interrupt:
                // Ctrl+C via wezterm cli send-text
                try await shell("wezterm", "cli", "send-text", "--pane-id", paneID, "\u{3}")
                return .success(session.id, command: command.label)
            case .sendKeys(let text):
                try await shell("wezterm", "cli", "send-text", "--pane-id", paneID, text)
                return .success(session.id, command: command.label)
            case .kill:
                // Close the pane
                try await shell("wezterm", "cli", "close", "--pane-id", paneID)
                return .success(session.id, command: command.label, output: "Pane closed")
            }
        } catch {
            return .failure(session.id, command: command.label, error: error.localizedDescription)
        }
    }

    // MARK: - Focus

    func focusSession(_ session: Session) async {
        let paneID = session.id.replacingOccurrences(of: "wez-", with: "")
        _ = try? await shell("wezterm", "cli", "activate-pane", "--pane-id", paneID)
    }

    // MARK: - Helpers

    private func deriveLabel(from pane: WezPaneInfo) -> String {
        if let title = pane.foreground_text_label, !title.isEmpty, title != "zsh", title != "bash" {
            return title
        }
        return "pane \(pane.pane_id)"
    }

    private func normalizeWorkingDirectory(_ raw: String?) -> String? {
        guard let raw, !raw.isEmpty else { return nil }
        if raw.hasPrefix("file://"), let url = URL(string: raw) {
            return url.path
        }
        return raw
    }
}
