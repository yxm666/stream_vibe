import Foundation

enum CapabilityInstallHealth: String, Codable {
    case installed
    case missing
    case conflict
    case failed
}

struct CapabilityInstallation: Codable, Identifiable, Hashable {
    let host: CapabilityHost
    var installPath: String
    var sourcePath: String
    var health: CapabilityInstallHealth
    var detail: String?
    var installedRevision: String?
    var lastCheckedAt: Date

    var id: CapabilityHost { host }
}

struct InstalledCapability: Codable, Identifiable, Hashable {
    let id: UUID
    var spec: CapabilitySpec
    var checkoutPath: String
    var sourceRevision: String?
    var installedAt: Date
    var updatedAt: Date
    var installations: [CapabilityInstallation]

    init(
        id: UUID = UUID(),
        spec: CapabilitySpec,
        checkoutPath: String,
        sourceRevision: String?,
        installedAt: Date = .now,
        updatedAt: Date = .now,
        installations: [CapabilityInstallation]
    ) {
        self.id = id
        self.spec = spec
        self.checkoutPath = checkoutPath
        self.sourceRevision = sourceRevision
        self.installedAt = installedAt
        self.updatedAt = updatedAt
        self.installations = installations
    }
}
