import Foundation

/// Adapter for VS Code and Cursor terminal panels.
/// Uses AppleScript to focus the app and terminal panel.
final class VSCursorAdapter: TerminalAdapter {
    let terminalType: TerminalType
    private let appName: String

    init(terminalType: TerminalType, appName: String) {
        self.terminalType = terminalType
        self.appName = appName
    }

    static let capabilities: TerminalCapability = [
        .discoverSessions, .focusToWindow
    ]

    // MARK: - Session Discovery

    func discoverSessions() async -> [Session] {
        guard isRunning() else { return [] }

        let script = """
            tell application "\(appName)"
                activate
                delay 0.2
                return name of window 1
            end tell
        """

        do {
            let output = try await runAppleScript(script)
            let name = output.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty else { return [] }

            return [Session(
                id: "\(terminalType.rawValue)-main",
                label: deriveLabel(from: name),
                terminalType: terminalType,
                shellPID: nil,
                state: .idle,
                lastActivity: .now,
                currentProcess: deriveProcessHint(from: name),
                workingDirectory: deriveWorkingDirectoryHint(from: name),
                windowTitle: name
            )]
        } catch {
            return []
        }
    }

    // MARK: - Change Monitoring

    func monitorChanges() -> AsyncStream<[Session]> {
        AsyncStream { continuation in
            let timer = Timer.scheduledTimer(withTimeInterval: 3.0, repeats: true) { _ in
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
        // VS Code/Cursor: activate and use keyboard shortcuts
        do {
            switch command.template {
            case .interrupt:
                try await activateApp()
                try await sendKeystroke("^c")
                return .success(session.id, command: command.label)
            case .sendKeys(let text):
                try await activateApp()
                try await sendText(text)
                return .success(session.id, command: command.label)
            case .kill:
                return .failure(session.id, command: command.label, error: "Cannot kill VS Code/Cursor terminal")
            }
        } catch {
            return .failure(session.id, command: command.label, error: error.localizedDescription)
        }
    }

    // MARK: - Focus

    func focusSession(_ session: Session) async {
        try? await activateApp()
        // Focus terminal panel using keyboard shortcut
        try? await sendKeystroke("^`")
    }

    // MARK: - Helpers

    private func isRunning() -> Bool {
        let script = """
            tell application "System Events"
                return (name of processes) contains "\(appName)"
            end tell
        """
        do {
            let output = try runAppleScriptSync(script)
            return output.trimmingCharacters(in: .whitespacesAndNewlines) == "true"
        } catch {
            return false
        }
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

    private func runAppleScriptSync(_ script: String) throws -> String {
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

    private func activateApp() async throws {
        _ = try await runAppleScript("""
            tell application "\(appName)" to activate
        """)
    }

    private func sendKeystroke(_ keys: String) async throws {
        _ = try await runAppleScript("""
            tell application "System Events"
                tell process "\(appName)"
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
                tell process "\(appName)"
                    delay 0.1
                    keystroke "\(escapedText)"
                end tell
            end tell
        """)
    }

    private func deriveLabel(from name: String) -> String {
        let cleaned = name.replacingOccurrences(of: " - ", with: "").replacingOccurrences(of: " — ", with: "")
        return cleaned.isEmpty ? appName : cleaned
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
