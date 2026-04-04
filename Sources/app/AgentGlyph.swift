import SwiftUI

/// Glowing pixel-style glyph inspired by Vibe Island's compact agent indicator.
struct AgentGlyph: View {
    var body: some View {
        HStack(spacing: 8) {
            barCluster
            plusCluster
        }
    }

    private var barCluster: some View {
        HStack(alignment: .bottom, spacing: 3) {
            pixelBar(height: 10)
            pixelBar(height: 16)
            pixelBar(height: 13)
            pixelBar(height: 19)
        }
    }

    private var plusCluster: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                .fill(Theme.statusBlue.opacity(0.92))
                .frame(width: 12, height: 4)

            RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                .fill(Theme.statusBlue.opacity(0.92))
                .frame(width: 4, height: 12)
        }
        .shadow(color: Theme.accentGlow.opacity(0.9), radius: 8)
    }

    private func pixelBar(height: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: 1.5, style: .continuous)
            .fill(
                LinearGradient(
                    colors: [Theme.statusBlue.opacity(0.55), Theme.statusBlue],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
            .frame(width: 5, height: height)
            .shadow(color: Theme.accentGlow.opacity(0.85), radius: 8)
    }
}
