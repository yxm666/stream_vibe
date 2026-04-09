import SwiftUI

struct ClaudeIslandRootView: View {
    @ObservedObject var agentManager: AgentManager
    @ObservedObject var capabilitiesManager: CapabilitiesManager

    @State private var repositoryInput = ""
    @State private var selectedHosts: Set<CapabilityHost> = []
    @State private var selectedCandidatePath: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                hero

                HStack(alignment: .top, spacing: 16) {
                    pathCard(
                        title: "Bridge Socket",
                        subtitle: "Agent lifecycle events still flow through the local bridge.",
                        value: agentManager.socketPath
                    )
                    pathCard(
                        title: "Capability Store",
                        subtitle: "Claude Island only stores desired state and checkout cache here.",
                        value: AppSupportPaths.baseDirectory(named: "ClaudeIsland").appendingPathComponent("capabilities", isDirectory: true).path
                    )
                }

                architectureSection
                capabilityDiscoverySection
                hostsSection
                installedCapabilitiesSection
                terminalsSection
                recentRunsSection
            }
            .padding(28)
        }
        .background(ClaudeIslandTheme.windowBackground.ignoresSafeArea())
        .onAppear {
            syncSelectedHostsWithAvailability()
            syncSelectedCandidateWithPreview()
        }
        .onReceive(capabilitiesManager.$hostStatuses) { _ in
            syncSelectedHostsWithAvailability()
        }
        .onReceive(capabilitiesManager.$repositoryPreview) { _ in
            syncSelectedCandidateWithPreview()
        }
    }

    private var hero: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Agent Capability Control Plane")
                .font(ClaudeIslandTheme.heroFont)
                .foregroundStyle(ClaudeIslandTheme.ink)

            Text("V1 只做一件事: 把 GitHub 上的能力解析出来，安装到 Claude Code 和 Codex 的原生位置，然后持续知道它装在哪、什么版本、健康状态如何。")
                .font(ClaudeIslandTheme.bodyFont)
                .foregroundStyle(.secondary)
                .frame(maxWidth: 860, alignment: .leading)
        }
    }

    private var architectureSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            sectionHeader(
                title: "Product Boundary",
                subtitle: "不是再造一个 runtime，也不是再做一个 skills 目录，而是跨宿主的能力托管层。"
            )

            DetailCard(title: "MVP") {
                MetadataGrid(entries: [
                    ("Supported Hosts", "Claude Code, Codex"),
                    ("Supported Capability Types", "Skill"),
                    ("Supported Actions", "Detect, Install, Status, Reinstall"),
                    ("Install Mode", "Deploy into host-native locations, not Claude Island runtime")
                ])
            }
        }
    }

    private var capabilityDiscoverySection: some View {
        VStack(alignment: .leading, spacing: 14) {
            sectionHeader(
                title: "Capability Discovery",
                subtitle: "输入 GitHub repo，Claude Island 负责识别可托管能力，判断哪些宿主支持，再按原生方式发起安装。"
            )

            DetailCard(title: "GitHub Source") {
                VStack(alignment: .leading, spacing: 14) {
                    TextField("owner/repo or https://github.com/owner/repo", text: $repositoryInput)
                        .textFieldStyle(.roundedBorder)

                    HStack(spacing: 10) {
                        ForEach(capabilitiesManager.hostStatuses) { status in
                            Toggle(isOn: binding(for: status.host)) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(status.host.displayName)
                                    Text(status.availabilityReason)
                                        .font(.system(size: 11))
                                        .foregroundStyle(.secondary)
                                }
                            }
                            .toggleStyle(.checkbox)
                            .disabled(!status.isAvailable || capabilitiesManager.isInstalling || capabilitiesManager.isResolvingPreview)
                        }
                    }

                    HStack(spacing: 12) {
                        Button(capabilitiesManager.isResolvingPreview ? "Parsing…" : "Parse Capability") {
                            Task {
                                await capabilitiesManager.previewRepository(from: repositoryInput)
                            }
                        }
                        .buttonStyle(ClaudeIslandButtonStyle(tint: ClaudeIslandTheme.running))
                        .disabled(capabilitiesManager.isInstalling || capabilitiesManager.isResolvingPreview || repositoryInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                        if let preview = capabilitiesManager.repositoryPreview,
                           let selectedCandidate = selectedCandidate(from: preview) {
                            Button(capabilitiesManager.isInstalling ? "Installing…" : "Install To Selected Hosts") {
                                Task {
                                    await capabilitiesManager.install(
                                        preview: preview,
                                        candidate: selectedCandidate,
                                        on: selectedHosts
                                    )
                                }
                            }
                            .buttonStyle(ClaudeIslandButtonStyle(tint: ClaudeIslandTheme.attention))
                            .disabled(capabilitiesManager.isInstalling || capabilitiesManager.isResolvingPreview || selectedHosts.isEmpty)
                        }

                        Button("Refresh Status") {
                            capabilitiesManager.refresh()
                        }
                        .buttonStyle(ClaudeIslandButtonStyle(tint: ClaudeIslandTheme.muted))
                        .disabled(capabilitiesManager.isInstalling || capabilitiesManager.isResolvingPreview)
                    }

                    if let error = capabilitiesManager.lastErrorMessage {
                        Text(error)
                            .font(.system(size: 12, weight: .medium, design: .rounded))
                            .foregroundStyle(ClaudeIslandTheme.failed)
                    } else {
                        Text(capabilitiesManager.lastStatusMessage)
                            .font(.system(size: 12, weight: .medium, design: .rounded))
                            .foregroundStyle(.secondary)
                    }
                }
            }

            if let preview = capabilitiesManager.repositoryPreview {
                DetailCard(title: "Parsed Capability Candidates") {
                    VStack(alignment: .leading, spacing: 14) {
                        MetadataGrid(entries: [
                            ("Repository", preview.source.id),
                            ("Canonical URL", preview.source.canonicalURL),
                            ("Checkout Path", preview.checkoutPath),
                            ("Git Revision", preview.sourceRevision ?? "Unavailable")
                        ])

                        VStack(alignment: .leading, spacing: 10) {
                            ForEach(preview.candidates) { candidate in
                                Button {
                                    selectedCandidatePath = candidate.absolutePath
                                } label: {
                                    HStack(alignment: .top, spacing: 12) {
                                        Circle()
                                            .fill(selectedCandidatePath == candidate.absolutePath ? ClaudeIslandTheme.running : ClaudeIslandTheme.muted.opacity(0.45))
                                            .frame(width: 10, height: 10)
                                            .padding(.top, 4)

                                        VStack(alignment: .leading, spacing: 5) {
                                            HStack(spacing: 8) {
                                                Text(candidate.spec.name)
                                                    .font(ClaudeIslandTheme.cardTitleFont)
                                                    .foregroundStyle(.primary)
                                                StatusBadge(label: candidate.spec.kind.displayName, tint: ClaudeIslandTheme.running)
                                            }

                                            Text("\(candidate.spec.relativePath)/\(candidate.spec.definitionFileName)")
                                                .font(.system(size: 11, weight: .medium, design: .monospaced))
                                                .foregroundStyle(.secondary)

                                            Text(candidate.absolutePath)
                                                .font(.system(size: 11, weight: .medium, design: .monospaced))
                                                .foregroundStyle(.secondary)
                                                .textSelection(.enabled)

                                            HStack(spacing: 8) {
                                                ForEach(candidate.spec.supportedHosts, id: \.self) { host in
                                                    InfoBadge(text: host.displayName)
                                                }
                                            }
                                        }

                                        Spacer(minLength: 12)

                                        if selectedCandidatePath == candidate.absolutePath {
                                            StatusBadge(label: "Selected", tint: ClaudeIslandTheme.running)
                                        }
                                    }
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(14)
                                    .background(
                                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                                            .fill(Color.white.opacity(selectedCandidatePath == candidate.absolutePath ? 0.84 : 0.62))
                                    )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
            }
        }
    }

    private var hostsSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            sectionHeader(
                title: "Host Adapters",
                subtitle: "Claude Island 维护的不是技能目录，而是宿主适配器。它负责探测原生安装目录、执行原生安装方式、再回读状态。"
            )

            VStack(spacing: 12) {
                ForEach(capabilitiesManager.hostStatuses) { status in
                    DetailCard(title: status.host.displayName) {
                        VStack(alignment: .leading, spacing: 12) {
                            HStack(spacing: 10) {
                                StatusBadge(
                                    label: status.isAvailable ? "Available" : "Unavailable",
                                    tint: status.isAvailable ? ClaudeIslandTheme.completed : ClaudeIslandTheme.failed
                                )
                                InfoBadge(text: status.availabilityReason)
                            }

                            MetadataGrid(entries: [
                                ("Host", status.host.rawValue),
                                ("Native Install Path", status.nativeInstallPath),
                                ("Adapter Scope", "Detect, Install, Status")
                            ])
                        }
                    }
                }
            }
        }
    }

    private var installedCapabilitiesSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            sectionHeader(
                title: "Installed Capabilities",
                subtitle: "统一状态表只记录期望与实际安装状态。真正执行仍然发生在宿主原生位置。"
            )

            if capabilitiesManager.installedCapabilities.isEmpty {
                EmptyStateCard(
                    title: "Nothing managed yet",
                    message: "先解析一个 GitHub repo 并安装一个 capability，这里才会出现托管记录。"
                )
            } else {
                VStack(spacing: 12) {
                    ForEach(capabilitiesManager.installedCapabilities) { capability in
                        DetailCard(title: capability.spec.name) {
                            VStack(alignment: .leading, spacing: 12) {
                                HStack(alignment: .top) {
                                    VStack(alignment: .leading, spacing: 5) {
                                        HStack(spacing: 8) {
                                            StatusBadge(label: capability.spec.kind.displayName, tint: ClaudeIslandTheme.running)
                                            if let revision = capability.sourceRevision {
                                                InfoBadge(text: String(revision.prefix(7)))
                                            }
                                        }

                                        Text(capability.spec.source.canonicalURL)
                                            .font(.system(size: 11, weight: .medium, design: .monospaced))
                                            .foregroundStyle(.secondary)
                                            .textSelection(.enabled)

                                        Text(capability.checkoutPath)
                                            .font(.system(size: 11, weight: .medium, design: .monospaced))
                                            .foregroundStyle(.secondary)
                                            .textSelection(.enabled)
                                    }

                                    Spacer(minLength: 16)

                                    Button("Reinstall") {
                                        Task { await capabilitiesManager.reinstall(capability) }
                                    }
                                    .buttonStyle(ClaudeIslandButtonStyle(tint: ClaudeIslandTheme.attention))
                                    .disabled(capabilitiesManager.isInstalling || capabilitiesManager.isResolvingPreview)
                                }

                                MetadataGrid(entries: [
                                    ("Capability ID", capability.spec.id),
                                    ("Relative Resource Path", capability.spec.relativePath),
                                    ("Last Updated", capability.updatedAt.formatted(date: .abbreviated, time: .shortened))
                                ])

                                ForEach(capability.installations) { installation in
                                    VStack(alignment: .leading, spacing: 6) {
                                        HStack {
                                            Text(installation.host.displayName)
                                                .font(.system(size: 12, weight: .semibold, design: .rounded))
                                            Spacer()
                                            StatusBadge(
                                                label: installation.health.rawValue.capitalized,
                                                tint: healthColor(for: installation.health)
                                            )
                                        }

                                        if let detail = installation.detail {
                                            Text(detail)
                                                .font(.system(size: 11, weight: .medium, design: .monospaced))
                                                .foregroundStyle(.secondary)
                                                .textSelection(.enabled)
                                        }
                                    }
                                    .padding(12)
                                    .background(
                                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                                            .fill(Color.white.opacity(0.56))
                                    )
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    private var terminalsSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            sectionHeader(
                title: "Detected Terminals",
                subtitle: "原有 bridge 和 terminal 能力仍保留，但降级为控制面的辅助信息。"
            )

            if agentManager.sessions.isEmpty {
                EmptyStateCard(
                    title: "No supported terminal sessions",
                    message: "当前没有探测到 WezTerm、tmux、Ghostty、iTerm2、Warp、VS Code 或 Cursor 会话。"
                )
            } else {
                VStack(spacing: 12) {
                    ForEach(agentManager.sessions) { session in
                        SessionConfigCard(agentManager: agentManager, session: session)
                    }
                }
            }
        }
    }

    private var recentRunsSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            sectionHeader(
                title: "Recent Agent Activity",
                subtitle: "运行态依旧存在，但它现在服务于能力控制面，而不是产品主叙事。"
            )

            if agentManager.runs.isEmpty {
                EmptyStateCard(
                    title: "Waiting for bridge events",
                    message: "当 hook 开始往 socket 发消息后，这里会显示最近的 agent 运行记录。"
                )
            } else {
                VStack(spacing: 12) {
                    ForEach(agentManager.runs.prefix(5)) { run in
                        RunStatusCard(agentManager: agentManager, run: run)
                    }
                }
            }
        }
    }

    private func sectionHeader(title: String, subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(ClaudeIslandTheme.sectionFont)
                .foregroundStyle(ClaudeIslandTheme.ink)

            Text(subtitle)
                .font(ClaudeIslandTheme.bodyFont)
                .foregroundStyle(.secondary)
        }
    }

    private func pathCard(title: String, subtitle: String, value: String) -> some View {
        DetailCard(title: title) {
            VStack(alignment: .leading, spacing: 8) {
                Text(subtitle)
                    .font(ClaudeIslandTheme.bodyFont)
                    .foregroundStyle(.secondary)

                Text(value)
                    .font(.system(size: 12, weight: .medium, design: .monospaced))
                    .foregroundStyle(.primary)
                    .textSelection(.enabled)
            }
        }
    }

    private func binding(for host: CapabilityHost) -> Binding<Bool> {
        Binding(
            get: { selectedHosts.contains(host) },
            set: { isSelected in
                if isSelected {
                    selectedHosts.insert(host)
                } else {
                    selectedHosts.remove(host)
                }
            }
        )
    }

    private func syncSelectedHostsWithAvailability() {
        let availableHosts = Set(capabilitiesManager.hostStatuses.filter { $0.isAvailable }.map(\.host))
        if selectedHosts.isEmpty {
            selectedHosts = availableHosts
        } else {
            selectedHosts = selectedHosts.intersection(availableHosts)
            if selectedHosts.isEmpty {
                selectedHosts = availableHosts
            }
        }
    }

    private func syncSelectedCandidateWithPreview() {
        guard let preview = capabilitiesManager.repositoryPreview else {
            selectedCandidatePath = nil
            return
        }

        if let selectedCandidatePath,
           preview.candidates.contains(where: { $0.absolutePath == selectedCandidatePath }) {
            return
        }

        selectedCandidatePath = preview.candidates.first?.absolutePath
    }

    private func selectedCandidate(from preview: CapabilityRepositoryPreview) -> ResolvedCapabilityCandidate? {
        if let selectedCandidatePath {
            return preview.candidates.first(where: { $0.absolutePath == selectedCandidatePath })
        }
        return preview.candidates.first
    }

    private func healthColor(for health: CapabilityInstallHealth) -> Color {
        switch health {
        case .installed:
            return ClaudeIslandTheme.completed
        case .missing:
            return ClaudeIslandTheme.attention
        case .failed, .conflict:
            return ClaudeIslandTheme.failed
        }
    }
}

private struct SessionConfigCard: View {
    @ObservedObject var agentManager: AgentManager
    let session: Session

    var body: some View {
        DetailCard(title: session.label) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 10) {
                    StatusBadge(label: session.state.rawValue.capitalized, tint: stateColor)
                    InfoBadge(text: session.terminalType.displayName)
                    if let process = session.currentProcess, !process.isEmpty {
                        InfoBadge(text: process)
                    }
                }

                MetadataGrid(entries: [
                    ("Session ID", session.id),
                    ("Working Directory", session.workingDirectory ?? "Unavailable"),
                    ("Window Title", session.windowTitle ?? "Unavailable"),
                    ("Last Activity", session.lastActivity.formatted(date: .abbreviated, time: .shortened))
                ])

                HStack(spacing: 12) {
                    Button("Focus") {
                        Task { await agentManager.focus(session) }
                    }
                    .buttonStyle(ClaudeIslandButtonStyle(tint: ClaudeIslandTheme.running))
                    .disabled(!agentManager.canFocus(session))

                    Button("Interrupt") {
                        Task { await agentManager.interrupt(session) }
                    }
                    .buttonStyle(ClaudeIslandButtonStyle(tint: ClaudeIslandTheme.failed))
                    .disabled(!agentManager.canInterrupt(session))
                }
            }
        }
    }

    private var stateColor: Color {
        switch session.state {
        case .idle: return ClaudeIslandTheme.completed
        case .running: return ClaudeIslandTheme.attention
        case .error: return ClaudeIslandTheme.failed
        case .stopped: return ClaudeIslandTheme.muted
        }
    }
}

