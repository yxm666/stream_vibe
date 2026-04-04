import Foundation

/// Protocol that every terminal backend must implement.
protocol TerminalAdapter: AnyObject {
    /// Identifier for this adapter type
    var terminalType: TerminalType { get }

    /// What this adapter is capable of.
    static var capabilities: TerminalCapability { get }

    /// Discover active sessions managed by this terminal.
    /// Returns an array of Session objects with their current state.
    func discoverSessions() async -> [Session]

    /// Monitor session state changes. Yields updated sessions continuously.
    func monitorChanges() -> AsyncStream<[Session]>

    /// Execute a quick command in the specified session.
    func execute(_ command: QuickCommand, in session: Session) async -> CommandResult

    /// Switch focus to this session in the terminal UI (opens the terminal window).
    func focusSession(_ session: Session) async
}

/// Base implementation with shared logic.
class BaseAdapter {
    /// Run a shell command and capture stdout
    @discardableResult
    func shell(_ args: String...) async throws -> String {
        let process = Process()
        process.executableURL = URL(filePath: "/usr/bin/env")
        process.arguments = args
        process.standardOutput = Pipe()
        process.standardError = Pipe()

        try process.run()
        process.waitUntilExit()

        guard process.terminationStatus == 0 else {
            throw AdapterError.commandFailed(args.joined(separator: " "), process.terminationStatus)
        }

        let data = (process.standardOutput as! Pipe).fileHandleForReading.readDataToEndOfFile()
        return String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

enum AdapterError: LocalizedError {
    case notInstalled(TerminalType)
    case commandFailed(String, Int32)
    case noSessionFound(String)

    var errorDescription: String? {
        switch self {
        case .notInstalled(let type):
            return "\(type.displayName) is not installed or not in PATH"
        case .commandFailed(let cmd, let code):
            return "Command '\(cmd)' failed with exit code \(code)"
        case .noSessionFound(let id):
            return "No session found matching '\(id)'"
        }
    }
}
