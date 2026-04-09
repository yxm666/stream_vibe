import SwiftUI

struct NotchOverlayView: View {
    @ObservedObject var agentManager: AgentManager
    @State private var isExpanded = false
    var onResize: ((CGSize) -> Void)?

    init(agentManager: AgentManager, onResize: ((CGSize) -> Void)? = nil) {
        self.agentManager = agentManager
        self.onResize = onResize
    }

    var body: some View {
        VStack(spacing: 0) {
            topBar
                .contentShape(NotchShape(radius: Theme.notchRadius))
                .onTapGesture {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        isExpanded.toggle()
                        let newSize = CGSize(
                            width: isExpanded ? Theme.expandedWidth : Theme.notchWidth,
                            height: isExpanded ? Theme.notchHeight + Theme.expandedPanelHeight : Theme.notchHeight
                        )
                        onResize?(newSize)
                    }
                }

            if isExpanded {
                ExpandedPanel(
                    agentManager: agentManager,
                    onCollapse: {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            isExpanded = false
                            onResize?(CGSize(width: Theme.notchWidth, height: Theme.notchHeight))
                        }
                    }
                )
                .transition(.opacity)
            }
        }
        .frame(width: isExpanded ? Theme.expandedWidth : Theme.notchWidth, alignment: .top)
    }

    private var topBar: some View {
        NotchShape(radius: Theme.notchRadius)
            .fill(Theme.pillBackground)
            .frame(height: Theme.notchHeight)
            .overlay {
                HStack {
                    Image(systemName: "sparkles")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.85))
                        .padding(.leading, 12)

                    Spacer()

                    if agentManager.runs.count > 0 {
                        Text("\(agentManager.runs.count)")
                            .font(.system(size: 12, weight: .bold))
                            .monospacedDigit()
                            .foregroundStyle(.white.opacity(0.85))
                            .padding(.trailing, 12)
                    }
                }
            }
    }
}
