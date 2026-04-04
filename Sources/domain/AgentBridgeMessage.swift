import Foundation

/// Inbound message kinds accepted by the local bridge socket.
enum AgentBridgeMessageType: String, Codable {
    case upsertRun = "upsert_run"
    case status
    case log
    case approvalRequested = "approval_requested"
    case questionAsked = "question_asked"
    case completed
    case failed
    case dismissed
}

/// Newline-delimited JSON message sent from hooks or helper CLIs.
struct AgentBridgeMessage: Codable {
    let type: AgentBridgeMessageType
    let runID: String
    let provider: AgentProvider?
    let title: String?
    let detail: String?
    let status: AgentStatus?
    let projectPath: String?
    let terminal: AgentTerminalLink?
    let plan: [String]?
    let latestMessage: String?
    let currentAction: String?
    let activity: AgentActivity?
    let activities: [AgentActivity]?
    let approval: ApprovalRequest?
    let question: QuestionRequest?
    let error: String?
    let timestamp: Date?

    enum CodingKeys: String, CodingKey {
        case type
        case runID = "run_id"
        case provider
        case title
        case detail
        case status
        case projectPath = "project_path"
        case terminal
        case plan
        case latestMessage = "latest_message"
        case currentAction = "current_action"
        case activity
        case activities
        case approval
        case question
        case error
        case timestamp
    }
}

/// Response written by the app when the user acts on an approval or question.
struct AgentBridgeResponse: Codable {
    let runID: String
    let responseTo: String
    let action: String
    let approved: Bool?
    let answer: String?
    let timestamp: Date

    enum CodingKeys: String, CodingKey {
        case runID = "run_id"
        case responseTo = "response_to"
        case action
        case approved
        case answer
        case timestamp
    }
}
