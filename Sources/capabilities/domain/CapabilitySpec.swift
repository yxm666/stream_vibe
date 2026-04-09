import Foundation

enum CapabilityKind: String, Codable, CaseIterable, Hashable {
    case skill

    var displayName: String {
        switch self {
        case .skill:
            return "Skill"
        }
    }
}

struct CapabilitySource: Codable, Identifiable, Hashable {
    let owner: String
    let repository: String
    let canonicalURL: String

    var id: String { "\(owner)/\(repository)" }
}

struct CapabilitySpec: Codable, Identifiable, Hashable {
    let id: String
    var name: String
    var kind: CapabilityKind
    var source: CapabilitySource
    var relativePath: String
    var definitionFileName: String
    var supportedHosts: [CapabilityHost]
}
