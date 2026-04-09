import Foundation

struct ParsedSkillResource: Identifiable, Hashable {
    let suggestedName: String
    let relativePath: String
    let absolutePath: String
    let definitionFileName: String

    var id: String { absolutePath }
}

struct SkillRepositoryPreview: Hashable {
    let repository: ManagedSkillRepository
    let checkoutPath: String
    let resources: [ParsedSkillResource]
    let resolvedAt: Date
}
