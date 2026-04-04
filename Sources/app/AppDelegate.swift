import AppKit
import SwiftUI

extension Notification.Name {
    static let overlayExpansionDidChange = Notification.Name("StreamVibe.overlayExpansionDidChange")
}

/// Application delegate that manages the overlay window lifecycle.
@MainActor
class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    var window: NSWindow!
    private var isExpanded = false
    private let notchLayout = NotchLayoutStore.shared
    private let settings = AppSettingsStore.shared
    private let agentManager = AgentManager.shared
    private var trackedScreen: NSScreen?
    private var mouseTrackingTimer: Timer?

    func applicationDidFinishLaunching(_ notification: Notification) {
        agentManager.start()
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
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleSettingsChange),
            name: .appSettingsDidChange,
            object: nil
        )
        applyWindowBehavior()
        startMouseTracking()
        updateOverlayVisibility()
    }

    func applicationWillTerminate(_ notification: Notification) {
        mouseTrackingTimer?.invalidate()
        mouseTrackingTimer = nil
        agentManager.stop()
    }

    private func createOverlayWindow() {
        let panel = OverlayPanel(
            contentRect: calculateRect(expanded: false),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        panel.level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 1)
        panel.hasShadow = false
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hidesOnDeactivate = false
        panel.isMovable = false
        panel.isMovableByWindowBackground = false
        panel.ignoresMouseEvents = false
        panel.delegate = self
        panel.contentView = NSHostingView(rootView: NotchOverlayView())
        window = panel
    }

    @objc
    private func handleOverlayExpansion(_ notification: Notification) {
        isExpanded = (notification.userInfo?["expanded"] as? Bool) ?? false
        syncWindowFrame(animated: true)
        if isExpanded {
            NSApp.activate(ignoringOtherApps: true)
            window.makeKeyAndOrderFront(nil)
        } else {
            window.orderFrontRegardless()
        }
    }

    @objc
    private func handleOverlayLayoutMetricsChange() {
        syncWindowFrame(animated: false)
    }

    @objc
    private func handleScreenParametersChange() {
        refreshTrackedScreen(force: true)
        syncWindowFrame(animated: false)
    }

    @objc
    private func handleSettingsChange() {
        applyWindowBehavior()
        refreshTrackedScreen(force: true)
        updateOverlayVisibility()
    }

    private func calculateRect(expanded: Bool) -> CGRect {
        guard let screen = trackedScreen
            ?? NotchLayoutStore.screenContainingMouse()
            ?? window?.screen
            ?? NSScreen.main
        else {
            return CGRect(
                x: 0,
                y: 0,
                width: expanded ? Theme.expandedWidth : notchLayout.metrics.compactWidth,
                height: expanded ? Theme.expandedHeight(topBarHeight: notchLayout.metrics.topBarHeight) : notchLayout.metrics.topBarHeight
            )
        }

        let metrics = notchLayout.update(for: screen)
        let screenFrame = metrics.screenFrame
        let visibleFrame = metrics.visibleFrame

        let width = expanded
            ? min(Theme.expandedWidth, max(420, visibleFrame.width - 48))
            : min(metrics.compactWidth, max(220, screenFrame.width - 80))
        let height = expanded ? Theme.expandedHeight(topBarHeight: metrics.topBarHeight) : metrics.topBarHeight
        let anchorX = metrics.notchMidX ?? screenFrame.midX
        let minX = screenFrame.minX + 12
        let maxX = screenFrame.maxX - width - 12
        let x = min(max(anchorX - width / 2, minX), maxX)
        let y = screenFrame.maxY - height
        return CGRect(x: x, y: y, width: width, height: height)
    }

    private func applyWindowBehavior() {
        var behavior: NSWindow.CollectionBehavior = [.stationary, .ignoresCycle]
        if settings.showOnAllSpaces {
            behavior.insert(.canJoinAllSpaces)
            behavior.insert(.fullScreenAuxiliary)
        }
        window.collectionBehavior = behavior
    }

    private func updateOverlayVisibility() {
        guard settings.overlayEnabled else {
            isExpanded = false
            window.orderOut(nil)
            return
        }

        refreshTrackedScreen(force: false)
        let metrics = notchLayout.update(for: trackedScreen)
        guard metrics.hasNotch else {
            isExpanded = false
            window.orderOut(nil)
            return
        }

        syncWindowFrame(animated: false)
        if isExpanded {
            window.makeKeyAndOrderFront(nil)
        } else {
            window.orderFrontRegardless()
        }
    }

    private func startMouseTracking() {
        mouseTrackingTimer?.invalidate()
        mouseTrackingTimer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.refreshTrackedScreen(force: false)
                self?.updateOverlayVisibility()
            }
        }
        RunLoop.main.add(mouseTrackingTimer!, forMode: .common)
    }

    private func refreshTrackedScreen(force: Bool) {
        if isExpanded, !force, window.isKeyWindow {
            trackedScreen = window.screen
            notchLayout.update(for: trackedScreen)
            return
        }

        let next = NotchLayoutStore.screenContainingMouse()
            ?? window.screen
            ?? NSScreen.main

        guard force || !isSameScreen(trackedScreen, next) else { return }
        trackedScreen = next
        notchLayout.update(for: next)
    }

    private func syncWindowFrame(animated: Bool) {
        guard settings.overlayEnabled, notchLayout.metrics.hasNotch else { return }
        let targetFrame = calculateRect(expanded: isExpanded)
        window.setFrame(targetFrame, display: true, animate: animated)
    }

    private func isSameScreen(_ lhs: NSScreen?, _ rhs: NSScreen?) -> Bool {
        guard let lhs, let rhs else { return lhs == nil && rhs == nil }
        return lhs.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber
            == rhs.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber
    }

    func windowDidResignKey(_ notification: Notification) {
        guard isExpanded else { return }
        isExpanded = false
        NotificationCenter.default.post(
            name: .overlayExpansionDidChange,
            object: nil,
            userInfo: ["expanded": false]
        )
    }
}
