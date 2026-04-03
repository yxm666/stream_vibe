import SwiftUI

/// Compact row representing a single session in the expanded panel.
struct SessionCard: View {
    let session: Session
    let onTap: () -> Void
    let onInterrupt: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            // Status indicator
            Circle()
                .fill(statusColor)
                .frame(width: 8, height: 8)

            // Label
            VStack(alignment: .leading, spacing: 0) {
                Text(session.label)
                    .font(Theme.labelFont)
                    .foregroundColor(Theme.textPrimary)

                if let proc = session.currentProcess {
                    Text(proc)
                        .font(Theme.subtitleFont)
                        .foregroundColor(Theme.textSecondary)
                }
            }

            Spacer()

            // Quick action buttons
            if session.state == .running {
                Button(action: onInterrupt) {
                    Text("⌘C")
                        .font(Theme.buttonFont)
                        .foregroundColor(Theme.textPrimary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.red.opacity(0.3))
                        .cornerRadius(4)
                }
                .buttonStyle(.plain)
            }

            // Arrow indicator
            Image(systemName: "chevron.right")
                .font(.system(size: 10))
                .foregroundColor(Theme.textSecondary)
        }
        .padding(Theme.padding)
        .background(Theme.cardBackground)
        .cornerRadius(Theme.cornerRadius)
        .onTapGesture(perform: onTap)
    }

    private var statusColor: Color {
        switch session.state.displayColor {
        case .green: return Theme.statusGreen
        case .yellow: return Theme.statusYellow
        case .red: return Theme.statusRed
        case .gray: return Theme.statusGray
        }
    }
}
