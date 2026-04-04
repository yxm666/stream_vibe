import Foundation

/// High-level agent lifecycle states shown in the overlay.
enum AgentStatus: String, Codable, Equatable {
    case starting
    case running
    case waitingApproval = "waiting_approval"
    case waitingInput = "waiting_input"
    case completed
    case failed
    case idle

    var displayLabel: String {
        switch self {
        case .starting: return "Starting"
        case .running: return "Running"
        case .waitingApproval: return "Needs Approval"
        case .waitingInput: return "Needs Reply"
        case .completed: return "Completed"
        case .failed: return "Failed"
        case .idle: return "Idle"
        }
    }

    var sortPriority: Int {
        switch self {
        case .waitingApproval: return 0
        case .waitingInput: return 1
        case .running: return 2
        case .starting: return 3
        case .failed: return 4
        case .completed: return 5
        case .idle: return 6
        }
    }
}
