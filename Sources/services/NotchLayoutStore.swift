import AppKit
import Foundation

struct NotchLayoutMetrics: Equatable {
    let hasNotch: Bool
    let safeAreaInsets: NSEdgeInsets
    let leftAuxiliaryArea: NSRect?
    let rightAuxiliaryArea: NSRect?
    let notchMidX: CGFloat?
    let leftAvailableWidth: CGFloat
    let rightAvailableWidth: CGFloat
    let centerGapWidth: CGFloat
    let horizontalPadding: CGFloat
    let topBarHeight: CGFloat
    let measuredLeftContentWidth: CGFloat
    let measuredRightContentWidth: CGFloat

    var leftContentWidth: CGFloat {
        min(measuredLeftContentWidth, leftAvailableWidth)
    }

    var rightContentWidth: CGFloat {
        min(measuredRightContentWidth, rightAvailableWidth)
    }

    var usesAuxiliaryNotchLayout: Bool {
        leftAuxiliaryArea != nil && rightAuxiliaryArea != nil && centerGapWidth > 0
    }

    var leftWingWidth: CGFloat {
        if usesAuxiliaryNotchLayout {
            return min(leftAvailableWidth, max(32, leftContentWidth + (horizontalPadding * 2)))
        }
        return leftContentWidth + (horizontalPadding * 2)
    }

    var rightWingWidth: CGFloat {
        if usesAuxiliaryNotchLayout {
            return min(rightAvailableWidth, max(40, rightContentWidth + (horizontalPadding * 2)))
        }
        return rightContentWidth + (horizontalPadding * 2)
    }

    var compactWidth: CGFloat {
        if usesAuxiliaryNotchLayout {
            return leftWingWidth + centerGapWidth + rightWingWidth
        }
        let standardGap: CGFloat = rightContentWidth > 0 ? 10 : 0
        return leftContentWidth + rightContentWidth + (horizontalPadding * 2) + standardGap
    }

    static let fallback = NotchLayoutMetrics(
        hasNotch: false,
        safeAreaInsets: NSEdgeInsets(top: 0, left: 0, bottom: 0, right: 0),
        leftAuxiliaryArea: nil,
        rightAuxiliaryArea: nil,
        notchMidX: nil,
        leftAvailableWidth: .greatestFiniteMagnitude,
        rightAvailableWidth: .greatestFiniteMagnitude,
        centerGapWidth: 0,
        horizontalPadding: 12,
        topBarHeight: 32,
        measuredLeftContentWidth: 0,
        measuredRightContentWidth: 0
    )

    static func == (lhs: NotchLayoutMetrics, rhs: NotchLayoutMetrics) -> Bool {
        lhs.hasNotch == rhs.hasNotch &&
        lhs.safeAreaInsets.top == rhs.safeAreaInsets.top &&
        lhs.safeAreaInsets.left == rhs.safeAreaInsets.left &&
        lhs.safeAreaInsets.bottom == rhs.safeAreaInsets.bottom &&
        lhs.safeAreaInsets.right == rhs.safeAreaInsets.right &&
        lhs.leftAuxiliaryArea == rhs.leftAuxiliaryArea &&
        lhs.rightAuxiliaryArea == rhs.rightAuxiliaryArea &&
        lhs.notchMidX == rhs.notchMidX &&
        lhs.leftAvailableWidth == rhs.leftAvailableWidth &&
        lhs.rightAvailableWidth == rhs.rightAvailableWidth &&
        lhs.centerGapWidth == rhs.centerGapWidth &&
        lhs.horizontalPadding == rhs.horizontalPadding &&
        lhs.topBarHeight == rhs.topBarHeight &&
        lhs.measuredLeftContentWidth == rhs.measuredLeftContentWidth &&
        lhs.measuredRightContentWidth == rhs.measuredRightContentWidth
    }
}

final class NotchLayoutStore: ObservableObject {
    @Published private(set) var metrics = NotchLayoutMetrics.fallback
    var onMetricsChange: (() -> Void)?

    private let horizontalPadding: CGFloat = 10
    private let verticalPadding: CGFloat = 6
    private let fallbackHeight: CGFloat = 28

    private var measuredLeftContentWidth: CGFloat = 0
    private var measuredRightContentWidth: CGFloat = 0
    private var currentScreen: NSScreen?

    init() {}

    /// Find the best screen for the notch overlay.
    /// Prefers screens with a notch (auxiliary top areas).
    /// Falls back to the primary/main screen.
    static func bestScreen() -> NSScreen? {
        let screens = NSScreen.screens
        // First, look for a screen with a notch
        for screen in screens {
            if screen.auxiliaryTopLeftArea != nil && screen.auxiliaryTopRightArea != nil {
                return screen
            }
        }
        // Fallback: primary screen or main screen
        return screens.first ?? NSScreen.main
    }

