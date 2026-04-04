import AppKit
import SwiftUI

@MainActor
class AppDelegate: NSObject, NSApplicationDelegate {
    private let settings = AppSettingsStore.shared
    private let agentManager = AgentManager()
    private var overlay: OverlayWindowController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        agentManager.start()

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleScreenParametersChange),
            name: NSApplication.didChangeScreenParametersNotification,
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
    private let targetScreen: NSScreen
    private var isExpanded = false

    static let pillHeight: CGFloat = 32
    static let compactWidth: CGFloat = 160
    static let expandedHeight: CGFloat = 420
    static let expandedWidth: CGFloat = 520

    init(agentManager: AgentManager) {
        guard let screen = NSScreen.main else { fatalError("No screen available") }
        self.targetScreen = screen

        let inset = screen.safeAreaInsets.top > 0 ? screen.safeAreaInsets.top : 0
        let frame = Self.centeredRect(on: screen, width: Self.compactWidth, height: Self.pillHeight)

        window = KeyableWindow(
            contentRect: frame,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.maximumWindow)))
        window.hasShadow = false
        window.backgroundColor = .clear
        window.isOpaque = false
        window.collectionBehavior = [.stationary, .ignoresCycle]

        let rootView = SimpleNotchPill(
            agentManager: agentManager,
            safeAreaTop: inset,
            onToggleExpand: { [weak self] expanding in
                self?.setExpanded(expanding)
            }
        )
        window.contentView = NSHostingView(rootView: rootView)
        window.orderFrontRegardless()
    }

    private func setExpanded(_ value: Bool) {
        guard isExpanded != value else { return }
        isExpanded = value
        let w = isExpanded ? Self.expandedWidth : Self.compactWidth
        let h = isExpanded ? Self.expandedHeight : Self.pillHeight
        let rect = Self.centeredRect(on: targetScreen, width: w, height: h)
        // No animation — prevents the rightward drift
        window.setFrame(rect, display: true, animate: false)
    }

    /// Center a rectangle horizontally on the given screen.
    /// Uses origin.x + width/2 to get the physical screen center,
    /// regardless of global virtual-space coordinates.
    private static func centeredRect(on screen: NSScreen, width: CGFloat, height: CGFloat) -> CGRect {
        let hasNotch = screen.safeAreaInsets.top > 0
        let anchorY: CGFloat = hasNotch ? screen.frame.maxY : screen.visibleFrame.maxY
        let centerX = screen.frame.origin.x + screen.frame.width / 2
        let x = centerX - width / 2
        let y = anchorY - height
        return CGRect(x: x, y: y, width: width, height: height)
    }

    func close() {
        window.orderOut(nil)
        window.close()
    }
}
