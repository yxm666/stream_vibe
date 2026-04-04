import Foundation

/// Adapter for tmux terminal multiplexer.
/// Works independently of any GUI terminal — tmux runs in the background.
final class TmuxAdapter: BaseAdapter, TerminalAdapter {
    let terminalType: TerminalType = .tmux

    static let capabilities: TerminalCapability = [
        .discoverSessions, .sendKeys, .focusToPane,
        .monitorRealTime, .killSession
    ]

    // MARK: - Session Discovery

    func discoverSessions() async -> [Session] {
        do {
            // Format: session_name:window_index.pane_index,current_command,current_path,pane_title
            let raw = try await shell(
                "tmux",
                "list-panes",
                "-a",
                "-F",
                "#{session_name}:#{window_index}.#{pane_index},#{pane_current_command},#{pane_current_path},#{pane_title}"
            )
            return raw.split(separator: "\n").compactMap { line -> Session? in
                let parts = line.split(separator: ",", maxSplits: 3, omittingEmptySubsequences: false)
                guard parts.count >= 3 else { return nil }
                let ident = parts[0]
                let currentCmd = String(parts[1])
                let currentPath = String(parts[2])
                let paneTitle = parts.count > 3 ? String(parts[3]) : ""

                let components = ident.split(separator: ":")
                guard components.count == 2 else { return nil }
                let name = String(components[0])

                return Session(
                    id: "tmux-\(name)",
                    label: name,
                    terminalType: .tmux,
                    shellPID: nil,
                    state: currentCmd.isEmpty || currentCmd == "zsh" || currentCmd == "bash" ? .idle : .running,
                    lastActivity: .now,
                    currentProcess: currentCmd.isEmpty ? nil : currentCmd,
                    workingDirectory: currentPath.isEmpty ? nil : currentPath,
                    windowTitle: paneTitle.isEmpty ? nil : paneTitle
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
        let name = session.id.replacingOccurrences(of: "tmux-", with: "")

        do {
            switch command.template {
            case .interrupt:
                try await shell("tmux", "send-keys", "-t", name, "C-c")
                return .success(session.id, command: command.label)
            case .sendKeys(let text):
                // Escape special characters for tmux send-keys
                let escaped = text.replacingOccurrences(of: "'", with: "'\\''")
                try await shell("tmux", "send-keys", "-t", name, escaped, "Enter")
                return .success(session.id, command: command.label)
            case .kill:
                try await shell("tmux", "kill-session", "-t", name)
                return .success(session.id, command: command.label, output: "Session killed")
            }
        } catch {
            return .failure(session.id, command: command.label, error: error.localizedDescription)
        }
    }

    // MARK: - Focus

    func focusSession(_ session: Session) async {
        let name = session.id.replacingOccurrences(of: "tmux-", with: "")
        _ = try? await shell("tmux", "switch-client", "-t", name)
    }
}
