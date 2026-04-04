import Foundation

/// Adapter for Ghostty terminal emulator.
/// Uses AppleScript for window discovery and key injection.
final class GhosttyAdapter: TerminalAdapter {
    let terminalType: TerminalType = .ghostty

    static let capabilities: TerminalCapability = [
        .discoverSessions, .sendKeys, .focusToWindow
    ]

    // MARK: - Session Discovery

    func discoverSessions() async -> [Session] {
        var sessions: [Session] = []
        let script = """
            tell application "Ghostty"
                set result to ""
                repeat with w in (every window)
                    try
                        set winId to id of w
                        set winName to name of w
                        set result to result & "window:" & winId & ":" & winName & "\\n"
                    end try
                end repeat
                return result
            end tell
        """

        do {
            let output = try await runAppleScript(script)
            let lines = output.split(separator: "\n")
            for line in lines {
                let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
                guard trimmed.hasPrefix("window:") else { continue }
                let parts = trimmed.dropFirst(7).split(separator: ":", maxSplits: 1)
                guard parts.count == 2 else { continue }
                let id = String(parts[0])
                let name = String(parts[1]).trimmingCharacters(in: .whitespaces)

                sessions.append(Session(
                    id: "ghostty-\(id)",
                    label: deriveLabel(from: name),
                    terminalType: .ghostty,
                    shellPID: nil,
                    state: .idle,
                    lastActivity: .now,
                    currentProcess: deriveProcessHint(from: name),
                    workingDirectory: deriveWorkingDirectoryHint(from: name),
                    windowTitle: name
                ))
            }
        } catch {
            // Ghostty may not be running
        }

        return sessions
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
        let winId = session.id.replacingOccurrences(of: "ghostty-", with: "")

        do {
            switch command.template {
            case .interrupt:
                // Activate the window, then send Ctrl+C via keystroke
                try await activateWindow(winId)
                try await sendKeystroke("^c")
                return .success(session.id, command: command.label)
            case .sendKeys(let text):
                try await activateWindow(winId)
                // Send each character as a keystroke sequence
                try await sendText(text)
                return .success(session.id, command: command.label)
            case .kill:
                try await activateWindow(winId)
                try await sendKeystroke("^d")  // EOF / exit
                return .success(session.id, command: command.label, output: "Shell exited")
            }
        } catch {
            return .failure(session.id, command: command.label, error: error.localizedDescription)
        }
    }

    // MARK: - Focus

    func focusSession(_ session: Session) async {
        let winId = session.id.replacingOccurrences(of: "ghostty-", with: "")
        try? await activateWindow(winId)
    }

    // MARK: - Helpers

    private func runAppleScript(_ script: String) async throws -> String {
        let process = Process()
        process.executableURL = URL(filePath: "/usr/bin/osascript")
        process.arguments = ["-e", script]
        process.standardOutput = Pipe()
        process.standardError = Pipe()

        try process.run()
        process.waitUntilExit()

        let data = (process.standardOutput as! Pipe).fileHandleForReading.readDataToEndOfFile()
        return String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func activateWindow(_ winId: String) async throws {
        let script = """
            tell application "Ghostty"
                activate
            end tell
        """
        _ = try await runAppleScript(script)
    }

    private func sendKeystroke(_ keys: String) async throws {
        // Use System Events to send keystrokes to the frontmost app
        let script = """
            tell application "System Events"
                tell process "Ghostty"
                    delay 0.1
                    keystroke "\(keys)"
                end tell
            end tell
        """
        _ = try await runAppleScript(script)
    }

    private func sendText(_ text: String) async throws {
        let escapedText = text.replacingOccurrences(of: "\"", with: "\\\"")
        let script = """
            tell application "System Events"
                tell process "Ghostty"
                    delay 0.1
                    keystroke "\(escapedText)"
                end tell
            end tell
        """
        _ = try await runAppleScript(script)
    }

    private func deriveLabel(from name: String) -> String {
        // Strip common Braille spinner chars (U+2800 range)
        let spinners = CharacterSet(charactersIn: "\u{2802}\u{2804}\u{2806}\u{2807}")
        let cleaned = name.components(separatedBy: spinners).joined()
        return cleaned.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "ghostty" : cleaned.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func deriveProcessHint(from name: String) -> String? {
        let lowered = name.lowercased()
        if lowered.contains("claude") { return "claude" }
        if lowered.contains("codex") { return "codex" }
        if lowered.contains("gemini") { return "gemini" }
        return nil
    }

    private func deriveWorkingDirectoryHint(from name: String) -> String? {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.contains("/") else { return nil }
        let tokens = trimmed.split(separator: " ")
        return tokens.last.map(String.init)
    }
}
