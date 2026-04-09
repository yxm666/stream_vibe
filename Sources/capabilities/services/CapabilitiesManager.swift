import Foundation

@MainActor
final class CapabilitiesManager: ObservableObject {
    @Published private(set) var hostStatuses: [CapabilityHostStatus] = []
    @Published private(set) var installedCapabilities: [InstalledCapability] = []
    @Published private(set) var repositoryPreview: CapabilityRepositoryPreview?
    @Published private(set) var isInstalling = false
    @Published private(set) var isResolvingPreview = false
    @Published var lastErrorMessage: String?
    @Published var lastStatusMessage = "Paste a GitHub repo to parse capability resources and install them into native host locations."

    private let fileManager: FileManager
    private let stateURL: URL
    private let repositoriesDirectoryURL: URL
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder
    private let adapters: [CapabilityHost: any CapabilityHostAdapter]

    private struct PersistedState: Codable {
        var installedCapabilities: [InstalledCapability]
    }

    init(
        fileManager: FileManager = .default,
        baseDirectory: URL = AppSupportPaths.baseDirectory,
        adapters: [any CapabilityHostAdapter] = CapabilityHost.allCases.map(NativeSkillCapabilityHostAdapter.init)
    ) {
        self.fileManager = fileManager
        let capabilitiesRoot = baseDirectory.appendingPathComponent("capabilities", isDirectory: true)
        self.stateURL = capabilitiesRoot.appendingPathComponent("state.json", isDirectory: false)
        self.repositoriesDirectoryURL = capabilitiesRoot.appendingPathComponent("repositories", isDirectory: true)
        self.adapters = Dictionary(uniqueKeysWithValues: adapters.map { ($0.host, $0) })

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
        hostStatuses = CapabilityHost.allCases.compactMap { host in
            adapters[host]?.detectStatus(fileManager: fileManager)
        }
        validateInstalledCapabilities()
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
            let source = try parseRepository(from: trimmed)
            let checkoutURL = try ensureCheckout(for: source)
            let revision = try currentRevision(in: checkoutURL)
            let candidates = try discoverCapabilityCandidates(in: checkoutURL, source: source)
            repositoryPreview = CapabilityRepositoryPreview(
                source: source,
                checkoutPath: checkoutURL.path,
                sourceRevision: revision,
                candidates: candidates,
                resolvedAt: .now
            )
            lastStatusMessage = "Parsed \(candidates.count) capability resource\(candidates.count == 1 ? "" : "s") from \(source.id)."
        } catch {
            repositoryPreview = nil
            lastErrorMessage = error.localizedDescription
        }
    }

    func install(
        preview: CapabilityRepositoryPreview,
        candidate: ResolvedCapabilityCandidate,
        on hosts: Set<CapabilityHost>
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
            var installations: [CapabilityInstallation] = []
            for host in targetHosts.sorted(by: { $0.displayName < $1.displayName }) {
                guard let adapter = adapters[host], adapter.supports(candidate) else { continue }
                let installation = try adapter.install(
                    candidate,
                    sourceRevision: preview.sourceRevision,
                    fileManager: fileManager
                )
                installations.append(installation)
            }

            guard !installations.isEmpty else {
                throw CapabilitiesManagerError.unsupportedRepository("No selected host supports this capability yet.")
            }

            upsertInstalledCapability(
                spec: candidate.spec,
                checkoutPath: preview.checkoutPath,
                sourceRevision: preview.sourceRevision,
                installations: installations
            )
            refresh()
            lastStatusMessage = "Installed \(candidate.spec.name) to \(installations.count) host\(installations.count == 1 ? "" : "s")."
        } catch {
            lastErrorMessage = error.localizedDescription
        }
    }

    func reinstall(_ capability: InstalledCapability) async {
        let targetHosts = Set(capability.installations.map(\.host))
        let sourcePath = capability.installations.first?.sourcePath ?? capability.checkoutPath
        let candidate = ResolvedCapabilityCandidate(spec: capability.spec, absolutePath: sourcePath)

        isInstalling = true
        lastErrorMessage = nil
        defer { isInstalling = false }

        do {
            var refreshedInstallations: [CapabilityInstallation] = []
            for host in targetHosts.sorted(by: { $0.displayName < $1.displayName }) {
                guard let adapter = adapters[host], adapter.supports(candidate) else { continue }
                let installation = try adapter.install(
                    candidate,
                    sourceRevision: capability.sourceRevision,
                    fileManager: fileManager
                )
                refreshedInstallations.append(installation)
            }

            upsertInstalledCapability(
                spec: capability.spec,
                checkoutPath: capability.checkoutPath,
                sourceRevision: capability.sourceRevision,
                installations: refreshedInstallations,
                existingID: capability.id,
                installedAt: capability.installedAt
            )
            refresh()
            lastStatusMessage = "Reinstalled \(capability.spec.name)."
        } catch {
            lastErrorMessage = error.localizedDescription
        }
    }

    private func validateInstalledCapabilities() {
        installedCapabilities = installedCapabilities
            .map { capability in
                var copy = capability
                copy.updatedAt = .now
                copy.installations = capability.installations.map { installation in
                    var updated = installation
                    if let adapter = adapters[installation.host] {
                        let health = adapter.health(for: installation, fileManager: fileManager)
                        updated.health = health
                        updated.detail = adapter.detail(for: installation, health: health)
                    }
                    updated.lastCheckedAt = .now
                    return updated
                }
                return copy
            }
            .sorted { $0.updatedAt > $1.updatedAt }
        persistState()
    }

    private func upsertInstalledCapability(
        spec: CapabilitySpec,
        checkoutPath: String,
        sourceRevision: String?,
        installations: [CapabilityInstallation],
        existingID: UUID? = nil,
        installedAt: Date = .now
    ) {
        let capability = InstalledCapability(
            id: existingID ?? UUID(),
            spec: spec,
            checkoutPath: checkoutPath,
            sourceRevision: sourceRevision,
            installedAt: installedAt,
            updatedAt: .now,
            installations: installations
        )

        installedCapabilities.removeAll {
            $0.id == capability.id || $0.spec.id == capability.spec.id
        }
        installedCapabilities.insert(capability, at: 0)
        persistState()
    }

    private func parseRepository(from input: String) throws -> CapabilitySource {
        let trimmed = input.trimmingCharacters(in: CharacterSet(charactersIn: "/"))

        if let url = URL(string: trimmed), let host = url.host, host.contains("github.com") {
            let components = url.pathComponents.filter { $0 != "/" }
            guard components.count >= 2 else {
                throw CapabilitiesManagerError.invalidRepository("GitHub URL should look like github.com/owner/repo.")
            }
            let owner = components[0]
            let repository = components[1].replacingOccurrences(of: ".git", with: "")
            return CapabilitySource(
                owner: owner,
                repository: repository,
                canonicalURL: "https://github.com/\(owner)/\(repository)"
            )
        }

        let parts = trimmed.split(separator: "/").map(String.init)
        guard parts.count == 2, !parts[0].isEmpty, !parts[1].isEmpty else {
            throw CapabilitiesManagerError.invalidRepository("Use a GitHub URL or owner/repo.")
        }
        let owner = parts[0]
        let repository = parts[1].replacingOccurrences(of: ".git", with: "")
        return CapabilitySource(
            owner: owner,
            repository: repository,
            canonicalURL: "https://github.com/\(owner)/\(repository)"
        )
    }

    private func ensureCheckout(for source: CapabilitySource) throws -> URL {
        try fileManager.createDirectory(at: repositoriesDirectoryURL, withIntermediateDirectories: true)
        let checkoutURL = repositoriesDirectoryURL
            .appendingPathComponent(source.owner, isDirectory: true)
            .appendingPathComponent(source.repository, isDirectory: true)
        try fileManager.createDirectory(at: checkoutURL.deletingLastPathComponent(), withIntermediateDirectories: true)

        if fileManager.fileExists(atPath: checkoutURL.path) {
            _ = try runGit(arguments: ["-C", checkoutURL.path, "pull", "--ff-only"])
        } else {
            _ = try runGit(arguments: ["clone", source.canonicalURL, checkoutURL.path])
        }
        return checkoutURL
    }

    private func currentRevision(in checkoutURL: URL) throws -> String {
        try runGit(arguments: ["-C", checkoutURL.path, "rev-parse", "HEAD"]).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func discoverCapabilityCandidates(in checkoutURL: URL, source: CapabilitySource) throws -> [ResolvedCapabilityCandidate] {
        var candidates: [ResolvedCapabilityCandidate] = []

        if containsSkillDefinition(at: checkoutURL) {
            let spec = CapabilitySpec(
                id: "\(source.id):.",
                name: sanitizedCapabilityName(source.repository),
                kind: .skill,
                source: source,
                relativePath: ".",
                definitionFileName: definitionFileName(in: checkoutURL),
                supportedHosts: supportedHosts(for: .skill)
            )
            candidates.append(ResolvedCapabilityCandidate(spec: spec, absolutePath: checkoutURL.path))
        }

        let nestedSkillsDirectory = checkoutURL.appendingPathComponent("skills", isDirectory: true)
        let nestedSkillDirectories = try discoverNestedSkillDirectories(in: nestedSkillsDirectory)
        for directoryURL in nestedSkillDirectories {
            let relativePath = "skills/\(directoryURL.lastPathComponent)"
            let spec = CapabilitySpec(
                id: "\(source.id):\(relativePath)",
                name: sanitizedCapabilityName(directoryURL.lastPathComponent),
                kind: .skill,
                source: source,
                relativePath: relativePath,
                definitionFileName: definitionFileName(in: directoryURL),
                supportedHosts: supportedHosts(for: .skill)
            )
            candidates.append(ResolvedCapabilityCandidate(spec: spec, absolutePath: directoryURL.path))
        }

        guard !candidates.isEmpty else {
            throw CapabilitiesManagerError.unsupportedRepository("No supported capability resource was found. V1 currently parses skill-style repos only.")
        }
        return candidates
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
        fileManager.fileExists(atPath: directoryURL.appendingPathComponent("SKILL.md", isDirectory: false).path)
            || fileManager.fileExists(atPath: directoryURL.appendingPathComponent("AGENTS.md", isDirectory: false).path)
    }

    private func definitionFileName(in directoryURL: URL) -> String {
        if fileManager.fileExists(atPath: directoryURL.appendingPathComponent("SKILL.md", isDirectory: false).path) {
            return "SKILL.md"
        }
        return "AGENTS.md"
    }

    private func supportedHosts(for kind: CapabilityKind) -> [CapabilityHost] {
        CapabilityHost.allCases.filter { host in
            guard let adapter = adapters[host] else { return false }
            let probeSpec = CapabilitySpec(
                id: "probe",
                name: "probe",
                kind: kind,
                source: CapabilitySource(owner: "probe", repository: "probe", canonicalURL: ""),
                relativePath: ".",
                definitionFileName: "SKILL.md",
                supportedHosts: []
            )
            return adapter.supports(ResolvedCapabilityCandidate(spec: probeSpec, absolutePath: "/tmp/probe"))
        }
    }

    private func sanitizedCapabilityName(_ raw: String) -> String {
        raw
            .lowercased()
            .replacingOccurrences(of: "_", with: "-")
            .replacingOccurrences(of: " ", with: "-")
    }

    private func runGit(arguments: [String]) throws -> String {
        let process = Process()
        process.executableURL = URL(filePath: "/usr/bin/env")
        process.arguments = ["git"] + arguments

        let outputPipe = Pipe()
        process.standardOutput = outputPipe
        process.standardError = outputPipe

        try process.run()
        process.waitUntilExit()

        let data = outputPipe.fileHandleForReading.readDataToEndOfFile()
        let output = String(decoding: data, as: UTF8.self)
        guard process.terminationStatus == 0 else {
            throw CapabilitiesManagerError.gitCommandFailed(output.isEmpty ? "git command failed" : output)
        }
        return output
    }

    private func loadPersistedState() {
        guard let data = try? Data(contentsOf: stateURL) else { return }
        guard let persisted = try? decoder.decode(PersistedState.self, from: data) else { return }
        installedCapabilities = persisted.installedCapabilities
    }

    private func persistState() {
        do {
            try fileManager.createDirectory(at: stateURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            let data = try encoder.encode(PersistedState(installedCapabilities: installedCapabilities))
            try data.write(to: stateURL, options: .atomic)
        } catch {
            lastErrorMessage = error.localizedDescription
        }
    }
}

private enum CapabilitiesManagerError: LocalizedError {
    case invalidRepository(String)
    case unsupportedRepository(String)
    case gitCommandFailed(String)

    var errorDescription: String? {
        switch self {
        case .invalidRepository(let message),
             .unsupportedRepository(let message),
             .gitCommandFailed(let message):
            return message
        }
    }
}
