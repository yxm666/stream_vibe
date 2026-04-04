import SwiftUI

struct NotchOverlayView: View {
    @ObservedObject var agentManager: AgentManager
    let onToggleExpand: (Bool) -> Void

    @State private var isExpanded = false
    @State private var hoverTimer: Timer?

    init(agentManager: AgentManager, onToggleExpand: @escaping (Bool) -> Void = { _ in }) {
        self.agentManager = agentManager
        self.onToggleExpand = onToggleExpand
    }

    var body: some View {
        VStack(spacing: 0) {
            topBar
                .contentShape(NotchShape(radius: Theme.notchRadius))
                .onHover { hovering in
                    handleHover(hovering)
                }

            if isExpanded {
                ExpandedPanel(
                    agentManager: agentManager,
                    onCollapse: { collapse() }
                )
                .transition(.opacity)
            }
        }
        .frame(width: isExpanded ? Theme.expandedWidth : Theme.notchWidth, alignment: .top)
        .animation(.spring(response: 0.35, dampingFraction: 0.85), value: isExpanded)
        .onDisappear {
            hoverTimer?.invalidate()
        }
    }

    private var topBar: some View {
        NotchShape(radius: Theme.notchRadius)
            .fill(Theme.pillBackground)
            .frame(height: Theme.notchHeight)
            .overlay {
                HStack(spacing: 10) {
                    statusDot
                    Text(compactLabel)
                        .font(Theme.compactHeadlineFont)
                        .foregroundStyle(.white.opacity(0.9))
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
                .padding(.horizontal, 14)
            }
    }

    private var compactLabel: String {
        if let run = agentManager.runs.first {
            if let action = run.currentAction?.trimmingCharacters(in: .whitespacesAndNewlines), !action.isEmpty {
                return action
            }
            return run.title
        }
        return "Stream Vibe"
    }

    private var activeCount: Int {
        agentManager.runs.filter { $0.status == .running || $0.status == .starting }.count
    }

    private var statusColor: Color {
        let waitingCount = agentManager.runs.filter { $0.status == .waitingApproval || $0.status == .waitingInput }.count
        let failedCount = agentManager.runs.filter { $0.status == .failed }.count
        if waitingCount > 0 { return Theme.statusYellow }
        if activeCount > 0 { return Theme.statusGreen }
        if failedCount > 0 { return Theme.statusRed }
        return Theme.statusGray
    }

    private var statusDot: some View {
        Circle()
            .fill(statusColor)
            .frame(width: 6, height: 6)
            .modifier(PulseAnimation(isActive: activeCount > 0 || {
                agentManager.runs.filter { $0.status == .waitingApproval || $0.status == .waitingInput }.count > 0
            }()))
    }

    private func handleHover(_ hovering: Bool) {
        hoverTimer?.invalidate()
        if hovering {
            expand()
        } else {
            // Delay collapse to prevent flicker
            hoverTimer = Timer.scheduledTimer(withTimeInterval: 0.3, repeats: false) { _ in
                collapse()
            }
        }
    }

    private func expand() {
        guard !isExpanded else { return }
        withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
            isExpanded = true
            onToggleExpand(true)
        }
    }

    private func collapse() {
        guard isExpanded else { return }
        withAnimation(.spring(response: 0.30, dampingFraction: 0.88)) {
            isExpanded = false
            onToggleExpand(false)
        }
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
