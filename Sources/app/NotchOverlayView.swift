import SwiftUI

private struct LeftClusterWidthKey: PreferenceKey {
    static var defaultValue: CGFloat = 0

    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = nextValue()
    }
}

private struct RightClusterWidthKey: PreferenceKey {
    static var defaultValue: CGFloat = 0

    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = nextValue()
    }
}

/// The root overlay view that stays attached to the notch area and expands downward.
struct NotchOverlayView: View {
    @ObservedObject private var agentManager: AgentManager
    @ObservedObject private var notchLayout: NotchLayoutStore
    @State private var isExpanded = false
    private let onExpansionChange: (Bool) -> Void

    init(
        agentManager: AgentManager,
        notchLayout: NotchLayoutStore,
        onExpansionChange: @escaping (Bool) -> Void = { _ in }
    ) {
        _agentManager = ObservedObject(wrappedValue: agentManager)
        _notchLayout = ObservedObject(wrappedValue: notchLayout)
        self.onExpansionChange = onExpansionChange
    }

    var body: some View {
        let metrics = notchLayout.metrics

        VStack(spacing: Theme.panelGap) {
            CompactPill(agentManager: agentManager, notchLayout: notchLayout, isExpanded: isExpanded)
                .contentShape(Capsule())
                .onTapGesture {
                    toggleExpanded()
                }

            if isExpanded {
                ExpandedPanel(
                    agentManager: agentManager,
                    onCollapse: toggleExpanded
                )
                .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .frame(
            width: isExpanded ? Theme.expandedWidth : metrics.compactWidth,
            height: isExpanded ? Theme.expandedHeight(topBarHeight: metrics.topBarHeight) : metrics.topBarHeight,
            alignment: .top
        )
        .animation(.spring(response: 0.34, dampingFraction: 0.82), value: isExpanded)
    }

    private func toggleExpanded() {
        withAnimation(.spring(response: 0.34, dampingFraction: 0.82)) {
            isExpanded.toggle()
        }
        onExpansionChange(isExpanded)
    }

    // MARK: - Compact Pill (Monitor)

    struct CompactPill: View {
        @ObservedObject var agentManager: AgentManager
        @ObservedObject var notchLayout: NotchLayoutStore
        let isExpanded: Bool
        @State private var leftMeasuredWidth: CGFloat = 0
        @State private var rightMeasuredWidth: CGFloat = 0

        var body: some View {
            let metrics = notchLayout.metrics

            Group {
                if metrics.usesAuxiliaryNotchLayout {
                    notchAttachedSegment(metrics: metrics)
                } else {
                    standardCompactSegment(metrics: metrics)
                }
            }
            .frame(width: metrics.compactWidth, height: metrics.topBarHeight, alignment: .top)
            .shadow(color: Color.black.opacity(isExpanded ? 0.22 : 0.14), radius: 6, y: 1)
            .onPreferenceChange(LeftClusterWidthKey.self) { width in
                leftMeasuredWidth = width
                notchLayout.updateMeasuredContentWidths(left: width, right: rightMeasuredWidth)
            }
            .onPreferenceChange(RightClusterWidthKey.self) { width in
                rightMeasuredWidth = width
                notchLayout.updateMeasuredContentWidths(left: leftMeasuredWidth, right: width)
            }
        }

        private func notchAttachedSegment(metrics: NotchLayoutMetrics) -> some View {
            ZStack(alignment: .top) {
                TopAttachedShellShape(
                    bottomLeftRadius: max(16, metrics.topBarHeight * 0.54),
                    bottomRightRadius: max(16, metrics.topBarHeight * 0.54)
                )
                .fill(Theme.pillBackground.opacity(0.92))
                .overlay(alignment: .bottom) {
                    Rectangle()
                        .fill(Color.white.opacity(0.05))
                        .frame(height: 1)
                }
                .overlay(
                    TopAttachedShellShape(
                        bottomLeftRadius: max(16, metrics.topBarHeight * 0.54),
                        bottomRightRadius: max(16, metrics.topBarHeight * 0.54)
                    )
                    .stroke(Color.white.opacity(0.05), lineWidth: 0.8)
                )

                HStack(spacing: 0) {
                    notchLeftWing(metrics: metrics)
                        .frame(width: metrics.leftWingWidth, height: metrics.topBarHeight, alignment: .trailing)

                    Spacer(minLength: metrics.centerGapWidth)
                        .frame(width: metrics.centerGapWidth)

                    notchRightWing(metrics: metrics)
                        .frame(width: metrics.rightWingWidth, height: metrics.topBarHeight, alignment: .leading)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)

                notchCore(metrics: metrics)
                    .frame(width: metrics.centerGapWidth, height: metrics.topBarHeight, alignment: .top)
            }
        }

        private func standardCompactSegment(metrics: NotchLayoutMetrics) -> some View {
            ZStack(alignment: .top) {
                TopAttachedShellShape(
                    bottomLeftRadius: max(14, metrics.topBarHeight * 0.44),
                    bottomRightRadius: max(14, metrics.topBarHeight * 0.44)
                )
                .fill(Theme.pillBackground)
                .overlay(alignment: .bottom) {
                    Rectangle()
                        .fill(Color.white.opacity(0.06))
                        .frame(height: 1)
                }
                .overlay(
                    TopAttachedShellShape(
                        bottomLeftRadius: max(14, metrics.topBarHeight * 0.44),
                        bottomRightRadius: max(14, metrics.topBarHeight * 0.44)
                    )
                        .stroke(Color.white.opacity(0.05), lineWidth: 0.8)
                )

                HStack(spacing: 0) {
                    leftCluster
                        .fixedSize()
                        .background(widthReader(key: LeftClusterWidthKey.self))
                        .frame(maxWidth: metrics.leftAvailableWidth, alignment: .leading)
                        .clipped()

                    Spacer(minLength: metrics.rightContentWidth > 0 ? 10 : 0)

                    rightCluster
                        .fixedSize()
                        .background(widthReader(key: RightClusterWidthKey.self))
                        .frame(maxWidth: metrics.rightAvailableWidth, alignment: .trailing)
                        .clipped()
                }
                .padding(.horizontal, metrics.horizontalPadding)
                .padding(.top, 1)
            }
        }

        private func notchLeftWing(metrics: NotchLayoutMetrics) -> some View {
            HStack(spacing: 6) {
                Spacer(minLength: 0)
                Color.clear
                    .frame(width: 1, height: 1)
                    .background(widthReader(key: LeftClusterWidthKey.self))
            }
            .padding(.horizontal, metrics.horizontalPadding)
            .padding(.top, 1)
        }

        private func notchCore(metrics: NotchLayoutMetrics) -> some View {
            ZStack(alignment: .top) {
                EmbeddedNotchCoreShape(
                    topLeftRadius: 0,
                    topRightRadius: 0,
                    bottomLeftRadius: max(14, metrics.topBarHeight * 0.5),
                    bottomRightRadius: max(14, metrics.topBarHeight * 0.5)
                )
                .fill(Color.black.opacity(0.96))
                .overlay(alignment: .bottom) {
                    Rectangle()
                        .fill(Color.white.opacity(0.05))
                        .frame(height: 1)
                }

                notchCoreCluster
                    .padding(.top, 1)
            }
        }

        private func notchRightWing(metrics: NotchLayoutMetrics) -> some View {
            HStack(spacing: 6) {
                rightCluster
                    .fixedSize()
                    .background(widthReader(key: RightClusterWidthKey.self))

                Spacer(minLength: 0)
            }
            .padding(.horizontal, metrics.horizontalPadding)
            .padding(.top, 1)
        }

        private var leftCluster: some View {
            Group {
                if featuredRun == nil {
                    idleBrandCluster
                } else {
                    HStack(spacing: 8) {
                        statusDot

                        Text(compactPrimaryText)
                            .font(Theme.compactHeadlineFont)
                            .foregroundStyle(.white)
                            .lineLimit(1)
                            .truncationMode(.tail)
                    }
                }
            }
            .lineLimit(1)
        }

        private var notchCoreCluster: some View {
            Group {
                if featuredRun == nil {
                    idleBrandCluster
                } else {
                    HStack(spacing: 6) {
                        Text("\(activeCount)")
                            .font(.system(size: 12, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(.white)

                        statusDot
                    }
                }
            }
            .lineLimit(1)
        }

        private var idleBrandCluster: some View {
            HStack(spacing: 8) {
                AgentGlyph()
                    .scaleEffect(0.68)

                Text("Stream Vibe")
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(
                        LinearGradient(
                            colors: [Theme.accentSoft, .white],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .lineLimit(1)
            }
        }

        private var rightCluster: some View {
            Group {
                if waitingCount > 0 {
                    HStack(spacing: 5) {
                        Text("\(waitingCount)")
                            .font(.system(size: 11, weight: .bold, design: .rounded))
                            .monospacedDigit()
                        Image(systemName: "exclamationmark.circle.fill")
                            .font(.system(size: 10, weight: .semibold))
                    }
                    .foregroundStyle(Theme.statusYellow)
                } else {
                    Color.clear
                }
            }
        }

        private var statusDot: some View {
            Circle()
                .fill(statusColor)
                .frame(width: 6, height: 6)
                .modifier(PulseAnimation(isActive: true))
        }

        private var featuredRun: AgentRun? {
            agentManager.runs.first
        }

        private var activeCount: Int {
            agentManager.runs.filter { $0.status == .running || $0.status == .starting }.count
        }

        private var waitingCount: Int {
            agentManager.runs.filter { $0.status == .waitingApproval || $0.status == .waitingInput }.count
        }

        private var failedCount: Int {
            agentManager.runs.filter { $0.status == .failed }.count
        }

        private var statusColor: Color {
            if waitingCount > 0 { return Theme.statusYellow }
            if activeCount > 0 { return Theme.statusGreen }
            if failedCount > 0 { return Theme.statusRed }
            return Theme.statusGray
        }

        private var compactPrimaryText: String {
            guard let run = featuredRun else {
                return "Stream Vibe"
            }

            if let action = run.currentAction,
               !action.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                return action
            }

            return run.title
        }

        private func widthReader<K: PreferenceKey>(key: K.Type) -> some View where K.Value == CGFloat {
            GeometryReader { proxy in
                Color.clear.preference(key: key, value: proxy.size.width)
            }
        }
    }
}

// MARK: - Pulse Animation Modifier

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
