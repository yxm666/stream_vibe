import Foundation

/// Connection back to a concrete terminal surface when one is known.
struct AgentTerminalLink: Codable, Equatable {
    let terminalType: TerminalType
    let sessionID: String

    enum CodingKeys: String, CodingKey {
        case terminalType = "terminal_type"
        case sessionID = "session_id"
    }
}

/// A single file change in an approval request.
struct FileChange: Codable, Equatable {
    let path: String
    let diff: String?
    let additions: Int?
    let deletions: Int?
}

/// Structured approval request emitted by an agent.
struct ApprovalRequest: Codable, Equatable {
    let id: String
    let summary: String
    let command: String?
    let files: [FileChange]?
    let allowShortcut: String?
    let denyShortcut: String?
}

/// A quick option for a question request.
struct QuestionOption: Codable, Equatable {
    let label: String
    let value: String
    let shortcut: String?
}

/// Structured question emitted by an agent.
struct QuestionRequest: Codable, Equatable {
    let id: String
    let prompt: String
    let placeholder: String?
    let options: [QuestionOption]?
}

/// A tool call or action performed by the agent.
struct AgentActivity: Codable, Equatable {
    let type: String          // "read", "edit", "write", "bash", "think"
    let description: String   // Human-readable description
    let target: String?       // File path or command
    let timestamp: Date

    var icon: String {
        switch type.lowercased() {
        case "read": return "doc.text"
        case "edit", "write": return "pencil"
        case "bash": return "terminal"
        case "think": return "brain"
        default: return "gear"
        }
    }
}

/// A single active or recently-finished agent run shown in the overlay.
struct AgentRun: Identifiable, Equatable {
    let id: String
    var provider: AgentProvider
    var title: String
    var detail: String?
    var status: AgentStatus
    var projectPath: String?
    var terminalLink: AgentTerminalLink?
    var plan: [String]
    var latestMessage: String?
    var currentAction: String?     // What the agent is doing right now
    var recentActivities: [AgentActivity]  // Last few actions
    var pendingApproval: ApprovalRequest?
    var pendingQuestion: QuestionRequest?
    var lastError: String?
    var lastUpdated: Date

    var hasPendingInteraction: Bool {
        pendingApproval != nil || pendingQuestion != nil
    }
}
