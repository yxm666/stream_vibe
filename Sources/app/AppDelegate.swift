import AppKit
import SwiftUI

/// Application delegate that manages the overlay window lifecycle.
class AppDelegate: NSObject, NSApplicationDelegate {
    var window: NSWindow!

    func applicationDidFinishLaunching(_ notification: Notification) {
        createOverlayWindow()
        showOverlay()
    }

    private func createOverlayWindow() {
        window = NSWindow(
            contentRect: calculateNotchRect(),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        window.level = .floating
        window.collectionBehavior = [.canJoinAllSpaces, .ignoresCycle, .fullScreenAuxiliary]
        window.hasShadow = false
        window.backgroundColor = .clear
        window.isOpaque = false
        window.contentView = NSHostingView(rootView: NotchOverlayView())
    }

    private func calculateNotchRect() -> CGRect {
        guard let screen = NSScreen.main else {
            return CGRect(x: 0, y: 0, width: 300, height: 40)
        }

        let frame = screen.frame
        let hasNotch = screen.safeAreaInsets.top > 0

        if hasNotch {
            // Position within the hardware notch area
            let notchWidth: CGFloat = 200
            let notchHeight: CGFloat = 36
            let x = frame.midX - notchWidth / 2
            let y = frame.maxY - notchHeight
            return CGRect(x: x, y: y, width: notchWidth, height: notchHeight)
        } else {
            // No notch — floating pill at top center
            let pillWidth: CGFloat = 300
            let pillHeight: CGFloat = 40
            let x = frame.midX - pillWidth / 2
            let y = frame.maxY - pillHeight - 20
            return CGRect(x: x, y: y, width: pillWidth, height: pillHeight)
        }
    }

    private func showOverlay() {
        window.orderFrontRegardless()
        // Ensure we don't steal focus
        NSApp.deactivate()
    }
}