private struct RunStatusCard: View {
    @ObservedObject var agentManager: AgentManager
    let run: AgentRun

    var body: some View {
        DetailCard(title: run.title) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 10) {
                    StatusBadge(label: run.status.displayLabel, tint: statusColor)
                    InfoBadge(text: run.provider.displayName)
                    if let linked = agentManager.session(for: run) {
                        InfoBadge(text: linked.label)
                    }
                }

                if let latestMessage = run.latestMessage, !latestMessage.isEmpty {
                    Text(latestMessage)
                        .font(ClaudeIslandTheme.bodyFont)
                        .foregroundStyle(.primary)
                }

                MetadataGrid(entries: [
                    ("Run ID", run.id),
                    ("Project Path", run.projectPath ?? "Unavailable"),
                    ("Last Updated", run.lastUpdated.formatted(date: .abbreviated, time: .shortened))
                ])
            }
        }
    }

    private var statusColor: Color {
        switch run.status {
        case .starting, .running: return ClaudeIslandTheme.running
        case .waitingApproval, .waitingInput: return ClaudeIslandTheme.attention
        case .completed: return ClaudeIslandTheme.completed
        case .failed: return ClaudeIslandTheme.failed
        case .idle: return ClaudeIslandTheme.muted
        }
    }
}

private struct EmptyStateCard: View {
    let title: String
    let message: String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(ClaudeIslandTheme.cardTitleFont)
                .foregroundStyle(ClaudeIslandTheme.ink)

