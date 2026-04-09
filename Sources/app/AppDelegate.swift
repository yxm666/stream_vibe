import AppKit
import SwiftUI

@MainActor
class AppDelegate: NSObject, NSApplicationDelegate {
    private let settings = AppSettingsStore.shared
    private let agentManager = AgentManager()
    private var overlay: OverlayWindowController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        agentManager.start()

        // Listen for screen changes (lid close/open, display reconnect)
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleScreenParametersChange),
            name: NSApplication.didChangeScreenParametersNotification,
            object: nil
        )
        // Rebuild when app becomes active (after lid open)
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleScreenParametersChange),
            name: NSApplication.didBecomeActiveNotification,
            object: nil
        )

        createOverlay()
    }

    func applicationWillTerminate(_ notification: Notification) {
        agentManager.stop()
    }

    @objc
    private func handleScreenParametersChange() {
        overlay?.close()
        overlay = nil
        // Rebuild immediately
        createOverlay()
    }

    private func createOverlay() {
        guard overlay == nil else { return }
        overlay = OverlayWindowController(agentManager: agentManager)
    }
}

private final class KeyableWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

@MainActor
private final class OverlayWindowController {
    private let window: KeyableWindow
    private var isExpanded = false

    init(agentManager: AgentManager) {
        guard let screen = Self.primaryScreen() else { fatalError("No screen available") }

        let frame = Self.notchRect(on: screen, expanded: false)

        window = KeyableWindow(
            contentRect: frame,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.level = NSWindow.Level.statusBar
        window.hasShadow = false
        window.backgroundColor = .clear
        window.isOpaque = false
        window.collectionBehavior = [.stationary, .ignoresCycle, .canJoinAllSpaces]
        window.ignoresMouseEvents = false

        let rootView = NotchOverlayView(agentManager: agentManager) { [weak window] newSize in
            guard let window else { return }
            let screenFrame = window.frame
            let newWidth = newSize.width
            let newHeight = newSize.height
            let newX = screenFrame.origin.x + (screenFrame.width - newWidth) / 2
            let newY = screenFrame.maxY - newHeight
            window.setFrame(
                CGRect(x: newX, y: newY, width: newWidth, height: newHeight),
                display: true,
                animate: true
            )
        }
        window.contentView = NSHostingView(rootView: rootView)
        window.orderFrontRegardless()
    }

    private static func primaryScreen() -> NSScreen? {
        if let notchScreen = NSScreen.screens.first(where: { $0.safeAreaInsets.top > 0 }) {
            return notchScreen
        }
        return NSScreen.screens.first ?? NSScreen.main
    }

    private static func notchRect(on screen: NSScreen, expanded: Bool) -> CGRect {
        let barHeight: CGFloat = Theme.notchHeight
        let centerX = screen.frame.origin.x + screen.frame.width / 2

        let width: CGFloat = expanded ? Theme.expandedWidth : Theme.notchWidth
        let height: CGFloat = expanded ? barHeight + Theme.expandedPanelHeight : barHeight
        let x = centerX - width / 2

        let y = screen.frame.maxY - height
        return CGRect(x: x, y: y, width: width, height: height)
    }

    func close() {
        window.orderOut(nil)
        window.close()
    }
}
