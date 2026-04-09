import AppKit
import SwiftUI

@MainActor
final class ClaudeIslandAppDelegate: NSObject, NSApplicationDelegate {
    let agentManager = AgentManager(baseDirectory: AppSupportPaths.baseDirectory(named: "ClaudeIsland"))
    let capabilitiesManager = CapabilitiesManager(baseDirectory: AppSupportPaths.baseDirectory(named: "ClaudeIsland"))

    func applicationDidFinishLaunching(_ notification: Notification) {
        agentManager.start()
        capabilitiesManager.refresh()
    }

    func applicationWillTerminate(_ notification: Notification) {
        agentManager.stop()
    }
}

@main
struct ClaudeIslandApp: App {
    @NSApplicationDelegateAdaptor(ClaudeIslandAppDelegate.self) private var appDelegate

    var body: some Scene {
        WindowGroup("Claude Island") {
            ClaudeIslandRootView(
                agentManager: appDelegate.agentManager,
                capabilitiesManager: appDelegate.capabilitiesManager
            )
        }
        .defaultSize(width: 1240, height: 820)
        .commands {
            CommandGroup(replacing: .newItem) {}
        }
    }
}
