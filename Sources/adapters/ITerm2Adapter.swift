import Foundation

/// Adapter for iTerm2 terminal emulator.
/// Uses AppleScript for precise tab/pane control.
final class ITerm2Adapter: TerminalAdapter {
    let terminalType: TerminalType = .iterm2

    static let capabilities: TerminalCapability = [
        .discoverSessions, .sendKeys, .focusToPane,
        .focusToWindow, .killSession
    ]

    // MARK: - Session Discovery

    func discoverSessions() async -> [Session] {
        var sessions: [Session] = []
        let script = """
            tell application "iTerm2"
                set result to ""
                repeat with w in (every window)
                    try
                        set winId to id of w
                        set winName to name of w
                        repeat with t in (every tab of w)
                            try
                                set tabId to id of t
                                set sessionInfo to ""
                                repeat with s in (every session of t)
                                    try
                                        set sessId to id of s
                                        set sessName to name of s
                                        set sessTitle to custom title of s
                                        if sessTitle is missing value then set sessTitle to ""
                                        set result to result & "session:" & winId & ":" & tabId & ":" & sessId & ":" & sessName & ":" & sessTitle & "\\n"
                                    end try
                                end repeat
                            end try
                        end repeat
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
                guard trimmed.hasPrefix("session:") else { continue }
                let parts = trimmed.dropFirst(8).split(separator: ":", maxSplits: 4)
                guard parts.count >= 4 else { continue }

                let winId = String(parts[0])
                let tabId = String(parts[1])
                let sessId = String(parts[2])
                let sessName = String(parts[3])
                let sessTitle = parts.count > 4 ? String(parts[4]) : ""

                let label = deriveLabel(from: sessName, title: sessTitle)
                sessions.append(Session(
                    id: "iterm2-\(winId)-\(tabId)-\(sessId)",
                    label: label,
                    terminalType: .iterm2,
                    shellPID: nil,
                    state: deriveState(from: sessTitle),
                    lastActivity: .now,
                    currentProcess: deriveProcessHint(from: sessTitle),
                    workingDirectory: nil,
                    windowTitle: sessName
                ))
            }
        } catch {
            // iTerm2 may not be running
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
        let ids = session.id.replacingOccurrences(of: "iterm2-", with: "").split(separator: "-")
        guard ids.count == 3 else { return .failure(session.id, command: command.label, error: "Invalid session ID") }

        let winId = String(ids[0])
        let tabId = String(ids[1])
        let sessId = String(ids[2])

        do {
            switch command.template {
            case .interrupt:
                try await sendTextToSession(winId: winId, tabId: tabId, sessId: sessId, text: "\u{3}")
                return .success(session.id, command: command.label)
            case .sendKeys(let text):
                try await sendTextToSession(winId: winId, tabId: tabId, sessId: sessId, text: text)
                return .success(session.id, command: command.label)
            case .kill:
                try await runAppleScript("""
                    tell application "iTerm2"
                        tell window id \(winId)
                            tell tab id \(tabId)
                                tell session id \(sessId)
                                    close
                                end tell
                            end tell
                        end tell
                    end tell
                """)
                return .success(session.id, command: command.label, output: "Session closed")
            }
        } catch {
            return .failure(session.id, command: command.label, error: error.localizedDescription)
        }
    }

    // MARK: - Focus

    func focusSession(_ session: Session) async {
        let ids = session.id.replacingOccurrences(of: "iterm2-", with: "").split(separator: "-")
        guard ids.count == 3 else { return }

        let winId = String(ids[0])
        let tabId = String(ids[1])
        let sessId = String(ids[2])

        try? await runAppleScript("""
            tell application "iTerm2"
                activate
                tell window id \(winId)
                    select tab id \(tabId)
                    tell session id \(sessId)
                        select
                    end tell
                end tell
            end tell
        """)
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

    private func sendTextToSession(winId: String, tabId: String, sessId: String, text: String) async throws {
        let escapedText = text.replacingOccurrences(of: "\"", with: "\\\"")
        try await runAppleScript("""
            tell application "iTerm2"
                tell window id \(winId)
                    tell tab id \(tabId)
                        tell session id \(sessId)
                            write text "\(escapedText)"
                        end tell
                    end tell
                end tell
            end tell
        """)
    }

    private func deriveLabel(from name: String, title: String) -> String {
        if !title.isEmpty, title != "zsh", title != "bash", title != "fish" {
            return title
        }
        return name.isEmpty ? "iTerm2" : name
    }

    private func deriveState(from title: String) -> SessionState {
        let lowered = title.lowercased()
        if lowered.contains("claude") || lowered.contains("codex") || lowered.contains("gemini") {
            return .running
        }
        return .idle
    }

    private func deriveProcessHint(from title: String) -> String? {
        let lowered = title.lowercased()
        if lowered.contains("claude") { return "claude" }
        if lowered.contains("codex") { return "codex" }
        if lowered.contains("gemini") { return "gemini" }
        return nil
    }
}
