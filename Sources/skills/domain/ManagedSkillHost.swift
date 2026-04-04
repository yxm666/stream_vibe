import Foundation

enum ManagedSkillHost: String, Codable, CaseIterable, Identifiable, Hashable {
    case claudeCode = "claude_code"
    case codex

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .claudeCode:
            return "Claude Code"
        case .codex:
            return "Codex"
        }
    }

    var commandName: String {
        switch self {
        case .claudeCode:
            return "claude"
        case .codex:
            return "codex"
        }
    }

    var baseDirectoryURL: URL {
        let home = FileManager.default.homeDirectoryForCurrentUser
        switch self {
        case .claudeCode:
            return home.appendingPathComponent(".claude", isDirectory: true)
        case .codex:
            if let customHome = ProcessInfo.processInfo.environment["CODEX_HOME"], !customHome.isEmpty {
                return URL(fileURLWithPath: customHome, isDirectory: true)
            }
            return home.appendingPathComponent(".codex", isDirectory: true)
        }
    }

    var skillsDirectoryURL: URL {
        baseDirectoryURL.appendingPathComponent("skills", isDirectory: true)
    }
}

struct SkillHostStatus: Identifiable, Equatable {
    let host: ManagedSkillHost
    let isAvailable: Bool
    let availabilityReason: String

    var id: ManagedSkillHost { host }
}
