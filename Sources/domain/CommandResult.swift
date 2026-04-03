/// Result of executing a quick command in a session.
struct CommandResult {
    let sessionId: String
    let command: String
    let exitCode: Int
    let output: String
    let success: Bool

    static func success(_ sessionId: String, command: String, output: String = "") -> Self {
        .init(sessionId: sessionId, command: command, exitCode: 0, output: output, success: true)
    }

    static func failure(_ sessionId: String, command: String, exitCode: Int = 1, error: String = "") -> Self {
        .init(sessionId: sessionId, command: command, exitCode: exitCode, output: error, success: false)
    }
}
