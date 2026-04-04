import SwiftUI

/// Expanded task panel that unfolds under the notch pill.
struct ExpandedPanel: View {
    @Environment(\.openWindow) private var openWindow
    @ObservedObject var agentManager: AgentManager
    let onCollapse: () -> Void

    var body: some View {
        VStack(spacing: 18) {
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
            .frame(maxHeight: Theme.expandedPanelHeight - 112)
        }
        .padding(.top, 14)
        .frame(width: Theme.expandedWidth, height: Theme.expandedPanelHeight, alignment: .top)
        .background(panelShell)
        .clipShape(RoundedRectangle(cornerRadius: Theme.cornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: Theme.cornerRadius, style: .continuous)
                .stroke(Theme.borderColor, lineWidth: 1)
        )
        .shadow(color: Theme.accentGlow.opacity(0.10), radius: 24, y: 10)
    }

    // MARK: - Jump Hint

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
                            .foregroundStyle(Theme.statusBlue.opacity(0.7))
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

    // MARK: - Header

    private var header: some View {
        HStack(alignment: .center, spacing: 14) {
            Text(summaryLine)
                .font(Theme.subtitleFont)
                .foregroundColor(Theme.textSecondary)

            Spacer()

            HStack(spacing: 8) {
                summaryChip("\(runningCount) Running")
                summaryChip("\(waitingCount) Blocked")
                summaryChip("\(completedCount) Done")
            }

            Spacer()

            HStack(spacing: 10) {
                iconButton("speaker.wave.2.fill") {}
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

    // MARK: - Shell Background

    private var panelShell: some View {
        ZStack {
            RoundedRectangle(cornerRadius: Theme.cornerRadius, style: .continuous)
                .fill(Theme.panelBackground)

            LinearGradient(
                colors: [
                    Theme.accentGlow.opacity(0.14),
                    Color.clear,
                    Color.clear
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .clipShape(RoundedRectangle(cornerRadius: Theme.cornerRadius, style: .continuous))
        }
    }

    // MARK: - Summary

    private var summaryLine: String {
        if let first = agentManager.runs.first {
            return "\(first.provider.displayName) workstream · \(agentManager.runs.count) live items"
        }
        return "Agent workstream · waiting for the next run"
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
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(Theme.chipBackground)
            .clipShape(Capsule())
    }

    private func iconButton(_ systemName: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 14, weight: .semibold))
                .foregroundColor(Theme.textSecondary)
                .frame(width: 28, height: 28)
                .background(Theme.chipBackground)
                .clipShape(Circle())
        }
        .buttonStyle(.plain)
    }

    // MARK: - Empty State

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Nothing queued right now")
                .font(Theme.labelFont)
                .foregroundColor(Theme.textPrimary)

            Text("Launch Claude Code, Codex, or Gemini CLI from this project and the notch will unfold live agent tasks here.")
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
