import SwiftUI

/// The root overlay view. Renders either a compact pill or an expanded panel.
struct NotchOverlayView: View {
    @StateObject private var sessionManager: SessionManager
    @State private var isExpanded = false

    init() {
        let composite = CompositeAdapter.autoDetect()
        let manager = SessionManager(composite: composite)
        _sessionManager = StateObject(wrappedValue: manager)
    }

    var body: some View {
        Group {
            if isExpanded {
                ExpandedPanel(sessionManager: sessionManager)
                    .transition(.move(edge: .top).combined(with: .opacity))
            } else {
                CompactPill(sessionCount: sessionManager.sessions.count)
            }
        }
        .onTapGesture {
            withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                isExpanded.toggle()
            }
        }
        .onAppear {
            sessionManager.startMonitoring()
        }
        .animation(.spring(response: 0.3, dampingFraction: 0.8), value: isExpanded)
    }

    /// Compact pill shown by default — a rounded rectangle with session count dots.
    struct CompactPill: View {
        let sessionCount: Int

        var body: some View {
            HStack(spacing: 6) {
                // Logo dot
                Circle()
                    .fill(Color.blue)
                    .frame(width: 8, height: 8)

                // Session count indicators
                ForEach(0..<min(sessionCount, 5), id: \.self) { _ in
                    Circle()
                        .fill(Theme.statusGreen)
                        .frame(width: 6, height: 6)
                }

                // Plus indicator if more
                if sessionCount > 5 {
                    Text("+\(sessionCount - 5)")
                        .font(Theme.capsuleFont)
                        .foregroundColor(Theme.textSecondary)
                }
            }
            .padding(.horizontal, Theme.padding)
            .padding(.vertical, 6)
            .background(Theme.background)
            .cornerRadius(Theme.collapsedHeight / 2)
            .overlay(
                RoundedRectangle(cornerRadius: Theme.collapsedHeight / 2)
                    .stroke(Theme.borderColor, lineWidth: 1)
            )
        }
    }
}