            Text(message)
                .font(ClaudeIslandTheme.bodyFont)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(22)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(Color.white.opacity(0.72))
        )
    }
}

private struct DetailCard<Content: View>: View {
    let title: String
    let content: Content

    init(title: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(title.uppercased())
                .font(.system(size: 11, weight: .bold, design: .monospaced))
                .foregroundStyle(.secondary)

            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(20)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(Color.white.opacity(0.78))
        )
    }
}

private struct MetadataGrid: View {
    let entries: [(String, String)]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(entries, id: \.0) { label, value in
                VStack(alignment: .leading, spacing: 4) {
                    Text(label)
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .foregroundStyle(.secondary)

                    Text(value)
                        .font(ClaudeIslandTheme.bodyFont)
                        .foregroundStyle(.primary)
                        .textSelection(.enabled)
                }
            }
        }
    }
}

private struct InfoBadge: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(size: 11, weight: .medium, design: .monospaced))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(
                Capsule()
                    .fill(Color.white.opacity(0.72))
            )
    }
}

private struct StatusBadge: View {
    let label: String
    let tint: Color

    var body: some View {
        Text(label)
            .font(.system(size: 11, weight: .bold, design: .monospaced))
            .foregroundStyle(tint)
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(
                Capsule()
                    .fill(tint.opacity(0.12))
            )
    }
}

