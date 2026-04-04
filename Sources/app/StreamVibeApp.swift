import SwiftUI

@main
struct StreamVibeApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate

    var body: some Scene {
        MenuBarExtra("Stream Vibe", systemImage: "pill.fill") {
            MenuBarContentView()
        }

        WindowGroup("Inbox", id: "inbox") {
            InboxWindowView()
        }
        .defaultSize(width: Theme.expandedWidth + 24, height: Theme.expandedPanelHeight + 52)

        WindowGroup("Settings", id: "settings") {
            SettingsView()
        }
        .defaultSize(width: 440, height: 260)
    }
}

private struct MenuBarContentView: View {
    @Environment(\.openWindow) private var openWindow
    @ObservedObject private var settings = AppSettingsStore.shared

    var body: some View {
        Text("Stream Vibe")
            .font(.system(size: 13, weight: .semibold))

        Toggle("Enable Overlay", isOn: $settings.overlayEnabled)
        Toggle("All Spaces", isOn: $settings.showOnAllSpaces)

        Divider()

        Button("Open Inbox") {
            NSApp.activate(ignoringOtherApps: true)
            openWindow(id: "inbox")
        }

        Button("Settings…") {
            NSApp.activate(ignoringOtherApps: true)
            openWindow(id: "settings")
        }

        Divider()
        Button("Quit") { NSApplication.shared.terminate(nil) }
    }
}
