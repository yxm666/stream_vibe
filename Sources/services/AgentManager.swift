import Foundation

/// Central state container for agent runs plus terminal linkage.
@MainActor
final class AgentManager: ObservableObject {
    @Published private(set) var runs: [AgentRun] = []
    @Published private(set) var sessions: [Session] = []

    let socketPath: String
    let outboxPath: String

    private let bridgeServer: AgentBridgeServer
    private let responseWriter: AgentResponseWriter
    private var refreshTask: Task<Void, Never>?
    private var runsByID: [String: AgentRun] = [:]

    init(baseDirectory: URL = AppSupportPaths.baseDirectory) {
        AgentDebugLogger.baseDirectory = baseDirectory
        self.bridgeServer = AgentBridgeServer(baseDirectory: baseDirectory)
        self.responseWriter = AgentResponseWriter(baseDirectory: baseDirectory)
        self.socketPath = bridgeServer.socketURL.path
        self.outboxPath = responseWriter.outboxURL.path

        bridgeServer.onMessage = { [weak self] message in
            AgentDebugLogger.log("manager.enqueue run=\(message.runID)")
            Task { @MainActor [weak self] in
                AgentDebugLogger.log("manager.task.start run=\(message.runID)")
                self?.apply(message)
                AgentDebugLogger.log("manager.task.end run=\(message.runID)")
            }
        }
    }

    func start() {
        // Auto-discover and register terminal adapters
        AdapterRegistry.shared.autoDiscover()

        bridgeServer.start()
        startSessionRefreshLoop()
    }

    func stop() {
        refreshTask?.cancel()
        refreshTask = nil
        bridgeServer.stop()
    }

    // MARK: - Jump

    /// Jump to the terminal session linked to this run.
    /// Uses capability-aware routing: pane-level focus if available,
    /// otherwise window-level, with graceful fallback.
    func focus(_ run: AgentRun) async {
        guard let session = linkedSession(for: run) else {
            AgentDebugLogger.log("jump.noSession run=\(run.id)")
            return
        }

        await focus(session)
    }

    func focus(_ session: Session) async {
        let caps = AdapterRegistry.shared.capabilities(for: session.terminalType)

        if caps.contains(.focusToPane),
           let adapter = AdapterRegistry.shared.adapter(for: session) {
            AgentDebugLogger.log("jump.paneFocus session=\(session.id) type=\(session.terminalType.rawValue)")
            await adapter.focusSession(session)
            return
        }

        if caps.contains(.focusToWindow),
           let adapter = AdapterRegistry.shared.adapter(for: session) {
            AgentDebugLogger.log("jump.windowFocus session=\(session.id) type=\(session.terminalType.rawValue)")
            await adapter.focusSession(session)
            return
        }

        AgentDebugLogger.log("jump.fallback session=\(session.id)")
        activateTerminalApp(session.terminalType)
    }

    func interrupt(_ run: AgentRun) async {
        guard let session = linkedSession(for: run),
              let adapter = AdapterRegistry.shared.adapter(for: session) else { return }
        await interrupt(session, adapter: adapter)
    }

    func interrupt(_ session: Session) async {
        guard let adapter = AdapterRegistry.shared.adapter(for: session) else { return }
        await interrupt(session, adapter: adapter)
    }

    func session(for run: AgentRun) -> Session? {
        linkedSession(for: run)
    }

    func canFocus(_ run: AgentRun) -> Bool {
        guard let session = linkedSession(for: run) else { return false }
        return canFocus(session)
    }

    func canFocus(_ session: Session) -> Bool {
        let caps = AdapterRegistry.shared.capabilities(for: session.terminalType)
        return caps.contains(.focusToPane) || caps.contains(.focusToWindow) || session.terminalType != .tmux
    }

    func canInterrupt(_ run: AgentRun) -> Bool {
        guard let session = linkedSession(for: run) else { return false }
        return canInterrupt(session)
    }

    func canInterrupt(_ session: Session) -> Bool {
        let caps = AdapterRegistry.shared.capabilities(for: session.terminalType)
        return caps.contains(.sendKeys)
    }

    func approve(_ run: AgentRun, approved: Bool) {
        guard let approval = run.pendingApproval else { return }
        writeResponse(
            AgentBridgeResponse(
                runID: run.id,
                responseTo: approval.id,
                action: approved ? "approve" : "deny",
                approved: approved,
                answer: nil,
                timestamp: .now
            )
        )

        Task {
            if let session = linkedSession(for: run),
               let adapter = AdapterRegistry.shared.adapter(for: session) {
                let caps = AdapterRegistry.shared.capabilities(for: session.terminalType)
                if caps.contains(.sendKeys) {
                    let reply = approved ? "y" : "n"
                    _ = await adapter.execute(
                        QuickCommand(label: approved ? "Approve" : "Deny", template: .sendKeys("\(reply)\n")),
                        in: session
                    )
                    await refreshSessions()
                }
            }
        }

        updateRun(run.id) { current in
            current.pendingApproval = nil
            current.status = approved ? .running : .failed
            current.latestMessage = approved ? "Approval granted" : "Approval denied"
            if !approved {
                current.lastError = approval.command ?? approval.summary
            }
        }
    }

