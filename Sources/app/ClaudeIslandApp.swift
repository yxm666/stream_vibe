import SwiftUI

@main
struct ClaudeIslandApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate

    var body: some Scene {
        MenuBarExtra("Claude Island", systemImage: "pill.fill") {
            Text("Dynamic Island for Terminal Sessions")
            Divider()
            Button("Quit") { NSApplication.shared.terminate(nil) }
        }
    }
}
