import SwiftUI

@main
struct StreamVibeApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate

    var body: some Scene {
        MenuBarExtra("Stream Vibe", systemImage: "pill.fill") {
            MenuBarContentView()
        }

        WindowGroup("Settings", id: "settings") {
            SettingsView()
        }
        .defaultSize(width: 440, height: 260)

        WindowGroup("Skills", id: "skills") {
            SkillsView()
        }
        .defaultSize(width: 820, height: 680)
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

        Button("Settings…") {
            NSApp.activate(ignoringOtherApps: true)
            openWindow(id: "settings")
        }

        Button("Skills…") {
            NSApp.activate(ignoringOtherApps: true)
            openWindow(id: "skills")
        }

        Divider()
        Button("Quit") { NSApplication.shared.terminate(nil) }
    }
}