private struct ClaudeIslandButtonStyle: ButtonStyle {
    let tint: Color

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12, weight: .bold, design: .monospaced))
            .foregroundStyle(.white)
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .background(
                Capsule()
                    .fill(tint.opacity(configuration.isPressed ? 0.8 : 1.0))
            )
    }
}

private enum ClaudeIslandTheme {
    static let windowBackground = LinearGradient(
        colors: [
            Color(red: 0.95, green: 0.93, blue: 0.87),
            Color(red: 0.86, green: 0.92, blue: 0.90)
        ],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    static let ink = Color(red: 0.14, green: 0.17, blue: 0.15)
    static let running = Color(red: 0.09, green: 0.49, blue: 0.56)
    static let attention = Color(red: 0.86, green: 0.49, blue: 0.22)
    static let completed = Color(red: 0.25, green: 0.57, blue: 0.33)
    static let failed = Color(red: 0.73, green: 0.24, blue: 0.22)
    static let muted = Color(red: 0.47, green: 0.52, blue: 0.49)

    static let heroFont = Font.system(size: 30, weight: .bold, design: .serif)
    static let sectionFont = Font.system(size: 21, weight: .bold, design: .serif)
    static let cardTitleFont = Font.system(size: 18, weight: .bold, design: .serif)
    static let bodyFont = Font.system(size: 14, weight: .medium, design: .rounded)
}