    @discardableResult
    func update(for screen: NSScreen?) -> NotchLayoutMetrics {
        currentScreen = screen
        let next = Self.makeMetrics(
            for: screen,
            horizontalPadding: horizontalPadding,
            verticalPadding: verticalPadding,
            fallbackHeight: fallbackHeight,
            measuredLeftContentWidth: measuredLeftContentWidth,
            measuredRightContentWidth: measuredRightContentWidth
        )
        publish(next)
        return next
    }

    func updateMeasuredContentWidths(left: CGFloat, right: CGFloat) {
        let normalizedLeft = max(0, ceil(left))
        let normalizedRight = max(0, ceil(right))

        guard normalizedLeft != measuredLeftContentWidth || normalizedRight != measuredRightContentWidth else {
            return
        }

        measuredLeftContentWidth = normalizedLeft
        measuredRightContentWidth = normalizedRight

        let screen = currentScreen ?? NSScreen.main
        let next = Self.makeMetrics(
            for: screen,
            horizontalPadding: horizontalPadding,
            verticalPadding: verticalPadding,
            fallbackHeight: fallbackHeight,
            measuredLeftContentWidth: measuredLeftContentWidth,
            measuredRightContentWidth: measuredRightContentWidth
        )
        publish(next)
    }

    private func publish(_ next: NotchLayoutMetrics) {
        guard next != metrics else { return }
        metrics = next
        onMetricsChange?()
    }

    private static func makeMetrics(
        for screen: NSScreen?,
        horizontalPadding: CGFloat,
        verticalPadding: CGFloat,
        fallbackHeight: CGFloat,
        measuredLeftContentWidth: CGFloat,
        measuredRightContentWidth: CGFloat
    ) -> NotchLayoutMetrics {
        guard let screen else {
            return NotchLayoutMetrics(
                hasNotch: false,
                safeAreaInsets: NSEdgeInsets(top: 0, left: 0, bottom: 0, right: 0),
                leftAuxiliaryArea: nil,
                rightAuxiliaryArea: nil,
                notchMidX: nil,
                leftAvailableWidth: .greatestFiniteMagnitude,
                rightAvailableWidth: .greatestFiniteMagnitude,
                centerGapWidth: 0,
                horizontalPadding: horizontalPadding,
                topBarHeight: fallbackHeight,
                measuredLeftContentWidth: measuredLeftContentWidth,
                measuredRightContentWidth: measuredRightContentWidth
            )
        }

        let safeInsets = screen.safeAreaInsets
        let visibleFrame = screen.visibleFrame
        let leftAuxiliaryArea = screen.auxiliaryTopLeftArea
        let rightAuxiliaryArea = screen.auxiliaryTopRightArea

        if let leftAuxiliaryArea,
           let rightAuxiliaryArea,
           rightAuxiliaryArea.minX > leftAuxiliaryArea.maxX {
            let leftContentWidth = max(0, leftAuxiliaryArea.width - horizontalPadding * 2)
            let rightContentWidth = max(0, rightAuxiliaryArea.width - horizontalPadding * 2)
            let centerGapWidth = max(0, rightAuxiliaryArea.minX - leftAuxiliaryArea.maxX)
            let topBarHeight = max(
                fallbackHeight,
                max(leftAuxiliaryArea.height, rightAuxiliaryArea.height) - verticalPadding * 2
            )

            return NotchLayoutMetrics(
                hasNotch: true,
                safeAreaInsets: safeInsets,
                leftAuxiliaryArea: leftAuxiliaryArea,
                rightAuxiliaryArea: rightAuxiliaryArea,
                notchMidX: leftAuxiliaryArea.maxX + (centerGapWidth / 2),
                leftAvailableWidth: leftContentWidth,
                rightAvailableWidth: rightContentWidth,
                centerGapWidth: centerGapWidth,
                horizontalPadding: horizontalPadding,
                topBarHeight: topBarHeight,
                measuredLeftContentWidth: measuredLeftContentWidth,
                measuredRightContentWidth: measuredRightContentWidth
            )
        }

        let standardAvailableWidth = max(0, visibleFrame.width - (horizontalPadding * 2))

        return NotchLayoutMetrics(
            hasNotch: false,
            safeAreaInsets: safeInsets,
            leftAuxiliaryArea: nil,
            rightAuxiliaryArea: nil,
            notchMidX: nil,
            leftAvailableWidth: standardAvailableWidth,
            rightAvailableWidth: standardAvailableWidth,
            centerGapWidth: 0,
            horizontalPadding: horizontalPadding,
            topBarHeight: fallbackHeight,
            measuredLeftContentWidth: measuredLeftContentWidth,
            measuredRightContentWidth: measuredRightContentWidth
        )
    }
}
