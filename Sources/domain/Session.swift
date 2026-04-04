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
    case iterm2
    case terminal
    case ghostty
    case warp
    case vscode
    case cursor

    var displayName: String {
        switch self {
        case .wezterm: return "WezTerm"
        case .tmux: return "tmux"
        case .iterm2: return "iTerm2"
        case .terminal: return "Terminal"
        case .ghostty: return "Ghostty"
        case .warp: return "Warp"
        case .vscode: return "VS Code"
        case .cursor: return "Cursor"
        }
    }
}
