import Foundation

struct ResolvedCapabilityCandidate: Identifiable, Hashable {
    let spec: CapabilitySpec
    let absolutePath: String

    var id: String { absolutePath }
}

struct CapabilityRepositoryPreview: Hashable {
    let source: CapabilitySource
    let checkoutPath: String
    let sourceRevision: String?
    let candidates: [ResolvedCapabilityCandidate]
    let resolvedAt: Date
}
