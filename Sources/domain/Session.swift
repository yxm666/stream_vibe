import Foundation

/// Represents a single terminal session being monitored.
struct Session: Identifiable, Equatable {
    let id: String                       // Unique session identifier
    let label: String                    // Human-readable name (e.g. "cc-main", "dev-server")
    let terminalType: TerminalType       // Which terminal backend
    let shellPID: pid_t?                 // Shell process ID (for monitoring)
    var state: SessionState              // Current state
    var lastActivity: Date               // Last time activity was detected
    var currentProcess: String?          // Name of running foreground process
    var workingDirectory: String?        // Best-effort cwd for session/pane
    var windowTitle: String?             // Raw terminal title when available

    var isActive: Bool {
        state != .stopped
    }
}

/// Supported terminal backends.
enum TerminalType: String, Codable {
    case wezterm
    case tmux
    case iterm2      // Future
    case terminal    // Future
    case ghostty     // Future

    var displayName: String {
        switch self {
        case .wezterm: return "WezTerm"
        case .tmux: return "tmux"
        case .iterm2: return "iTerm2"
        case .terminal: return "Terminal"
        case .ghostty: return "Ghostty"
        }
    }
}
