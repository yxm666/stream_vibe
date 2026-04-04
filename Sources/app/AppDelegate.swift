import AppKit
import SwiftUI

/// Application delegate that manages one overlay window per attached display.
@MainActor
class AppDelegate: NSObject, NSApplicationDelegate {
    private let settings = AppSettingsStore.shared
    private let agentManager = AgentManager()
    private var overlays: [CGDirectDisplayID: OverlayWindowController] = [:]

    func applicationDidFinishLaunching(_ notification: Notification) {
        agentManager.start()

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleScreenParametersChange),
            name: NSApplication.didChangeScreenParametersNotification,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleSettingsChange),
            name: .appSettingsDidChange,
            object: nil
        )

        syncOverlayWindows()
    }

    func applicationWillTerminate(_ notification: Notification) {
        agentManager.stop()
    }

    @objc
    private func handleScreenParametersChange() {
        syncOverlayWindows()
    }

    @objc
    private func handleSettingsChange() {
        for overlay in overlays.values {
            overlay.applyWindowBehavior(showOnAllSpaces: settings.showOnAllSpaces)
            overlay.updateVisibility(enabled: settings.overlayEnabled)
            overlay.updateFrame(animated: true)
        }
    }

    private func syncOverlayWindows() {
        let screens = NSScreen.screens
        let activeIDs = Set(screens.map(OverlayWindowController.displayID(for:)))

        for screen in screens {
            let displayID = OverlayWindowController.displayID(for: screen)
            if let overlay = overlays[displayID] {
                overlay.updateScreen(screen)
            } else {
                overlays[displayID] = OverlayWindowController(screen: screen, agentManager: agentManager)
            }
        }

        for (displayID, overlay) in overlays where !activeIDs.contains(displayID) {
            overlay.close()
            overlays.removeValue(forKey: displayID)
        }

        for overlay in overlays.values {
            overlay.applyWindowBehavior(showOnAllSpaces: settings.showOnAllSpaces)
            overlay.updateVisibility(enabled: settings.overlayEnabled)
            overlay.updateFrame(animated: false)
        }
    }
}

@MainActor
private final class OverlayWindowController {
    private(set) var screen: NSScreen
    private let agentManager: AgentManager
    private let notchLayout = NotchLayoutStore()
    private(set) var window: NSWindow
    private var isExpanded = false

    static func displayID(for screen: NSScreen) -> CGDirectDisplayID {
        let key = NSDeviceDescriptionKey("NSScreenNumber")
        return screen.deviceDescription[key] as? CGDirectDisplayID ?? 0
    }

    init(screen: NSScreen, agentManager: AgentManager) {
        self.screen = screen
        self.agentManager = agentManager
        self.window = NSWindow(
            contentRect: .zero,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false,
            screen: screen
        )

        window.level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 1)
        window.hasShadow = false
        window.backgroundColor = .clear
        window.isOpaque = false

        notchLayout.onMetricsChange = { [weak self] in
            self?.updateFrame(animated: true)
        }

        window.contentView = NSHostingView(
            rootView: NotchOverlayView(agentManager: agentManager, notchLayout: notchLayout) { [weak self] expanded in
                self?.isExpanded = expanded
                self?.updateFrame(animated: true)
            }
        )
    }

    func updateScreen(_ screen: NSScreen) {
        self.screen = screen
    }

    func updateFrame(animated: Bool) {
        window.setFrame(calculateRect(), display: true, animate: animated)
    }

    func applyWindowBehavior(showOnAllSpaces: Bool) {
        var behavior: NSWindow.CollectionBehavior = [.stationary, .ignoresCycle]
        if showOnAllSpaces {
            behavior.insert(.canJoinAllSpaces)
            behavior.insert(.fullScreenAuxiliary)
        }
        window.collectionBehavior = behavior
    }

    func updateVisibility(enabled: Bool) {
        if enabled {
            window.orderFrontRegardless()
            NSApp.deactivate()
        } else {
            window.orderOut(nil)
        }
    }

    func close() {
        window.orderOut(nil)
        window.close()
    }

    private func calculateRect() -> CGRect {
        let metrics = notchLayout.update(for: screen)
        let visibleFrame = screen.visibleFrame
        let expandedWidthFloor: CGFloat = 520

        let compactLimit: CGFloat
        if metrics.usesAuxiliaryNotchLayout {
            compactLimit = min(visibleFrame.width - 220, metrics.centerGapWidth + 92)
        } else {
            compactLimit = visibleFrame.width - 120
        }

        let availableExpandedWidth = max(360, visibleFrame.width - 48)
        let preferredExpandedWidth = min(Theme.expandedWidth, max(expandedWidthFloor, availableExpandedWidth))
        let width = isExpanded
            ? min(preferredExpandedWidth, visibleFrame.width - 16)
            : min(metrics.compactWidth, compactLimit)
        let height = isExpanded ? Theme.expandedHeight(topBarHeight: metrics.topBarHeight) : metrics.topBarHeight
        let anchorX = metrics.notchMidX ?? visibleFrame.midX
        let proposedX = anchorX - width / 2
        let x = min(max(proposedX, visibleFrame.minX), visibleFrame.maxX - width)
        let anchorY: CGFloat = metrics.hasNotch ? screen.frame.maxY : visibleFrame.maxY
        let y = anchorY - height
        return CGRect(x: x, y: y, width: width, height: height)
    }
}
