import Foundation

enum ManagedSkillInstallHealth: String, Codable {
    case installed
    case missing
    case conflict
    case failed
}

struct ManagedSkillInstallation: Codable, Identifiable, Hashable {
    let host: ManagedSkillHost
    var linkPath: String
    var sourcePath: String
    var health: ManagedSkillInstallHealth
    var detail: String?
    var lastCheckedAt: Date

    var id: ManagedSkillHost { host }
}

struct ManagedSkill: Codable, Identifiable, Hashable {
    let id: UUID
    var name: String
    var sourceURL: String
    var owner: String
    var repository: String
    var managedRootPath: String
    var installedAt: Date
    var updatedAt: Date
    var installations: [ManagedSkillInstallation]

    init(
        id: UUID = UUID(),
        name: String,
        sourceURL: String,
        owner: String,
        repository: String,
        managedRootPath: String,
        installedAt: Date = .now,
        updatedAt: Date = .now,
        installations: [ManagedSkillInstallation]
    ) {
        self.id = id
        self.name = name
        self.sourceURL = sourceURL
        self.owner = owner
        self.repository = repository
        self.managedRootPath = managedRootPath
        self.installedAt = installedAt
        self.updatedAt = updatedAt
        self.installations = installations
    }
}

struct ManagedSkillRepository: Identifiable, Hashable {
    let owner: String
    let repository: String
    let canonicalURL: String

    var id: String { "\(owner)/\(repository)" }
}
