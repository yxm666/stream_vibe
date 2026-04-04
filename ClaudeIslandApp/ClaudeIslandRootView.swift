import SwiftUI

private enum ClaudeIslandSelection: Hashable {
    case overview
    case run(String)
    case session(String)
}

struct ClaudeIslandRootView: View {
    @ObservedObject var agentManager: AgentManager

    @State private var selection: ClaudeIslandSelection? = .overview

    var body: some View {
        NavigationSplitView {
            sidebar
        } detail: {
            detail
        }
        .navigationSplitViewStyle(.balanced)
        .background(ClaudeIslandTheme.windowBackground.ignoresSafeArea())
        .onAppear {
            reconcileSelection()
        }
        .onChange(of: agentManager.runs.map(\.id)) { _, _ in
            reconcileSelection()
        }
        .onChange(of: agentManager.sessions.map(\.id)) { _, _ in
            reconcileSelection()
        }
    }

    private var sidebar: some View {
        List(selection: $selection) {
            Section {
                Label("Overview", systemImage: "square.grid.2x2.fill")
                    .tag(ClaudeIslandSelection.overview)
            }

            Section("Active Runs") {
                if agentManager.runs.isEmpty {
                    Text("No agent activity yet")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(agentManager.runs) { run in
                        SidebarRunRow(run: run)
                            .tag(ClaudeIslandSelection.run(run.id))
                    }
                }
            }

            Section("Terminal Sessions") {
                if agentManager.sessions.isEmpty {
                    Text("No supported terminals detected")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(agentManager.sessions) { session in
                        SidebarSessionRow(session: session)
                            .tag(ClaudeIslandSelection.session(session.id))
                    }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(ClaudeIslandTheme.sidebarBackground)
        .navigationTitle("Claude Island")
    }

    @ViewBuilder
    private var detail: some View {
        switch selection ?? .overview {
        case .overview:
            OverviewPanel(agentManager: agentManager)
        case .run(let id):
            if let run = agentManager.runs.first(where: { $0.id == id }) {
                RunDetailPanel(agentManager: agentManager, run: run)
            } else {
                OverviewPanel(agentManager: agentManager)
            }
        case .session(let id):
            if let session = agentManager.sessions.first(where: { $0.id == id }) {
                SessionDetailPanel(agentManager: agentManager, session: session)
            } else {
                OverviewPanel(agentManager: agentManager)
            }
        }
    }

    private func reconcileSelection() {
        switch selection {
        case .overview, .none:
            selection = .overview
        case .run(let id):
            if !agentManager.runs.contains(where: { $0.id == id }) {
                selection = .overview
            }
        case .session(let id):
            if !agentManager.sessions.contains(where: { $0.id == id }) {
                selection = .overview
            }
        }
    }
}

private struct SidebarRunRow: View {
    let run: AgentRun

    var body: some View {
        HStack(spacing: 10) {
            Circle()
                .fill(statusColor)
                .frame(width: 8, height: 8)

            VStack(alignment: .leading, spacing: 3) {
                Text(run.title)
                    .font(ClaudeIslandTheme.sidebarTitleFont)
                    .foregroundStyle(.primary)
                    .lineLimit(1)

                Text(run.provider.displayName)
                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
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

private struct SidebarSessionRow: View {
    let session: Session

    var body: some View {
        HStack(spacing: 10) {
            Circle()
                .fill(stateColor)
                .frame(width: 8, height: 8)

            VStack(alignment: .leading, spacing: 3) {
                Text(session.label)
                    .font(ClaudeIslandTheme.sidebarTitleFont)
                    .foregroundStyle(.primary)
                    .lineLimit(1)

                Text(session.terminalType.displayName)
                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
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

private struct OverviewPanel: View {
    @ObservedObject var agentManager: AgentManager

    private var attentionCount: Int {
        agentManager.runs.filter(\.hasPendingInteraction).count
    }

    private var runningCount: Int {
        agentManager.runs.filter { $0.status == .running || $0.status == .starting }.count
    }

    private var failedCount: Int {
        agentManager.runs.filter { $0.status == .failed }.count
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Native control room for local coding agents")
                        .font(ClaudeIslandTheme.heroFont)
                        .foregroundStyle(ClaudeIslandTheme.ink)

                    Text("Runs, approvals, terminal links, and bridge status stay in one regular macOS window instead of a notch overlay.")
                        .font(ClaudeIslandTheme.bodyFont)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: 760, alignment: .leading)
                }

                HStack(spacing: 16) {
                    MetricCard(title: "Attention", value: "\(attentionCount)", tint: ClaudeIslandTheme.attention)
                    MetricCard(title: "Running", value: "\(runningCount)", tint: ClaudeIslandTheme.running)
                    MetricCard(title: "Failed", value: "\(failedCount)", tint: ClaudeIslandTheme.failed)
                    MetricCard(title: "Sessions", value: "\(agentManager.sessions.count)", tint: ClaudeIslandTheme.completed)
                }

                HStack(alignment: .top, spacing: 16) {
                    PathCard(title: "Bridge Socket", value: agentManager.socketPath)
                    PathCard(title: "Outbox", value: agentManager.outboxPath)
                }

                VStack(alignment: .leading, spacing: 14) {
                    SectionHeader(title: "Recent Runs", subtitle: "Most recent activity across connected agents.")

                    if agentManager.runs.isEmpty {
                        EmptyStateCard(
                            title: "Waiting for agent events",
                            message: "When a hook sends a bridge message, the run list will appear here."
                        )
                    } else {
                        ForEach(agentManager.runs.prefix(4)) { run in
                            OverviewRunCard(run: run, linkedSession: agentManager.session(for: run))
                        }
                    }
                }
            }
            .padding(28)
        }
        .background(ClaudeIslandTheme.windowBackground)
    }
}

private struct RunDetailPanel: View {
    @ObservedObject var agentManager: AgentManager
    let run: AgentRun

    @State private var draftAnswer = ""

    private var linkedSession: Session? {
        agentManager.session(for: run)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                detailHeader

                actionRow

                if let approval = run.pendingApproval {
                    approvalCard(approval)
                }

                if let question = run.pendingQuestion {
                    questionCard(question)
                }

                if let latestMessage = run.latestMessage, !latestMessage.isEmpty {
                    DetailCard(title: "Latest Message") {
                        Text(latestMessage)
                            .font(ClaudeIslandTheme.bodyFont)
                            .foregroundStyle(.primary)
                            .textSelection(.enabled)
                    }
                }

                if !run.plan.isEmpty {
                    DetailCard(title: "Plan") {
                        VStack(alignment: .leading, spacing: 10) {
                            ForEach(Array(run.plan.enumerated()), id: \.offset) { index, item in
                                HStack(alignment: .top, spacing: 10) {
                                    Text("\(index + 1).")
                                        .font(.system(size: 12, weight: .bold, design: .monospaced))
                                        .foregroundStyle(.secondary)
                                    Text(item)
                                        .font(ClaudeIslandTheme.bodyFont)
                                        .foregroundStyle(.primary)
                                }
                            }
                        }
                    }
                }

                if !run.recentActivities.isEmpty {
                    DetailCard(title: "Recent Activity") {
                        VStack(alignment: .leading, spacing: 12) {
                            ForEach(run.recentActivities, id: \.timestamp) { activity in
                                HStack(alignment: .top, spacing: 10) {
                                    Image(systemName: activity.icon)
                                        .foregroundStyle(ClaudeIslandTheme.running)
                                        .frame(width: 16)

                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(activity.description)
                                            .font(ClaudeIslandTheme.bodyFont)
                                            .foregroundStyle(.primary)
                                        if let target = activity.target, !target.isEmpty {
                                            Text(target)
                                                .font(.system(size: 11, weight: .medium, design: .monospaced))
                                                .foregroundStyle(.secondary)
                                                .textSelection(.enabled)
                                        }
                                    }

                                    Spacer(minLength: 12)

                                    Text(activity.timestamp.formatted(date: .omitted, time: .shortened))
                                        .font(.system(size: 11, weight: .medium, design: .monospaced))
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                }

                DetailCard(title: "Run Metadata") {
                    MetadataGrid(entries: metadataEntries)
                }
            }
            .padding(28)
        }
        .background(ClaudeIslandTheme.windowBackground)
    }

    private var detailHeader: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(run.title)
                        .font(ClaudeIslandTheme.heroFont)
                        .foregroundStyle(ClaudeIslandTheme.ink)

                    if let detail = run.detail, !detail.isEmpty {
                        Text(detail)
                            .font(ClaudeIslandTheme.bodyFont)
                            .foregroundStyle(.secondary)
                    }
                }

                Spacer(minLength: 16)

                StatusBadge(label: run.status.displayLabel, tint: statusColor)
            }

            HStack(spacing: 10) {
                InfoBadge(text: run.provider.displayName)
                if let session = linkedSession {
                    InfoBadge(text: session.terminalType.displayName)
                }
                InfoBadge(text: run.lastUpdated.formatted(date: .omitted, time: .shortened))
            }
        }
    }

    private var actionRow: some View {
        HStack(spacing: 12) {
            Button("Focus Terminal") {
                Task { await agentManager.focus(run) }
            }
            .buttonStyle(ClaudeIslandButtonStyle(tint: ClaudeIslandTheme.running))
            .disabled(!agentManager.canFocus(run))

            Button("Interrupt") {
                Task { await agentManager.interrupt(run) }
            }
            .buttonStyle(ClaudeIslandButtonStyle(tint: ClaudeIslandTheme.failed))
            .disabled(!agentManager.canInterrupt(run))
        }
    }

    private func approvalCard(_ approval: ApprovalRequest) -> some View {
        DetailCard(title: "Approval Needed") {
            VStack(alignment: .leading, spacing: 12) {
                Text(approval.summary)
                    .font(ClaudeIslandTheme.bodyFont)
                    .foregroundStyle(.primary)

                if let command = approval.command, !command.isEmpty {
                    Text(command)
                        .font(.system(size: 12, weight: .medium, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                }

                if let files = approval.files, !files.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(files, id: \.path) { file in
                            HStack {
                                Text(URL(fileURLWithPath: file.path).lastPathComponent)
                                    .font(ClaudeIslandTheme.bodyFont)
                                Spacer()
                                if let additions = file.additions {
                                    Text("+\(additions)")
                                        .foregroundStyle(ClaudeIslandTheme.completed)
                                }
                                if let deletions = file.deletions {
                                    Text("-\(deletions)")
                                        .foregroundStyle(ClaudeIslandTheme.failed)
                                }
                            }
                            .font(.system(size: 12, weight: .medium, design: .monospaced))
                        }
                    }
                }

                HStack(spacing: 12) {
                    Button("Deny") {
                        agentManager.approve(run, approved: false)
                    }
                    .buttonStyle(ClaudeIslandButtonStyle(tint: ClaudeIslandTheme.failed))

                    Button("Approve") {
                        agentManager.approve(run, approved: true)
                    }
                    .buttonStyle(ClaudeIslandButtonStyle(tint: ClaudeIslandTheme.running))
                }
            }
        }
    }

    private func questionCard(_ question: QuestionRequest) -> some View {
        DetailCard(title: "Reply Required") {
            VStack(alignment: .leading, spacing: 12) {
                Text(question.prompt)
                    .font(ClaudeIslandTheme.bodyFont)
                    .foregroundStyle(.primary)

                if let options = question.options, !options.isEmpty {
                    HStack(spacing: 10) {
                        ForEach(options, id: \.value) { option in
                            Button(option.label) {
                                agentManager.submitAnswer(option.value, for: run)
                            }
                            .buttonStyle(ClaudeIslandButtonStyle(tint: ClaudeIslandTheme.running))
                        }
                    }
                } else {
                    HStack(spacing: 12) {
                        TextField(question.placeholder ?? "Reply", text: $draftAnswer)
                            .textFieldStyle(.roundedBorder)

                        Button("Send") {
                            let answer = draftAnswer
                            draftAnswer = ""
                            agentManager.submitAnswer(answer, for: run)
                        }
                        .buttonStyle(ClaudeIslandButtonStyle(tint: ClaudeIslandTheme.running))
                    }
                }
            }
        }
    }

    private var metadataEntries: [(String, String)] {
        [
            ("Run ID", run.id),
            ("Project", run.projectPath ?? "Unavailable"),
            ("Linked Session", linkedSession?.label ?? "Not linked"),
            ("Last Error", run.lastError ?? "None")
        ]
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

private struct SessionDetailPanel: View {
    @ObservedObject var agentManager: AgentManager
    let session: Session

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(alignment: .top) {
                        VStack(alignment: .leading, spacing: 8) {
                            Text(session.label)
                                .font(ClaudeIslandTheme.heroFont)
                                .foregroundStyle(ClaudeIslandTheme.ink)

                            Text(session.terminalType.displayName)
                                .font(ClaudeIslandTheme.bodyFont)
                                .foregroundStyle(.secondary)
                        }

                        Spacer(minLength: 16)

                        StatusBadge(label: session.state.rawValue.capitalized, tint: stateColor)
                    }

                    HStack(spacing: 10) {
                        InfoBadge(text: session.id)
                        if let process = session.currentProcess {
                            InfoBadge(text: process)
                        }
                    }
                }

                HStack(spacing: 12) {
                    Button("Focus Terminal") {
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

                DetailCard(title: "Session Metadata") {
                    MetadataGrid(entries: [
                        ("Working Directory", session.workingDirectory ?? "Unavailable"),
                        ("Window Title", session.windowTitle ?? "Unavailable"),
                        ("Shell PID", session.shellPID.map(String.init) ?? "Unavailable"),
                        ("Last Activity", session.lastActivity.formatted(date: .abbreviated, time: .shortened))
                    ])
                }
            }
            .padding(28)
        }
        .background(ClaudeIslandTheme.windowBackground)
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

private struct MetricCard: View {
    let title: String
    let value: String
    let tint: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title.uppercased())
                .font(.system(size: 11, weight: .bold, design: .monospaced))
                .foregroundStyle(.secondary)

            Text(value)
                .font(.system(size: 32, weight: .bold, design: .serif))
                .foregroundStyle(ClaudeIslandTheme.ink)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(20)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [tint.opacity(0.22), Color.white.opacity(0.72)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
        )
    }
}

private struct PathCard: View {
    let title: String
    let value: String

    var body: some View {
        DetailCard(title: title) {
            Text(value)
                .font(.system(size: 12, weight: .medium, design: .monospaced))
                .foregroundStyle(.primary)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

private struct OverviewRunCard: View {
    let run: AgentRun
    let linkedSession: Session?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(run.title)
                    .font(ClaudeIslandTheme.cardTitleFont)
                    .foregroundStyle(.primary)

                Spacer(minLength: 12)

                StatusBadge(label: run.status.displayLabel, tint: tint)
            }

            if let latestMessage = run.latestMessage, !latestMessage.isEmpty {
                Text(latestMessage)
                    .font(ClaudeIslandTheme.bodyFont)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }

            HStack(spacing: 10) {
                InfoBadge(text: run.provider.displayName)
                if let linkedSession {
                    InfoBadge(text: linkedSession.label)
                }
                InfoBadge(text: run.lastUpdated.formatted(date: .omitted, time: .shortened))
            }
        }
        .padding(18)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(Color.white.opacity(0.72))
        )
    }

    private var tint: Color {
        switch run.status {
        case .starting, .running: return ClaudeIslandTheme.running
        case .waitingApproval, .waitingInput: return ClaudeIslandTheme.attention
        case .completed: return ClaudeIslandTheme.completed
        case .failed: return ClaudeIslandTheme.failed
        case .idle: return ClaudeIslandTheme.muted
        }
    }
}

private struct SectionHeader: View {
    let title: String
    let subtitle: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(ClaudeIslandTheme.sectionFont)
                .foregroundStyle(ClaudeIslandTheme.ink)

            Text(subtitle)
                .font(ClaudeIslandTheme.bodyFont)
                .foregroundStyle(.secondary)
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
                .fill(Color.white.opacity(0.7))
        )
    }
}

private struct DetailCard<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content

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
                Capsule(style: .continuous)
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
                Capsule(style: .continuous)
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
                Capsule(style: .continuous)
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

    static let sidebarBackground = Color(red: 0.96, green: 0.94, blue: 0.89)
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
    static let sidebarTitleFont = Font.system(size: 13, weight: .semibold, design: .rounded)
}
