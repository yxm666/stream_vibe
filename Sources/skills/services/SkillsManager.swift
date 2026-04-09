import Foundation

@MainActor
final class SkillsManager: ObservableObject {
    static let shared = SkillsManager()

    @Published private(set) var hostStatuses: [SkillHostStatus] = []
    @Published private(set) var managedSkills: [ManagedSkill] = []
    @Published private(set) var repositoryPreview: SkillRepositoryPreview?
    @Published private(set) var isInstalling = false
    @Published private(set) var isResolvingPreview = false
    @Published var lastErrorMessage: String?
    @Published var lastStatusMessage = "Paste a GitHub repo to install a skill into native host directories."

    private let fileManager: FileManager
    private let stateURL: URL
    private let repositoriesDirectoryURL: URL
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder

    private struct PersistedState: Codable {
        var managedSkills: [ManagedSkill]
    }

    init(
        fileManager: FileManager = .default,
        baseDirectory: URL = AppSupportPaths.baseDirectory
    ) {
        self.fileManager = fileManager
        let skillsRoot = baseDirectory.appendingPathComponent("skills", isDirectory: true)
        self.stateURL = skillsRoot.appendingPathComponent("state.json", isDirectory: false)
        self.repositoriesDirectoryURL = skillsRoot.appendingPathComponent("repositories", isDirectory: true)

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        self.encoder = encoder

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        self.decoder = decoder

        loadPersistedState()
        refresh()
    }

    func refresh() {
        hostStatuses = ManagedSkillHost.allCases.map(detectHostStatus(for:))
        validateManagedSkills()
    }

    func previewRepository(from userInput: String) async {
        let trimmed = userInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            repositoryPreview = nil
            lastErrorMessage = "Enter a GitHub repository URL or owner/repo."
            return
        }

        isResolvingPreview = true
        lastErrorMessage = nil
        defer { isResolvingPreview = false }

