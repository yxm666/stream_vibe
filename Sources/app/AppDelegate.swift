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
    private var refreshTimer: Timer?

    init(agentManager: AgentManager) {
        guard let screen = NSScreen.main else { fatalError("No screen available") }

        let frame = Self.notchRect(on: screen, expanded: false)

        window = KeyableWindow(
            contentRect: frame,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.maximumWindow)) + 1)
        window.hasShadow = false
        window.backgroundColor = .clear
        window.isOpaque = false
        window.collectionBehavior = [.stationary, .ignoresCycle, .canJoinAllSpaces]
        window.ignoresMouseEvents = false

        let rootView = NotchOverlayView(
            agentManager: agentManager,
            onToggleExpand: { [weak self] expanding in
                self?.setExpanded(expanding)
            }
        )
        window.contentView = NSHostingView(rootView: rootView)
        window.orderFrontRegardless()

        // Periodically refresh position to handle lid close/open
        refreshTimer = Timer.scheduledTimer(withTimeInterval: 2.0, repeats: true) { [weak self] _ in
            self?.refreshPosition()
        }
    }

    private func refreshPosition() {
        guard let screen = NSScreen.main else { return }
        let rect = Self.notchRect(on: screen, expanded: isExpanded)
        if window.frame != rect {
            window.setFrame(rect, display: true, animate: false)
            window.orderFrontRegardless()
        }
    }

    private func setExpanded(_ value: Bool) {
        guard isExpanded != value else { return }
        isExpanded = value
        guard let screen = NSScreen.main else { return }
        let rect = Self.notchRect(on: screen, expanded: isExpanded)
        window.setFrame(rect, display: true, animate: false)
        window.orderFrontRegardless()
    }

    private static func notchRect(on screen: NSScreen, expanded: Bool) -> CGRect {
        let barHeight: CGFloat = Theme.notchHeight
        let anchorY: CGFloat = screen.frame.maxY
        let centerX = screen.frame.origin.x + screen.frame.width / 2

        let width: CGFloat = expanded ? Theme.expandedWidth : Theme.notchWidth
        let height: CGFloat = expanded ? barHeight + Theme.expandedPanelHeight : barHeight
        let x = centerX - width / 2
        return CGRect(x: x, y: anchorY - height, width: width, height: height)
    }

    func close() {
        refreshTimer?.invalidate()
        refreshTimer = nil
        window.orderOut(nil)
        window.close()
    }
}
