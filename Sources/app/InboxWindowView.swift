import SwiftUI

struct InboxWindowView: View {
    @ObservedObject private var agentManager = AgentManager.shared

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()

            ExpandedPanel(
                agentManager: agentManager,
                onCollapse: {
                    NSApp.keyWindow?.close()
                }
            )
        }
        .frame(minWidth: Theme.expandedWidth, minHeight: Theme.expandedPanelHeight + 20)
    }
}
