import SwiftUI

/// Expanded panel shown when user clicks the pill. Lists all sessions
/// with quick-action buttons.
struct ExpandedPanel: View {
    @ObservedObject var sessionManager: SessionManager

    var body: some View {
        VStack(spacing: Theme.cardSpacing) {
            // Header
            HStack {
                Text("Sessions")
                    .font(Theme.capsuleFont)
                    .foregroundColor(Theme.textSecondary)
                Spacer()
                Text("\(sessionManager.sessions.count)")
                    .font(Theme.capsuleFont)
                    .foregroundColor(Theme.textSecondary)
            }
            .padding(.horizontal, Theme.padding)
            .padding(.top, Theme.padding)

            // Session list
            ScrollView {
                VStack(spacing: Theme.cardSpacing) {
                    ForEach(Array(sessionManager.sessions.enumerated()), id: \.element.id) { _, session in
                        SessionCard(
                            session: session,
                            onTap: { Task { await sessionManager.focus(session) } },
                            onInterrupt: {
                                Task {
                                    await sessionManager.execute(
                                        QuickCommand(label: "⌘C", template: .interrupt),
                                        in: session
                                    )
                                }
                            }
                        )
                    }
                }
                .padding(.horizontal, Theme.padding)
            }
            .frame(maxHeight: 400)
        }
        .frame(width: Theme.expandedWidth)
        .background(Theme.background)
        .cornerRadius(Theme.cornerRadius)
        .overlay(
            RoundedRectangle(cornerRadius: Theme.cornerRadius)
                .stroke(Theme.borderColor, lineWidth: 1)
        )
    }
}
