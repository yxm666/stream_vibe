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

/// Structured approval request emitted by an agent.
struct ApprovalRequest: Codable, Equatable {
    let id: String
    let summary: String
    let command: String?
}

/// Structured question emitted by an agent.
struct QuestionRequest: Codable, Equatable {
    let id: String
    let prompt: String
    let placeholder: String?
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
    var pendingApproval: ApprovalRequest?
    var pendingQuestion: QuestionRequest?
    var lastError: String?
    var lastUpdated: Date

    var hasPendingInteraction: Bool {
        pendingApproval != nil || pendingQuestion != nil
    }
}
