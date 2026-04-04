import SwiftUI

enum Theme {
    // Colors — near-black, minimal accents
    static let pillBackground = LinearGradient(
        colors: [
            Color.black.opacity(0.98),
            Color(red: 0.06, green: 0.06, blue: 0.07).opacity(0.96)
        ],
        startPoint: .top,
        endPoint: .bottom
    )
    static let panelBackground = Color(red: 0.04, green: 0.04, blue: 0.05).opacity(0.98)
    static let cardBackground = Color.white.opacity(0.05)
    static let inlinePanel = Color.white.opacity(0.06)
    static let borderColor = Color.white.opacity(0.08)
    static let compactBorder = Color.white.opacity(0.07)
    static let textPrimary = Color.white
    static let textSecondary = Color.white.opacity(0.74)
    static let textMuted = Color.white.opacity(0.50)
    static let accentGlow = Color(red: 0.33, green: 0.76, blue: 1.0)
    static let accentSoft = Color(red: 0.59, green: 0.87, blue: 1.0)
    static let chipBackground = Color.white.opacity(0.07)

    // Status colors
    static let statusGreen = Color(red: 0.24, green: 0.91, blue: 0.45)
    static let statusYellow = Color(red: 0.95, green: 0.81, blue: 0.34)
    static let statusRed = Color(red: 1.0, green: 0.42, blue: 0.42)
    static let statusBlue = Color(red: 0.35, green: 0.72, blue: 1.0)
    static let statusOrange = Color(red: 1.0, green: 0.63, blue: 0.30)
    static let statusPurple = Color(red: 0.70, green: 0.50, blue: 1.0)
    static let statusGray = Color.gray

    // Typography
    static let capsuleFont = Font.system(size: 11, weight: .medium, design: .rounded)
    static let compactHeadlineFont = Font.system(size: 13, weight: .semibold, design: .rounded)
    static let labelFont = Font.system(size: 17, weight: .bold, design: .rounded)
    static let subtitleFont = Font.system(size: 13, weight: .medium, design: .rounded)
    static let bodyFont = Font.system(size: 14, weight: .regular, design: .rounded)
    static let buttonFont = Font.system(size: 10, weight: .bold, design: .monospaced)
    static let codeFont = Font.system(size: 11, weight: .regular, design: .monospaced)

    // Dimensions
    static let notchWidth: CGFloat = 280
    static let notchHeight: CGFloat = 32
    static let notchRadius: CGFloat = 16
    static let cornerRadius: CGFloat = 22
    static let dockRadius: CGFloat = 13
    static let cardSpacing: CGFloat = 10
    static let padding: CGFloat = 14
    static let panelGap: CGFloat = 0
    static let expandedWidth: CGFloat = 560
    static let expandedPanelHeight: CGFloat = 340
    static func expandedHeight(topBarHeight: CGFloat) -> CGFloat { topBarHeight + expandedPanelHeight }
    static let cardHeight: CGFloat = 32
}
