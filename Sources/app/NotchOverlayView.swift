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
    @StateObject private var agentManager: AgentManager
    @StateObject private var notchLayout: NotchLayoutStore
    @State private var isExpanded = false

    init() {
        let composite = CompositeAdapter.autoDetect()
        let manager = AgentManager(composite: composite)
        _agentManager = StateObject(wrappedValue: manager)
        _notchLayout = StateObject(wrappedValue: NotchLayoutStore.shared)
    }

    var body: some View {
        let metrics = notchLayout.metrics

        VStack(spacing: Theme.panelGap) {
            CompactPill(runs: agentManager.runs, isExpanded: isExpanded)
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
        .onAppear {
            agentManager.start()
        }
        .onDisappear {
            agentManager.stop()
        }
        .animation(.spring(response: 0.34, dampingFraction: 0.82), value: isExpanded)
    }

    private func toggleExpanded() {
        withAnimation(.spring(response: 0.34, dampingFraction: 0.82)) {
            isExpanded.toggle()
        }

        NotificationCenter.default.post(
            name: .overlayExpansionDidChange,
            object: nil,
            userInfo: ["expanded": isExpanded]
        )
    }

    struct CompactPill: View {
        let runs: [AgentRun]
        let isExpanded: Bool
        @ObservedObject private var notchLayout = NotchLayoutStore.shared
        @State private var leftMeasuredWidth: CGFloat = 0
        @State private var rightMeasuredWidth: CGFloat = 0

        var body: some View {
            let metrics = notchLayout.metrics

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

                    Spacer(minLength: metrics.centerGapWidth)

                    rightCluster
                        .fixedSize()
                        .background(widthReader(key: RightClusterWidthKey.self))
                        .frame(maxWidth: metrics.rightAvailableWidth, alignment: .trailing)
                        .clipped()
                }
                .padding(.horizontal, metrics.horizontalPadding)
                .padding(.top, 1)
            }
            .frame(width: metrics.compactWidth, height: metrics.topBarHeight)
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

        private var leftCluster: some View {
            HStack(spacing: 5) {
                Image(systemName: "sparkles")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(Theme.accentSoft)

                Text("\(runs.count)")
                    .font(.system(size: 12, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.white)
            }
            .lineLimit(1)
        }

        private var rightCluster: some View {
            Text("👨‍🚀")
                .font(.system(size: 15))
        }

        private func widthReader<K: PreferenceKey>(key: K.Type) -> some View where K.Value == CGFloat {
            GeometryReader { proxy in
                Color.clear.preference(key: key, value: proxy.size.width)
            }
        }

    }
}
