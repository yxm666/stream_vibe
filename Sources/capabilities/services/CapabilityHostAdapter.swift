import Foundation

protocol CapabilityHostAdapter {
    var host: CapabilityHost { get }

    func detectStatus(fileManager: FileManager) -> CapabilityHostStatus
    func supports(_ candidate: ResolvedCapabilityCandidate) -> Bool
    func install(
        _ candidate: ResolvedCapabilityCandidate,
        sourceRevision: String?,
        fileManager: FileManager
    ) throws -> CapabilityInstallation
    func health(for installation: CapabilityInstallation, fileManager: FileManager) -> CapabilityInstallHealth
    func detail(for installation: CapabilityInstallation, health: CapabilityInstallHealth) -> String?
}

struct NativeSkillCapabilityHostAdapter: CapabilityHostAdapter {
    let host: CapabilityHost

    func detectStatus(fileManager: FileManager) -> CapabilityHostStatus {
        let baseExists = fileManager.fileExists(atPath: host.baseDirectoryURL.path)
        let nativeDirectory = host.nativeInstallDirectoryURL(for: .skill)
        let commandExists = commandExistsInPATH(host.commandName)

        let reason: String
        if commandExists {
            reason = "CLI detected"
        } else if baseExists {
            reason = "Config directory detected"
        } else {
            reason = "CLI not detected yet"
        }

        return CapabilityHostStatus(
            host: host,
            isAvailable: commandExists || baseExists,
            availabilityReason: reason,
            nativeInstallPath: nativeDirectory.path
        )
    }

    func supports(_ candidate: ResolvedCapabilityCandidate) -> Bool {
        candidate.spec.kind == .skill
    }

    func install(
        _ candidate: ResolvedCapabilityCandidate,
        sourceRevision: String?,
        fileManager: FileManager
    ) throws -> CapabilityInstallation {
        let nativeDirectory = host.nativeInstallDirectoryURL(for: candidate.spec.kind)
        try fileManager.createDirectory(at: nativeDirectory, withIntermediateDirectories: true)

        let targetURL = nativeDirectory.appendingPathComponent(candidate.spec.name, isDirectory: true)
        if fileManager.fileExists(atPath: targetURL.path) {
            if let destination = try? fileManager.destinationOfSymbolicLink(atPath: targetURL.path),
               destination == candidate.absolutePath {
                return CapabilityInstallation(
                    host: host,
                    installPath: targetURL.path,
                    sourcePath: candidate.absolutePath,
                    health: .installed,
                    detail: targetURL.path,
                    installedRevision: sourceRevision,
                    lastCheckedAt: .now
                )
            }
            throw CapabilityInstallError.installConflict(
                "\(host.displayName) already has a different capability at \(targetURL.path)."
            )
        }

        try fileManager.createSymbolicLink(at: targetURL, withDestinationURL: URL(fileURLWithPath: candidate.absolutePath))
        return CapabilityInstallation(
            host: host,
            installPath: targetURL.path,
            sourcePath: candidate.absolutePath,
            health: .installed,
            detail: targetURL.path,
            installedRevision: sourceRevision,
            lastCheckedAt: .now
        )
    }

    func health(for installation: CapabilityInstallation, fileManager: FileManager) -> CapabilityInstallHealth {
        let linkExists = fileManager.fileExists(atPath: installation.installPath)
        let sourceExists = fileManager.fileExists(atPath: installation.sourcePath)
        guard linkExists else { return .missing }
        guard sourceExists else { return .failed }

        do {
            let destination = try fileManager.destinationOfSymbolicLink(atPath: installation.installPath)
            return destination == installation.sourcePath ? .installed : .conflict
        } catch {
            return .conflict
        }
    }

    func detail(for installation: CapabilityInstallation, health: CapabilityInstallHealth) -> String? {
        switch health {
        case .installed:
            return installation.installPath
        case .missing:
            return "Link missing at \(installation.installPath)"
        case .failed:
            return "Source missing at \(installation.sourcePath)"
        case .conflict:
            return "Target already exists but does not point to the managed source"
        }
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
}

enum CapabilityInstallError: LocalizedError {
    case installConflict(String)

    var errorDescription: String? {
        switch self {
        case .installConflict(let message):
            return message
        }
    }
}
