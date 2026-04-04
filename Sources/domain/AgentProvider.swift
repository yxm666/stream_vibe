import Foundation

/// Supported AI coding agent providers.
enum AgentProvider: String, Codable, CaseIterable {
    case claudeCode = "claude_code"
    case codex
    case geminiCLI = "gemini_cli"
    case cursor
    case openCode = "open_code"
    case custom

    var displayName: String {
        switch self {
        case .claudeCode: return "Claude Code"
        case .codex: return "Codex"
        case .geminiCLI: return "Gemini CLI"
        case .cursor: return "Cursor"
        case .openCode: return "OpenCode"
        case .custom: return "Custom Agent"
        }
    }

    var shortLabel: String {
        switch self {
        case .claudeCode: return "CC"
        case .codex: return "CX"
        case .geminiCLI: return "GM"
        case .cursor: return "CU"
        case .openCode: return "OC"
        case .custom: return "AG"
        }
    }
}