        do {
            let repository = try parseRepository(from: trimmed)
            let checkoutURL = try ensureCheckout(for: repository)
            let resources = try discoverSkillResources(in: checkoutURL, fallbackName: repository.repository)
            repositoryPreview = SkillRepositoryPreview(
                repository: repository,
                checkoutPath: checkoutURL.path,
                resources: resources,
                resolvedAt: .now
            )
            lastStatusMessage = "Parsed \(resources.count) resource\(resources.count == 1 ? "" : "s") from \(repository.id)."
        } catch {
            repositoryPreview = nil
            lastErrorMessage = error.localizedDescription
        }
    }

    func installSkill(from userInput: String, on hosts: Set<ManagedSkillHost>) async {
        let trimmed = userInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            lastErrorMessage = "Enter a GitHub repository URL or owner/repo."
            return
        }

        let availableHosts = Set(hostStatuses.filter { $0.isAvailable }.map(\.host))
        let targetHosts = hosts.intersection(availableHosts)
        guard !targetHosts.isEmpty else {
            lastErrorMessage = "No supported host is available on this Mac yet."
            return
        }

        isInstalling = true
        lastErrorMessage = nil
        defer { isInstalling = false }

        do {
            let repository = try parseRepository(from: trimmed)
            let checkoutURL = try ensureCheckout(for: repository)
            let resolved = try resolveSkillRoot(in: checkoutURL, fallbackName: repository.repository)

            var installations: [ManagedSkillInstallation] = []
            for host in targetHosts.sorted(by: { $0.displayName < $1.displayName }) {
                let installation = try installResolvedSkill(resolved, on: host)
                installations.append(installation)
            }

            upsertManagedSkill(
                repository: repository,
                resolved: resolved,
                installations: installations
            )
            refresh()
            lastStatusMessage = "Installed \(resolved.name) to \(installations.count) host\(installations.count == 1 ? "" : "s")."
        } catch {
            lastErrorMessage = error.localizedDescription
        }
    }

    func installPreview(
        _ preview: SkillRepositoryPreview,
        resource: ParsedSkillResource,
        on hosts: Set<ManagedSkillHost>
    ) async {
        let availableHosts = Set(hostStatuses.filter { $0.isAvailable }.map(\.host))
        let targetHosts = hosts.intersection(availableHosts)
        guard !targetHosts.isEmpty else {
            lastErrorMessage = "No supported host is available on this Mac yet."
            return
        }

        isInstalling = true
        lastErrorMessage = nil
        defer { isInstalling = false }

        do {
            let resolved = ResolvedSkillRoot(name: resource.suggestedName, sourceURL: URL(fileURLWithPath: resource.absolutePath))
            var installations: [ManagedSkillInstallation] = []
            for host in targetHosts.sorted(by: { $0.displayName < $1.displayName }) {
                let installation = try installResolvedSkill(resolved, on: host)
                installations.append(installation)
            }

            upsertManagedSkill(
                repository: preview.repository,
                resolved: resolved,
                installations: installations
            )
            refresh()
            lastStatusMessage = "Installed \(resource.suggestedName) to \(installations.count) host\(installations.count == 1 ? "" : "s")."
        } catch {
            lastErrorMessage = error.localizedDescription
        }
    }

    func reinstall(_ skill: ManagedSkill) async {
        isInstalling = true
        lastErrorMessage = nil
        defer { isInstalling = false }

        do {
            let repository = ManagedSkillRepository(
                owner: skill.owner,
                repository: skill.repository,
                canonicalURL: skill.sourceURL
            )
            let checkoutURL = try ensureCheckout(for: repository)
            let resolved = try resolveSkillRoot(in: checkoutURL, fallbackName: skill.repository)
            let targetHosts = Set(skill.installations.map(\.host))

            var refreshedInstallations: [ManagedSkillInstallation] = []
            for host in targetHosts.sorted(by: { $0.displayName < $1.displayName }) {
                let installation = try installResolvedSkill(resolved, on: host)
                refreshedInstallations.append(installation)
            }

            upsertManagedSkill(
                repository: repository,
                resolved: resolved,
                installations: refreshedInstallations,
                existingID: skill.id,
                installedAt: skill.installedAt
            )
            refresh()
            lastStatusMessage = "Reinstalled \(resolved.name)."
        } catch {
            lastErrorMessage = error.localizedDescription
        }
    }

    private func detectHostStatus(for host: ManagedSkillHost) -> SkillHostStatus {
        let baseExists = fileManager.fileExists(atPath: host.baseDirectoryURL.path)
        let commandExists = commandExistsInPATH(host.commandName)

        if commandExists {
            return SkillHostStatus(host: host, isAvailable: true, availabilityReason: "CLI detected")
        }
        if baseExists {
            return SkillHostStatus(host: host, isAvailable: true, availabilityReason: "Config directory detected")
        }
        return SkillHostStatus(host: host, isAvailable: false, availabilityReason: "CLI not detected yet")
    }

    private func validateManagedSkills() {
        managedSkills = managedSkills
            .map { skill in
                var copy = skill
                copy.updatedAt = .now
                copy.installations = skill.installations.map { installation in
                    var updated = installation
                    updated.lastCheckedAt = .now
                    updated.health = healthForInstallation(installation)
                    updated.detail = detailForInstallation(installation, health: updated.health)
                    return updated
                }
                return copy
            }
            .sorted { $0.updatedAt > $1.updatedAt }
        persistState()
    }

    private func healthForInstallation(_ installation: ManagedSkillInstallation) -> ManagedSkillInstallHealth {
        let linkExists = fileManager.fileExists(atPath: installation.linkPath)
        let sourceExists = fileManager.fileExists(atPath: installation.sourcePath)
        guard linkExists else { return .missing }
        guard sourceExists else { return .failed }

        do {
            let destination = try fileManager.destinationOfSymbolicLink(atPath: installation.linkPath)
            if destination == installation.sourcePath {
                return .installed
            }
            return .conflict
        } catch {
            return .conflict
        }
    }

    private func detailForInstallation(
        _ installation: ManagedSkillInstallation,
        health: ManagedSkillInstallHealth
    ) -> String? {
        switch health {
        case .installed:
            return installation.linkPath
        case .missing:
            return "Link missing at \(installation.linkPath)"
        case .failed:
            return "Source missing at \(installation.sourcePath)"
        case .conflict:
            return "Target already exists but does not point to the managed source"
        }
    }

    private func upsertManagedSkill(
        repository: ManagedSkillRepository,
        resolved: ResolvedSkillRoot,
        installations: [ManagedSkillInstallation],
        existingID: UUID? = nil,
        installedAt: Date = .now
    ) {
        let managedSkill = ManagedSkill(
            id: existingID ?? UUID(),
            name: resolved.name,
            sourceURL: repository.canonicalURL,
            owner: repository.owner,
            repository: repository.repository,
            managedRootPath: resolved.sourceURL.path,
            installedAt: installedAt,
            updatedAt: .now,
            installations: installations
        )

        managedSkills.removeAll {
            $0.id == managedSkill.id || ($0.owner == repository.owner && $0.repository == repository.repository)
        }
        managedSkills.insert(managedSkill, at: 0)
        persistState()
    }

    private func parseRepository(from input: String) throws -> ManagedSkillRepository {
        let trimmed = input.trimmingCharacters(in: CharacterSet(charactersIn: "/"))

        if let url = URL(string: trimmed), let host = url.host, host.contains("github.com") {
            let components = url.pathComponents.filter { $0 != "/" }
            guard components.count >= 2 else {
                throw SkillsManagerError.invalidRepository("GitHub URL should look like github.com/owner/repo.")
            }
            let owner = components[0]
            let repository = components[1].replacingOccurrences(of: ".git", with: "")
            return ManagedSkillRepository(
                owner: owner,
                repository: repository,
                canonicalURL: "https://github.com/\(owner)/\(repository)"
            )
        }

        let parts = trimmed.split(separator: "/").map(String.init)
        guard parts.count == 2, !parts[0].isEmpty, !parts[1].isEmpty else {
            throw SkillsManagerError.invalidRepository("Use a GitHub URL or owner/repo.")
        }
        let owner = parts[0]
        let repository = parts[1].replacingOccurrences(of: ".git", with: "")
        return ManagedSkillRepository(
            owner: owner,
            repository: repository,
            canonicalURL: "https://github.com/\(owner)/\(repository)"
        )
    }

    private func ensureCheckout(for repository: ManagedSkillRepository) throws -> URL {
        try fileManager.createDirectory(at: repositoriesDirectoryURL, withIntermediateDirectories: true)
        let checkoutURL = repositoriesDirectoryURL
            .appendingPathComponent(repository.owner, isDirectory: true)
            .appendingPathComponent(repository.repository, isDirectory: true)
        try fileManager.createDirectory(at: checkoutURL.deletingLastPathComponent(), withIntermediateDirectories: true)

        if fileManager.fileExists(atPath: checkoutURL.path) {
            try runGit(arguments: ["-C", checkoutURL.path, "pull", "--ff-only"])
        } else {
            try runGit(arguments: ["clone", repository.canonicalURL, checkoutURL.path])
        }

        return checkoutURL
    }

    private func installResolvedSkill(
        _ resolved: ResolvedSkillRoot,
        on host: ManagedSkillHost
    ) throws -> ManagedSkillInstallation {
        try fileManager.createDirectory(at: host.skillsDirectoryURL, withIntermediateDirectories: true)
        let targetURL = host.skillsDirectoryURL.appendingPathComponent(resolved.name, isDirectory: true)

        if fileManager.fileExists(atPath: targetURL.path) {
            if let destination = try? fileManager.destinationOfSymbolicLink(atPath: targetURL.path),
               destination == resolved.sourceURL.path {
                return ManagedSkillInstallation(
                    host: host,
                    linkPath: targetURL.path,
                    sourcePath: resolved.sourceURL.path,
                    health: .installed,
                    detail: targetURL.path,
                    lastCheckedAt: .now
                )
            }
            throw SkillsManagerError.installConflict("\(host.displayName) already has a different skill at \(targetURL.path).")
        }

        try fileManager.createSymbolicLink(at: targetURL, withDestinationURL: resolved.sourceURL)
        return ManagedSkillInstallation(
            host: host,
            linkPath: targetURL.path,
            sourcePath: resolved.sourceURL.path,
            health: .installed,
            detail: targetURL.path,
            lastCheckedAt: .now
        )
    }

    private func resolveSkillRoot(in checkoutURL: URL, fallbackName: String) throws -> ResolvedSkillRoot {
        let resources = try discoverSkillResources(in: checkoutURL, fallbackName: fallbackName)
        guard let first = resources.first else {
            throw SkillsManagerError.unsupportedRepository("No SKILL.md or AGENTS.md file was found in the repo.")
        }
        if resources.count > 1 {
            throw SkillsManagerError.unsupportedRepository("This repo contains multiple skills. Parse first and choose one resource to install.")
        }
        return ResolvedSkillRoot(name: first.suggestedName, sourceURL: URL(fileURLWithPath: first.absolutePath))
    }

    private func discoverNestedSkillDirectories(in directoryURL: URL) throws -> [URL] {
        guard fileManager.fileExists(atPath: directoryURL.path) else { return [] }
        let children = try fileManager.contentsOfDirectory(
            at: directoryURL,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        )
        return children.filter { containsSkillDefinition(at: $0) }
    }

    private func containsSkillDefinition(at directoryURL: URL) -> Bool {
        let skillMarkdown = directoryURL.appendingPathComponent("SKILL.md", isDirectory: false)
        let agentsMarkdown = directoryURL.appendingPathComponent("AGENTS.md", isDirectory: false)
        return fileManager.fileExists(atPath: skillMarkdown.path)
            || fileManager.fileExists(atPath: agentsMarkdown.path)
    }

    private func discoverSkillResources(in checkoutURL: URL, fallbackName: String) throws -> [ParsedSkillResource] {
        var resources: [ParsedSkillResource] = []

        if let rootResource = makeParsedResource(at: checkoutURL, relativePath: ".", fallbackName: fallbackName) {
            resources.append(rootResource)
        }

        let nestedSkillsDirectory = checkoutURL.appendingPathComponent("skills", isDirectory: true)
        let nestedSkills = try discoverNestedSkillDirectories(in: nestedSkillsDirectory)
        let nestedResources = nestedSkills.compactMap { directoryURL in
            let relativePath = "skills/\(directoryURL.lastPathComponent)"
            return makeParsedResource(at: directoryURL, relativePath: relativePath, fallbackName: directoryURL.lastPathComponent)
        }

        resources.append(contentsOf: nestedResources)
        guard !resources.isEmpty else {
            throw SkillsManagerError.unsupportedRepository("No SKILL.md or AGENTS.md file was found in the repo.")
        }
        return resources
    }

    private func makeParsedResource(at directoryURL: URL, relativePath: String, fallbackName: String) -> ParsedSkillResource? {
        let skillMarkdown = directoryURL.appendingPathComponent("SKILL.md", isDirectory: false)
        let agentsMarkdown = directoryURL.appendingPathComponent("AGENTS.md", isDirectory: false)

        let definitionFileName: String
        if fileManager.fileExists(atPath: skillMarkdown.path) {
            definitionFileName = "SKILL.md"
        } else if fileManager.fileExists(atPath: agentsMarkdown.path) {
            definitionFileName = "AGENTS.md"
        } else {
            return nil
        }

        return ParsedSkillResource(
            suggestedName: sanitizedSkillName(fallbackName),
            relativePath: relativePath,
            absolutePath: directoryURL.path,
            definitionFileName: definitionFileName
        )
    }

    private func sanitizedSkillName(_ raw: String) -> String {
        raw
            .lowercased()
            .replacingOccurrences(of: "_", with: "-")
            .replacingOccurrences(of: " ", with: "-")
    }

    private func commandExistsInPATH(_ command: String) -> Bool {
        let process = Process()
        process.executableURL = URL(filePath: "/usr/bin/env")
        process.arguments = ["which", command]
        process.standardOutput = Pipe()
        process.standardError = Pipe()

        do {
            try process.run()
            process.waitUntilExit()
            return process.terminationStatus == 0
        } catch {
            return false
        }
    }

    private func runGit(arguments: [String]) throws {
        let process = Process()
        process.executableURL = URL(filePath: "/usr/bin/env")
        process.arguments = ["git"] + arguments

        let outputPipe = Pipe()
        process.standardOutput = outputPipe
        process.standardError = outputPipe

        try process.run()
        process.waitUntilExit()

        guard process.terminationStatus == 0 else {
            let data = outputPipe.fileHandleForReading.readDataToEndOfFile()
            let output = String(decoding: data, as: UTF8.self)
            throw SkillsManagerError.gitCommandFailed(output.isEmpty ? "git command failed" : output)
        }
    }

    private func loadPersistedState() {
        guard let data = try? Data(contentsOf: stateURL) else { return }
        guard let persisted = try? decoder.decode(PersistedState.self, from: data) else { return }
        managedSkills = persisted.managedSkills
    }

    private func persistState() {
        do {
            try fileManager.createDirectory(at: stateURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            let data = try encoder.encode(PersistedState(managedSkills: managedSkills))
            try data.write(to: stateURL, options: .atomic)
        } catch {
            lastErrorMessage = error.localizedDescription
        }
    }
}

private struct ResolvedSkillRoot {
    let name: String
    let sourceURL: URL
}

private enum SkillsManagerError: LocalizedError {
    case invalidRepository(String)
    case unsupportedRepository(String)
    case installConflict(String)
    case gitCommandFailed(String)

    var errorDescription: String? {
        switch self {
        case .invalidRepository(let message),
             .unsupportedRepository(let message),
             .installConflict(let message),
             .gitCommandFailed(let message):
            return message
        }
    }
}