    func submitAnswer(_ answer: String, for run: AgentRun) {
        let trimmed = answer.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let question = run.pendingQuestion else { return }

        writeResponse(
            AgentBridgeResponse(
                runID: run.id,
                responseTo: question.id,
                action: "answer",
                approved: nil,
                answer: trimmed,
                timestamp: .now
            )
        )

        Task {
            if let session = linkedSession(for: run),
               let adapter = AdapterRegistry.shared.adapter(for: session) {
                let caps = AdapterRegistry.shared.capabilities(for: session.terminalType)
                if caps.contains(.sendKeys) {
                    _ = await adapter.execute(
                        QuickCommand(label: "Reply", template: .sendKeys("\(trimmed)\n")),
                        in: session
                    )
                    await refreshSessions()
                }
            }
        }

        updateRun(run.id) { current in
            current.pendingQuestion = nil
            current.status = .running
            current.latestMessage = trimmed
        }
    }

    // MARK: - Session Refresh

    private func startSessionRefreshLoop() {
        refreshTask?.cancel()
        refreshTask = Task { [weak self] in
            guard let self else { return }
            while !Task.isCancelled {
                await refreshSessions()
                try? await Task.sleep(for: .seconds(2))
            }
        }
    }

    private func refreshSessions() async {
        sessions = await AdapterRegistry.shared.discoverAllSessions()
        refreshInferredTerminalLinks()
    }

    // MARK: - Bridge Message Handling

    private func apply(_ message: AgentBridgeMessage) {
        AgentDebugLogger.log("manager.apply type=\(message.type.rawValue) run=\(message.runID) title=\(message.title ?? "-")")
        if message.type == .dismissed {
            runsByID.removeValue(forKey: message.runID)
            publishRuns()
            return
        }

        var run = runsByID[message.runID] ?? AgentRun(
            id: message.runID,
            provider: message.provider ?? .custom,
            title: message.title ?? message.runID,
            detail: message.detail,
            status: message.status ?? defaultStatus(for: message.type),
            projectPath: message.projectPath,
            terminalLink: message.terminal,
            plan: message.plan ?? [],
            latestMessage: message.latestMessage,
            currentAction: nil,
            recentActivities: [],
            pendingApproval: message.approval,
            pendingQuestion: message.question,
            lastError: message.error,
            lastUpdated: message.timestamp ?? .now
        )

        if let provider = message.provider { run.provider = provider }
        if let title = message.title, !title.isEmpty { run.title = title }
        if let detail = message.detail { run.detail = detail }
        if let status = message.status { run.status = status }
        if let projectPath = message.projectPath { run.projectPath = projectPath }
        if let terminal = message.terminal { run.terminalLink = terminal }
        if let plan = message.plan { run.plan = plan }
        if let latestMessage = message.latestMessage { run.latestMessage = latestMessage }
        if let currentAction = message.currentAction { run.currentAction = currentAction }
        if let activity = message.activity {
            run.recentActivities.insert(activity, at: 0)
            if run.recentActivities.count > 5 {
                run.recentActivities.removeLast()
            }
        }
        if let activities = message.activities {
            run.recentActivities = activities.prefix(5).map { $0 }
        }
        if let timestamp = message.timestamp { run.lastUpdated = timestamp } else { run.lastUpdated = .now }

        switch message.type {
        case .approvalRequested:
            run.pendingApproval = message.approval
            run.pendingQuestion = nil
            run.status = .waitingApproval
        case .questionAsked:
            run.pendingQuestion = message.question
            run.pendingApproval = nil
            run.status = .waitingInput
        case .completed:
            run.pendingApproval = nil
            run.pendingQuestion = nil
            run.status = .completed
            run.lastError = nil
        case .failed:
            run.pendingApproval = nil
            run.pendingQuestion = nil
            run.status = .failed
            run.lastError = message.error ?? run.lastError
        case .log, .status, .upsertRun:
            if message.approval == nil, run.status != .waitingApproval {
                run.pendingApproval = nil
            }
            if message.question == nil, run.status != .waitingInput {
                run.pendingQuestion = nil
            }
        case .dismissed:
            break
        }

        if run.terminalLink == nil {
            run.terminalLink = inferredTerminalLink(for: run)
        }

        AgentDebugLogger.log("manager.store run=\(run.id) status=\(run.status.rawValue) link=\(run.terminalLink?.sessionID ?? "-")")
        runsByID[run.id] = run
        publishRuns()
    }

    // MARK: - Internal Helpers

    private func updateRun(_ id: String, mutate: (inout AgentRun) -> Void) {
        guard var run = runsByID[id] else { return }
        mutate(&run)
        run.lastUpdated = .now
        runsByID[id] = run
        publishRuns()
    }

