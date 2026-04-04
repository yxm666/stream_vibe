import AppKit
import SwiftUI

extension Notification.Name {
    static let overlayExpansionDidChange = Notification.Name("ClaudeIsland.overlayExpansionDidChange")
}

/// Application delegate that manages the overlay window lifecycle.
class AppDelegate: NSObject, NSApplicationDelegate {
    var window: NSWindow!
    private var isExpanded = false
    private let notchLayout = NotchLayoutStore.shared

    func applicationDidFinishLaunching(_ notification: Notification) {
        createOverlayWindow()
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleOverlayExpansion(_:)),
            name: .overlayExpansionDidChange,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleOverlayLayoutMetricsChange),
            name: .overlayLayoutMetricsDidChange,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleScreenParametersChange),
            name: NSApplication.didChangeScreenParametersNotification,
            object: nil
        )
        showOverlay()
    }

    private func createOverlayWindow() {
        window = NSWindow(
            contentRect: calculateRect(expanded: false),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        window.level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 1)
        window.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
        window.hasShadow = false
        window.backgroundColor = .clear
        window.isOpaque = false
        window.contentView = NSHostingView(rootView: NotchOverlayView())
    }

    @objc
    private func handleOverlayExpansion(_ notification: Notification) {
        isExpanded = (notification.userInfo?["expanded"] as? Bool) ?? false
        let targetFrame = calculateRect(expanded: isExpanded)
        window.setFrame(targetFrame, display: true, animate: true)
    }

    @objc
    private func handleOverlayLayoutMetricsChange() {
        notchLayout.update(for: window.screen ?? NSScreen.main)
        let targetFrame = calculateRect(expanded: isExpanded)
        window.setFrame(targetFrame, display: true, animate: true)
    }

    @objc
    private func handleScreenParametersChange() {
        notchLayout.update(for: window.screen ?? NSScreen.main)
        let targetFrame = calculateRect(expanded: isExpanded)
        window.setFrame(targetFrame, display: true, animate: true)
    }

    private func calculateRect(expanded: Bool) -> CGRect {
        guard let screen = window?.screen ?? NSScreen.main else {
            return CGRect(
                x: 0,
                y: 0,
                width: expanded ? Theme.expandedWidth : notchLayout.metrics.compactWidth,
                height: expanded ? Theme.expandedHeight(topBarHeight: notchLayout.metrics.topBarHeight) : notchLayout.metrics.topBarHeight
            )
        }

        let metrics = notchLayout.update(for: screen)
        let frame = screen.frame

        let width = expanded
            ? min(Theme.expandedWidth, frame.width - 140)
            : min(metrics.compactWidth, frame.width - 220)
        let height = expanded ? Theme.expandedHeight(topBarHeight: metrics.topBarHeight) : metrics.topBarHeight
        let anchorX = metrics.notchMidX ?? frame.midX
        let x = anchorX - width / 2
        let topInset: CGFloat = metrics.hasNotch ? 0 : 22
        let y = frame.maxY - height - topInset
        return CGRect(x: x, y: y, width: width, height: height)
    }

    private func showOverlay() {
        window.orderFrontRegardless()
        // Ensure we don't steal focus
        NSApp.deactivate()
    }
}
