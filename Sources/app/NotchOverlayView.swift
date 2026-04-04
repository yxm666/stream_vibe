import SwiftUI

struct SimpleNotchPill: View {
    @ObservedObject var agentManager: AgentManager
    let safeAreaTop: CGFloat
    let onToggleExpand: (Bool) -> Void

    @State private var isExpanded = false

    init(agentManager: AgentManager, safeAreaTop: CGFloat = 0, onToggleExpand: @escaping (Bool) -> Void = { _ in }) {
        self.agentManager = agentManager
        self.safeAreaTop = safeAreaTop
        self.onToggleExpand = onToggleExpand
    }

    var body: some View {
        VStack(spacing: Theme.panelGap) {
            CompactPill(
                agentManager: agentManager,
                isExpanded: isExpanded
            )
            .contentShape(Capsule())
            .onTapGesture { toggle() }

            if isExpanded {
                ExpandedPanel(
                    agentManager: agentManager,
                    onCollapse: { withAnimation { isExpanded = false }; onToggleExpand(false) }
                )
                .transition(.opacity)
            }
        }
        .padding(.top, safeAreaTop)
        .animation(.spring(response: 0.34, dampingFraction: 0.82), value: isExpanded)
    }

    private func toggle() {
        withAnimation(.spring(response: 0.34, dampingFraction: 0.82)) {
            isExpanded.toggle()
            onToggleExpand(isExpanded)
        }
    }
}

private struct CompactPill: View {
    @ObservedObject var agentManager: AgentManager
    let isExpanded: Bool

    var body: some View {
        Capsule()
            .fill(Theme.pillBackground.opacity(0.92))
            .overlay { pillContent }
            .frame(width: 160, height: 32)
            .shadow(color: Color.black.opacity(isExpanded ? 0.22 : 0.14), radius: 6, y: 1)
    }

    @ViewBuilder
    private var pillContent: some View {
        if let run = featuredRun {
            HStack(spacing: 8) {
                statusDot
                Text(compactText(for: run))
                    .font(Theme.compactHeadlineFont)
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .truncationMode(.tail)
                Spacer(minLength: 0)
                if activeCount > 0 {
                    Text("\(activeCount)")
                        .font(.system(size: 10, weight: .bold))
                        .monospacedDigit()
                        .foregroundStyle(Theme.statusGreen)
                }
            }
            .padding(.horizontal, 12)
        } else {
            HStack(spacing: 6) {
                AgentGlyph().scaleEffect(0.65)
                Text("Stream Vibe")
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(LinearGradient(colors: [Theme.accentSoft, .white], startPoint: .leading, endPoint: .trailing))
            }
            .padding(.horizontal, 12)
        }
    }

    private var featuredRun: AgentRun? { agentManager.runs.first }
    private var activeCount: Int { agentManager.runs.filter { $0.status == .running || $0.status == .starting }.count }
    private var waitingCount: Int { agentManager.runs.filter { $0.status == .waitingApproval || $0.status == .waitingInput }.count }

    private var statusColor: Color {
        if waitingCount > 0 { return Theme.statusYellow }
        if activeCount > 0 { return Theme.statusGreen }
        if failedCount > 0 { return Theme.statusRed }
        return Theme.statusGray
    }
    private var failedCount: Int { agentManager.runs.filter { $0.status == .failed }.count }

    private func compactText(for run: AgentRun) -> String {
        if let action = run.currentAction, !action.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return action
        }
        return run.title
    }

    private var statusDot: some View {
        Circle()
            .fill(statusColor)
            .frame(width: 6, height: 6)
            .modifier(PulseAnimation(isActive: true))
    }
}

struct PulseAnimation: ViewModifier {
    let isActive: Bool
    @State private var scale: CGFloat = 1.0
    @State private var opacity: Double = 0.6

    func body(content: Content) -> some View {
        content
            .scaleEffect(scale)
            .opacity(opacity)
            .onAppear { if isActive { startPulse() } }
    }

    private func startPulse() {
        withAnimation(.easeInOut(duration: 1.2).repeatForever(autoreverses: true)) {
            scale = 1.4
            opacity = 0.2
        }
    }
}
