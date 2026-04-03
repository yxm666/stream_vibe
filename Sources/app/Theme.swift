import SwiftUI

enum Theme {
    // Colors
    static let background = Color.black.opacity(0.85)
    static let cardBackground = Color.white.opacity(0.1)
    static let borderColor = Color.white.opacity(0.15)
    static let textPrimary = Color.white
    static let textSecondary = Color.gray

    // Status colors
    static let statusGreen = Color.green
    static let statusYellow = Color.yellow
    static let statusRed = Color.red
    static let statusGray = Color.gray

    // Typography
    static let capsuleFont = Font.system(size: 11, weight: .medium, design: .rounded)
    static let labelFont = Font.system(size: 13, weight: .semibold)
    static let subtitleFont = Font.system(size: 11, weight: .regular)
    static let buttonFont = Font.system(size: 10, weight: .bold, design: .monospaced)

    // Dimensions
    static let cornerRadius: CGFloat = 14
    static let cardSpacing: CGFloat = 6
    static let padding: CGFloat = 8
    static let collapsedWidth: CGFloat = 200
    static let collapsedHeight: CGFloat = 36
    static let expandedWidth: CGFloat = 320
    static let cardHeight: CGFloat = 32
}
