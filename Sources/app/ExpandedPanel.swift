import SwiftUI

/// Expanded task panel that unfolds under the notch dock.
struct ExpandedPanel: View {
    @Environment(\.openWindow) private var openWindow
    @ObservedObject var agentManager: AgentManager
    let onCollapse: () -> Void

    var body: some View {
        VStack(spacing: 14) {
            header

            ScrollView(showsIndicators: false) {
                VStack(spacing: Theme.cardSpacing) {
                    if agentManager.runs.isEmpty {
                        emptyState
                    }

                    ForEach(agentManager.runs) { run in
                        let canFocus = run.terminalLink != nil
                        let caps = jumpCapabilities(for: run)
                        let canInterrupt = caps.contains(.sendKeys)

                        AgentCard(
                            run: run,
                            canFocus: canFocus,
                            canInterrupt: canInterrupt,
                            onFocus: { Task { await agentManager.focus(run) } },
                            onInterrupt: { Task { await agentManager.interrupt(run) } },
                            onApprove: { approved in agentManager.approve(run, approved: approved) },
                            onAnswer: { answer in agentManager.submitAnswer(answer, for: run) }
                        )
                        .overlay(jumpHintOverlay(for: run, canFocus: canFocus, caps: caps), alignment: .topTrailing)
                    }
                }
                .padding(.horizontal, Theme.padding)
                .padding(.bottom, Theme.padding)
            }
            .frame(maxHeight: Theme.expandedPanelHeight - 88)
        }
        .padding(.top, 16)
        .frame(width: Theme.expandedWidth, height: Theme.expandedPanelHeight, alignment: .top)
        .background(panelShell)
        .clipShape(TopAttachedShellShape(bottomLeftRadius: Theme.cornerRadius, bottomRightRadius: Theme.cornerRadius))
        .overlay(
            TopAttachedShellShape(bottomLeftRadius: Theme.cornerRadius, bottomRightRadius: Theme.cornerRadius)
                .stroke(Theme.borderColor, lineWidth: 1)
        )
        .shadow(color: Color.black.opacity(0.24), radius: 28, y: 12)
    }

    private func jumpCapabilities(for run: AgentRun) -> TerminalCapability {
        guard let link = run.terminalLink else { return [] }
        return AdapterRegistry.shared.capabilities(for: link.terminalType)
    }

    private func jumpHintOverlay(for run: AgentRun, canFocus: Bool, caps: TerminalCapability) -> some View {
        Group {
            if canFocus {
                VStack(spacing: 2) {
                    if caps.contains(.focusToPane) {
                        Image(systemName: "arrow.up.right.square.fill")
                            .font(.system(size: 10))
                            .foregroundStyle(Theme.statusBlue.opacity(0.65))
                    } else if caps.contains(.focusToWindow) {
                        Image(systemName: "arrow.up.right")
                            .font(.system(size: 10))
                            .foregroundStyle(Theme.textMuted)
                    }
                }
                .padding(8)
                .transition(.opacity)
            }
        }
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(summaryLine)
                    .font(Theme.subtitleFont)
                    .foregroundColor(Theme.textPrimary)

                Text(statusLine)
                    .font(.system(size: 11, weight: .medium, design: .rounded))
                    .foregroundColor(Theme.textMuted)
            }

            Spacer()

            HStack(spacing: 6) {
                summaryChip("\(runningCount) running")
                summaryChip("\(waitingCount) blocked")
                summaryChip("\(completedCount) done")
            }

            HStack(spacing: 8) {
                iconButton("gearshape.fill") {
                    NSApp.activate(ignoringOtherApps: true)
                    openWindow(id: "settings")
                }

                iconButton("xmark") {
                    onCollapse()
                }
            }
        }
        .padding(.horizontal, Theme.padding)
    }

    private var panelShell: some View {
        ZStack {
            TopAttachedShellShape(bottomLeftRadius: Theme.cornerRadius, bottomRightRadius: Theme.cornerRadius)
                .fill(Theme.panelBackground)

            LinearGradient(
                colors: [
                    Color.white.opacity(0.05),
                    Color.clear
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .clipShape(TopAttachedShellShape(bottomLeftRadius: Theme.cornerRadius, bottomRightRadius: Theme.cornerRadius))
        }
    }

    private var summaryLine: String {
        if let first = agentManager.runs.first {
            return "\(first.provider.displayName) workstream"
        }
        return "Agent workstream"
    }

    private var statusLine: String {
        if agentManager.runs.isEmpty {
            return "Waiting for the next run to arrive from the bridge"
        }

        return "\(agentManager.runs.count) live items across the island"
    }

    private var runningCount: Int {
        agentManager.runs.filter { $0.status == .running || $0.status == .starting }.count
    }

    private var waitingCount: Int {
        agentManager.runs.filter { $0.status == .waitingApproval || $0.status == .waitingInput }.count
    }

    private var completedCount: Int {
        agentManager.runs.filter { $0.status == .completed }.count
    }

    private func summaryChip(_ label: String) -> some View {
        Text(label)
            .font(Theme.capsuleFont)
            .foregroundColor(Theme.textSecondary)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(Theme.chipBackground)
            .clipShape(Capsule())
    }

    private func iconButton(_ systemName: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 14, weight: .semibold))
                .foregroundColor(Theme.textSecondary)
                .frame(width: 28, height: 28)
                .background(Theme.inlinePanel)
                .clipShape(Circle())
        }
        .buttonStyle(.plain)
    }

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Nothing queued right now")
                .font(Theme.labelFont)
                .foregroundColor(Theme.textPrimary)

            Text("Launch Claude Code, Codex, or Gemini CLI from this project and the island will open live tasks here.")
                .font(Theme.bodyFont)
                .foregroundColor(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(Theme.cardBackground)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}
