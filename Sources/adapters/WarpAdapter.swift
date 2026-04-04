import Foundation

/// Adapter for Warp terminal emulator.
/// Uses AppleScript for window control.
final class WarpAdapter: TerminalAdapter {
    let terminalType: TerminalType = .warp

    static let capabilities: TerminalCapability = [
        .discoverSessions, .focusToWindow
    ]

    func discoverSessions() async -> [Session] {
        var sessions: [Session] = []
        let script = """
            tell application "Warp"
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
                    id: "warp-\(id)",
                    label: name.isEmpty ? "Warp" : name,
                    terminalType: .warp,
                    shellPID: nil,
                    state: .idle,
                    lastActivity: .now,
                    currentProcess: deriveProcessHint(from: name),
                    workingDirectory: nil,
                    windowTitle: name
                ))
            }
        } catch {
            // Warp may not be running
        }

        return sessions
    }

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

    func execute(_ command: QuickCommand, in session: Session) async -> CommandResult {
        let winId = session.id.replacingOccurrences(of: "warp-", with: "")

        do {
            switch command.template {
            case .interrupt:
                try await activateWindow(winId)
                try await sendKeystroke("^c")
                return .success(session.id, command: command.label)
            case .sendKeys(let text):
                try await activateWindow(winId)
                try await sendText(text)
                return .success(session.id, command: command.label)
            case .kill:
                return .failure(session.id, command: command.label, error: "Cannot kill Warp window")
            }
        } catch {
            return .failure(session.id, command: command.label, error: error.localizedDescription)
        }
    }

    func focusSession(_ session: Session) async {
        let winId = session.id.replacingOccurrences(of: "warp-", with: "")
        try? await activateWindow(winId)
    }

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
        _ = try await runAppleScript("""
            tell application "Warp" to activate
        """)
    }

    private func sendKeystroke(_ keys: String) async throws {
        _ = try await runAppleScript("""
            tell application "System Events"
                tell process "Warp"
                    delay 0.1
                    keystroke "\(keys)"
                end tell
            end tell
        """)
    }

    private func sendText(_ text: String) async throws {
        let escapedText = text.replacingOccurrences(of: "\"", with: "\\\"")
        _ = try await runAppleScript("""
            tell application "System Events"
                tell process "Warp"
                    delay 0.1
                    keystroke "\(escapedText)"
                end tell
            end tell
        """)
    }

    private func deriveProcessHint(from name: String) -> String? {
        let lowered = name.lowercased()
        if lowered.contains("claude") { return "claude" }
        if lowered.contains("codex") { return "codex" }
        if lowered.contains("gemini") { return "gemini" }
        return nil
    }
}
