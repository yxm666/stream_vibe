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
    @ObservedObject private var agentManager = AgentManager.shared
    @ObservedObject private var notchLayout = NotchLayoutStore.shared
    @State private var isExpanded = false

    var body: some View {
        let metrics = notchLayout.metrics

        VStack(spacing: Theme.panelGap) {
            Button {
                toggleExpanded()
            } label: {
                CompactPill(agentManager: agentManager, isExpanded: isExpanded)
            }
            .buttonStyle(.plain)
            .contentShape(Rectangle())

            if isExpanded {
                ExpandedPanel(
                    agentManager: agentManager,
                    onCollapse: {
                        if isExpanded {
                            toggleExpanded()
                        }
                    }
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
        .onReceive(NotificationCenter.default.publisher(for: .overlayExpansionDidChange)) { notification in
            guard let expanded = notification.userInfo?["expanded"] as? Bool,
                  expanded != isExpanded else { return }
            withAnimation(.spring(response: 0.34, dampingFraction: 0.82)) {
                isExpanded = expanded
            }
        }
    }

    private func toggleExpanded() {
        let next = !isExpanded
        withAnimation(.spring(response: 0.34, dampingFraction: 0.82)) {
            isExpanded = next
        }

        NotificationCenter.default.post(
            name: .overlayExpansionDidChange,
            object: nil,
            userInfo: ["expanded": next]
        )
    }

    // MARK: - Compact Pill (Monitor)

    struct CompactPill: View {
        @ObservedObject var agentManager: AgentManager
        let isExpanded: Bool
        @ObservedObject private var notchLayout = NotchLayoutStore.shared
        @State private var leftMeasuredWidth: CGFloat = 0
        @State private var rightMeasuredWidth: CGFloat = 0

        var body: some View {
            let metrics = notchLayout.metrics

            ZStack(alignment: .top) {
                TopAttachedShellShape(
                    bottomLeftRadius: max(14, metrics.topBarHeight * 0.42),
                    bottomRightRadius: max(14, metrics.topBarHeight * 0.42)
                )
                .fill(Theme.pillBackground)
                .overlay(alignment: .bottom) {
                    Rectangle()
                        .fill(Color.white.opacity(0.05))
                        .frame(height: 1)
                }
                .overlay(
                    TopAttachedShellShape(
                        bottomLeftRadius: max(14, metrics.topBarHeight * 0.42),
                        bottomRightRadius: max(14, metrics.topBarHeight * 0.42)
                    )
                    .stroke(Color.white.opacity(0.05), lineWidth: 0.8)
                )

                HStack(spacing: 0) {
                    leftCluster
                        .fixedSize()
                        .background(widthReader(key: LeftClusterWidthKey.self))
                        .frame(maxWidth: metrics.leftAvailableWidth, alignment: .leading)
                        .clipped()

                    Spacer(minLength: metrics.centerGapWidth)

                    rightCluster
                        .fixedSize()
                        .background(widthReader(key: RightClusterWidthKey.self))
                        .frame(maxWidth: metrics.rightAvailableWidth, alignment: .trailing)
                        .clipped()
                }
                .padding(.horizontal, metrics.horizontalPadding)
            }
            .frame(width: metrics.compactWidth, height: metrics.topBarHeight)
            .shadow(color: Color.black.opacity(isExpanded ? 0.20 : 0.12), radius: 6, y: 1)
            .onPreferenceChange(LeftClusterWidthKey.self) { width in
                leftMeasuredWidth = width
                notchLayout.updateMeasuredContentWidths(left: width, right: rightMeasuredWidth)
            }
            .onPreferenceChange(RightClusterWidthKey.self) { width in
                rightMeasuredWidth = width
                notchLayout.updateMeasuredContentWidths(left: leftMeasuredWidth, right: width)
            }
        }

        private var leftCluster: some View {
            HStack(spacing: 8) {
                AgentGlyph()
                    .scaleEffect(0.48, anchor: .leading)
                    .frame(width: 20, height: 16, alignment: .leading)

                Text("\(agentManager.runs.count)")
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.white)
            }
            .lineLimit(1)
        }

        private var rightCluster: some View {
            Text("👨‍🚀")
                .font(.system(size: 14))
                .frame(minWidth: 18, alignment: .trailing)
                .accessibilityLabel("Agent status")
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