    private func publishRuns() {
        runs = runsByID.values.sorted { lhs, rhs in
            // Priority: waiting > running > failed > completed
            let lhsPriority = runPriority(lhs)
            let rhsPriority = runPriority(rhs)
            if lhsPriority != rhsPriority {
                return lhsPriority < rhsPriority
            }
            return lhs.lastUpdated > rhs.lastUpdated
        }
    }

    private func runPriority(_ run: AgentRun) -> Int {
        if run.hasPendingInteraction { return 0 }  // Waiting for approval/answer
        switch run.status {
        case .running, .starting: return 1
        case .failed: return 2
        case .completed: return 3
        case .idle: return 4
        case .waitingApproval, .waitingInput: return 0
        }
    }

    private func linkedSession(for run: AgentRun) -> Session? {
        if let link = run.terminalLink,
           let explicitMatch = sessions.first(where: {
            $0.terminalType == link.terminalType && $0.id == link.sessionID
           }) {
            return explicitMatch
        }

        guard let inferred = inferredTerminalLink(for: run) else { return nil }
        return sessions.first {
            $0.terminalType == inferred.terminalType && $0.id == inferred.sessionID
        }
    }

    private func writeResponse(_ response: AgentBridgeResponse) {
        responseWriter.write(response)
    }

    private func defaultStatus(for type: AgentBridgeMessageType) -> AgentStatus {
        switch type {
        case .approvalRequested: return .waitingApproval
        case .questionAsked: return .waitingInput
        case .completed: return .completed
        case .failed: return .failed
        case .upsertRun, .status, .log: return .running
        case .dismissed: return .idle
        }
    }

    private func refreshInferredTerminalLinks() {
        for (id, var run) in runsByID {
            if run.terminalLink == nil || linkedSession(for: run) == nil {
                run.terminalLink = inferredTerminalLink(for: run)
                runsByID[id] = run
            }
        }
        publishRuns()
    }

    private func inferredTerminalLink(for run: AgentRun) -> AgentTerminalLink? {
        let projectPath = normalizedPath(run.projectPath)
        let projectName = projectPath.map { URL(fileURLWithPath: $0).lastPathComponent.lowercased() }
        let providerTokens = providerSearchTokens(run.provider)

        let ranked = sessions.compactMap { session -> (Session, Int)? in
            let score = score(session: session, projectPath: projectPath, projectName: projectName, providerTokens: providerTokens)
            return score > 0 ? (session, score) : nil
        }
        .sorted { lhs, rhs in
            if lhs.1 != rhs.1 { return lhs.1 > rhs.1 }
            return lhs.0.lastActivity > rhs.0.lastActivity
        }

        guard let best = ranked.first, best.1 >= 3 else { return nil }
        return AgentTerminalLink(terminalType: best.0.terminalType, sessionID: best.0.id)
    }

    private func score(session: Session, projectPath: String?, projectName: String?, providerTokens: [String]) -> Int {
        let haystack = [
            session.label.lowercased(),
            session.currentProcess?.lowercased() ?? "",
            session.windowTitle?.lowercased() ?? "",
            session.workingDirectory?.lowercased() ?? ""
        ]

        var score = 0

        if let projectPath, let sessionPath = normalizedPath(session.workingDirectory), sessionPath == projectPath {
            score += 7
        } else if let projectName, haystack.contains(where: { $0.contains(projectName) }) {
            score += 4
        }

        if providerTokens.contains(where: { token in
            haystack.contains(where: { $0.contains(token) })
        }) {
            score += 3
        }

        if session.state == .running {
            score += 1
        }

        return score
    }

    private func providerSearchTokens(_ provider: AgentProvider) -> [String] {
        switch provider {
        case .claudeCode: return ["claude", "claude code"]
        case .codex: return ["codex"]
        case .geminiCLI: return ["gemini"]
        case .cursor: return ["cursor"]
        case .openCode: return ["opencode", "open code"]
        case .custom: return []
        }
    }

    private func normalizedPath(_ path: String?) -> String? {
        guard let path, !path.isEmpty else { return nil }
        return URL(fileURLWithPath: path).standardizedFileURL.path.lowercased()
    }

    private func interrupt(_ session: Session, adapter: any TerminalAdapter) async {
        let caps = AdapterRegistry.shared.capabilities(for: session.terminalType)
        guard caps.contains(.sendKeys) else { return }
        _ = await adapter.execute(QuickCommand(label: "Ctrl+C", template: .interrupt), in: session)
        await refreshSessions()
    }

    private func activateTerminalApp(_ type: TerminalType) {
        let appName: String
        switch type {
        case .wezterm: appName = "WezTerm"
        case .tmux: return // tmux has no GUI to activate
        case .iterm2: appName = "iTerm2"
        case .terminal: appName = "Terminal"
        case .ghostty: appName = "Ghostty"
        case .warp: appName = "Warp"
        case .vscode: appName = "Visual Studio Code"
        case .cursor: appName = "Cursor"
        }
        let script = """
            tell application "\(appName)" to activate
        """
        let process = Process()
        process.executableURL = URL(filePath: "/usr/bin/osascript")
        process.arguments = ["-e", script]
        try? process.run()
    }
}
