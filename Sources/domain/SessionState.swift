/// Represents the current state of a terminal session.
enum SessionState: String, Codable, Equatable {
    /// Terminal is idle (shell prompt ready)
    case idle
    /// Running a foreground process
    case running
    /// Last command exited with non-zero
    case error
    /// Session has been manually stopped/paused
    case stopped

    var displaySymbol: String {
        switch self {
        case .idle: return "●"
        case .running: return "◉"
        case .error: return "✕"
        case .stopped: return "■"
        }
    }

    var displayColor: SessionColor {
        switch self {
        case .idle: return .green
        case .running: return .yellow
        case .error: return .red
        case .stopped: return .gray
        }
    }
}

enum SessionColor: String {
    case green, yellow, red, gray
}
