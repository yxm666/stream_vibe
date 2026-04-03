# Dynamic Island Terminal Manager (Code Name: "Claude Island")

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A macOS notch/Dynamic Island-style floating overlay that displays real-time status cards for multiple terminal sessions, allowing one-click command execution without switching windows.

**Architecture:** Pure Swift native macOS app. A non-focus-stealing overlay window renders session cards in the notch area. A background daemon monitors terminals via adapter plugins, communicates over Unix domain socket. Starts with WezTerm and tmux adapters; pluggable design for iTerm2/Terminal.app/Ghostty/etc. Inspired by Vibe Island's architecture but focused on general terminal session management rather than AI-agent-specific features.

**Tech Stack:** Swift 5.9+, SwiftUI, AppKit, AppleScript, wezterm CLI, tmux protocol, Unix domain sockets

---

## Reference: Vibe Island Architecture Analysis

Vibe Island uses: pure Swift + SwiftUI overlay + non-focus-stealing window + Unix socket communication + hook-based CLI integration + terminal window mapping across 13+ environments. We adopt the same core pattern but generalize the terminal adapter layer.

## File Structure Overview

```
claude-island/
├── Package.swift                          # Swift package manifest
├── ClaudeIsland.xcodeproj/                # Xcode project
├── Sources/ClaudeIslandApp/
│   ├── ClaudeIslandApp.swift              # App entry point
│   └── AppDelegate.swift                  # NSApplicationDelegate, overlay setup
├── Sources/ClaudeIslandCore/
│   ├── Domain/
│   │   ├── Session.swift                  # Session model
│   │   ├── SessionState.swift             # State enum (idle, running, error, stopped)
│   │   ├── CommandResult.swift            # Command execution result
│   │   └── QuickCommand.swift             # Preset command model
│   ├── Services/
│   │   ├── SocketServer.swift             # Unix socket listener
│   │   ├── SessionManager.swift           # Session lifecycle manager
│   │   └── CommandRouter.swift            # Route commands to correct terminal
│   └── Adapters/
│       ├── TerminalAdapter.swift          # Protocol definition
│       ├── WezTermAdapter.swift           # WezTerm implementation
│       ├── TmuxAdapter.swift              # tmux implementation
│       └── CompositeAdapter.swift         # Multi-adapter coordinator
├── Sources/ClaudeIslandUI/
│   ├── NotchOverlayView.swift             # Main overlay UI component
│   ├── SessionCard.swift                  # Individual session card view
│   ├── ExpandedPanel.swift                # Expanded detail/command panel
│   └── Theme.swift                        # Color, typography constants
├── Sources/ClaudeIslandCLI/
│   └── main.swift                         # Bridge CLI for hooks & manual control
├── scripts/
│   ├── setup-hooks.sh                     # One-time hook installation helper
│   └── dev-run.sh                         # Hot-reload dev runner
└── README.md
```

Each Swift source is kept small (under ~150 lines) for clarity. Domain models have no dependencies on services or UI. The adapter protocol defines a clean interface so new terminals can be added without touching core logic.

---

### Task 1: Project Scaffolding & Package Manifest

**Files:**
- Create: `claude-island/Package.swift`
- Create: `claude-island/scripts/dev-run.sh`
- Create: `claude-island/.gitignore`

- [ ] **Step 1: Initialize Swift package**

Run in `/Users/yangxinmeng/AIprojects/`:

```bash
mkdir -p claude-island && cd claude-island
swift package init --name ClaudeIsland --type executable
```

This creates the basic structure. Then replace with our multi-target layout.

- [ ] **Step 2: Write Package.swift**

```swift
// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "ClaudeIsland",
    platforms: [.macOS(.v13)],
    products: [
        .executable(name: "ClaudeIslandApp", targets: ["ClaudeIslandApp"]),
        .library(name: "ClaudeIslandCore", targets: ["ClaudeIslandCore"]),
    ],
    targets: [
        .executableTarget(
            name: "ClaudeIslandApp",
            dependencies: [
                "ClaudeIslandCore",
                "ClaudeIslandUI",
            ],
            path: "Sources/ClaudeIslandApp"
        ),
        .target(
            name: "ClaudeIslandCore",
            dependencies: [],
            path: "Sources/ClaudeIslandCore"
        ),
        .target(
            name: "ClaudeIslandUI",
            dependencies: ["ClaudeIslandCore"],
            path: "Sources/ClaudeIslandUI"
        ),
    ]
)
```

Note: For a proper macOS app with SwiftUI + AppKit, we'll also need an `.xcodeproj`. The `Package.swift` enables command-line building. After scaffolding, open in Xcode to configure as a macOS app target with `NSMainStoryboardFile` or programmatic `@main` App entry.

- [ ] **Step 3: Write .gitignore**

```
.build/
.swiftpm/
*.xcodeproj/
DerivedData/
.DS_Store
```

- [ ] **Step 4: Write dev-run.sh**

```bash
#!/bin/bash
cd "$(dirname "$0")/.."
swift build && swift run ClaudeIslandApp
```

```bash
chmod +x claude-island/scripts/dev-run.sh
```

- [ ] **Step 5: Initial commit**

```bash
cd /Users/yangxinmeng/AIprojects/claude-island
git init
git add Package.swift .gitignore scripts/dev-run.sh
git commit -m "feat: scaffold Claude Island dynamic island terminal manager

Initial package structure with multi-module Swift layout.
Supports both SPM CLI and future Xcode app target."
```

---

### Task 2: Domain Models

**Files:**
- Create: `claude-island/Sources/ClaudeIslandCore/Domain/Session.swift`
- Create: `claude-island/Sources/ClaudeIslandCore/Domain/SessionState.swift`
- Create: `claude-island/Sources/ClaudeIslandCore/Domain/CommandResult.swift`
- Create: `claude-island/Sources/ClaudeIslandCore/Domain/QuickCommand.swift`

These are simple value types — no external dependencies.

- [ ] **Step 1: Write SessionState.swift**

```swift
/// Represents the current state of a terminal session.
enum SessionState: String, Codable, Equatable {
    /// Terminal is idle (shell prompt ready)
    case idle
    /// Running a foreground process
    case running
    /// Last command exited with non-zero
    case error
    /// Session has been manually stopped/paused
    case stopped

    var displaySymbol: String {
        switch self {
        case .idle: return "●"
        case .running: return "◉"
        case .error: return "✕"
        case .stopped: return "■"
        }
    }

    var displayColor: SessionColor {
        switch self {
        case .idle: return .green
        case .running: return .yellow
        case .error: return .red
        case .stopped: return .gray
        }
    }
}

enum SessionColor: String {
    case green, yellow, red, gray
}
```

- [ ] **Step 2: Write Session.swift**

```swift
import Foundation

/// Represents a single terminal session being monitored.
struct Session: Identifiable, Equatable {
    let id: String                       // Unique session identifier
    let label: String                    // Human-readable name (e.g. "cc-main", "dev-server")
    let terminalType: TerminalType       // Which terminal backend
    let shellPID: pid_t?                 // Shell process ID (for monitoring)
    var state: SessionState              // Current state
    var lastActivity: Date               // Last time activity was detected
    var currentProcess: String?          // Name of running foreground process

    var isActive: Bool {
        state != .stopped
    }
}

/// Supported terminal backends.
enum TerminalType: String, Codable {
    case wezterm
    case tmux
    case iterm2      // Future
    case terminal    // Future
    case ghostty     // Future

    var displayName: String {
        switch self {
        case .wezterm: return "WezTerm"
        case .tmux: return "tmux"
        case .iterm2: return "iTerm2"
        case .terminal: return "Terminal"
        case .ghostty: return "Ghostty"
        }
    }
}
```

- [ ] **Step 3: Write CommandResult.swift**

```swift
/// Result of executing a quick command in a session.
struct CommandResult {
    let sessionId: String
    let command: String
    let exitCode: Int
    let output: String
    let success: Bool

    static func success(_ sessionId: String, command: String, output: String = "") -> Self {
        .init(sessionId: sessionId, command: command, exitCode: 0, output: output, success: true)
    }

    static func failure(_ sessionId: String, command: String, exitCode: Int = 1, error: String = "") -> Self {
        .init(sessionId: sessionId, command: command, exitCode: exitCode, output: error, success: false)
    }
}
```

- [ ] **Step 4: Write QuickCommand.swift**

```swift
/// A preset command that can be sent to any session from the overlay.
struct QuickCommand: Identifiable, Equatable {
    let id: UUID = UUID()
    let label: String                  // Button text
    let template: CommandTemplate      // What to execute

    enum CommandTemplate: Equatable {
        /// Send literal text to the terminal
        case sendKeys(String)
        /// Interrupt running process (Ctrl+C)
        case interrupt
        /// Kill the shell itself
        case kill
    }

    /// Built-in commands for common scenarios.
    static let defaults: [QuickCommand] = [
        .init(label: "⌘C", template: .interrupt),
        .init(label: "Enter ↵", template: .sendKeys("\n")),
    ]
}
```

- [ ] **Step 5: Commit**

```bash
cd /Users/yangxinmeng/AIprojects/claude-island
git add Sources/ClaudeIslandCore/Domain/*.swift
git commit -m "feat: add domain models for session management

Session, SessionState, CommandResult, QuickCommand value types.
Clean separation between domain and infrastructure."
```

---

### Task 3: Terminal Adapter Protocol

**Files:**
- Create: `claude-island/Sources/ClaudeIslandCore/Adapters/TerminalAdapter.swift`

Define the protocol that all terminal implementations must conform to. This is the extensibility boundary.

- [ ] **Step 1: Write TerminalAdapter.swift**

```swift
import Foundation

/// Protocol that every terminal backend must implement.
protocol TerminalAdapter: AnyObject {
    /// Identifier for this adapter type
    var terminalType: TerminalType { get }

    /// Discover active sessions managed by this terminal.
    /// Returns an array of Session objects with their current state.
    func discoverSessions() async -> [Session]

    /// Monitor session state changes. Yields updated sessions continuously.
    func monitorChanges() -> AsyncStream<[Session]>

    /// Execute a quick command in the specified session.
    func execute(_ command: QuickCommand, in session: Session) async -> CommandResult

    /// Switch focus to this session in the terminal UI (opens the terminal window).
    func focusSession(_ session: Session) async
}

/// Base implementation with shared logic.
class BaseAdapter {
    /// Run a shell command and capture stdout
    func shell(_ args: String...) async throws -> String {
        let process = Process()
        process.executableURL = URL(filePath: "/usr/bin/env")
        process.arguments = args
        process.standardOutput = Pipe()
        process.standardError = Pipe()

        try process.run()
        process.waitUntilExit()

        guard process.terminationStatus == 0 else {
            throw AdapterError.commandFailed(args.joined(separator: " "), process.terminationStatus)
        }

        let data = (process.standardOutput as! Pipe).fileHandleForReading.readDataToEndOfFile()
        return String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

enum AdapterError: LocalizedError {
    case notInstalled(TerminalType)
    case commandFailed(String, Int32)
    case noSessionFound(String)

    var errorDescription: String? {
        switch self {
        case .notInstalled(let type):
            return "\(type.displayName) is not installed or not in PATH"
        case .commandFailed(let cmd, let code):
            return "Command '\(cmd)' failed with exit code \(code)"
        case .noSessionFound(let id):
            return "No session found matching '\(id)'"
        }
    }
}
```

- [ ] **Step 2: Commit**

```bash
cd /Users/yangxinmeng/AIprojects/claude-island
git add Sources/ClaudeIslandCore/Adapters/TerminalAdapter.swift
git commit -m "feat: define TerminalAdapter protocol

Clean extensibility boundary for adding new terminal backends.
BaseAdapter provides shared shell execution utility."
```

---

### Task 4: WezTerm Adapter Implementation

**Files:**
- Create: `claude-island/Sources/ClaudeIslandCore/Adapters/WezTermAdapter.swift`

This is the first concrete adapter — our primary terminal. Uses `wezterm cli` for discovery and Lua hooks for command injection.

- [ ] **Step 1: Write WezTermAdapter.swift**

```swift
import Foundation

/// Adapter for WezTerm terminal emulator.
/// Uses `wezterm cli` for session discovery and pane-level command injection.
final class WezTermAdapter: TerminalAdapter {
    let terminalType: TerminalType = .wezterm

    private struct WezPaneInfo: Codable {
        let tab_id: UUID
        let pane_id: UInt64
        let window_id: UUID
        let title: String
        let foreground_text_label: String?
        let is_active: Bool
    }

    // MARK: - Session Discovery

    func discoverSessions() async -> [Session] {
        do {
            let json = try await shell("wezterm", "cli", "list", "--format", "json")
            guard !json.isEmpty, json != "null" else { return [] }

            let panes = try JSONDecoder().decode([WezPaneInfo].self, from: Data(json.utf8))

            return panes.map { pane in
                Session(
                    id: "wez-\(pane.pane_id)",
                    label: deriveLabel(from: pane),
                    terminalType: .wezterm,
                    shellPID: nil,
                    state: .idle,
                    lastActivity: .now,
                    currentProcess: pane.foreground_text_label?.isEmpty == false ? pane.foreground_text_label : nil
                )
            }
        } catch {
            return []
        }
    }

    // MARK: - Change Monitoring

    func monitorChanges() -> AsyncStream<[Session]> {
        AsyncStream { continuation in
            let timer = Timer.scheduledTimer(withTimeInterval: 2.0, repeats: true) { _ in
                Task {
                    let sessions = await self.discoverSessions()
                    continuation.yield(sessions)
                }
            }
            RunLoop.current.add(timer, forMode: .common)
        }
    }

    // MARK: - Command Execution

    func execute(_ command: QuickCommand, in session: Session) async -> CommandResult {
        let paneID = session.id.replacingOccurrences(of: "wez-", with: "")

        do {
            switch command.template {
            case .interrupt:
                // Ctrl+C via wezterm cli send-text
                try await shell("wezterm", "cli", "send-text", "--pane-id", paneID, "\u{3}")
                return .success(session.id, command: command.label)
            case .sendKeys(let text):
                try await shell("wezterm", "cli", "send-text", "--pane-id", paneID, text)
                return .success(session.id, command: command.label)
            case .kill:
                // Close the pane
                try await shell("wezterm", "cli", "close", "--pane-id", paneID)
                return .success(session.id, command: command.label, output: "Pane closed")
            }
        } catch {
            return .failure(session.id, command: command.label, error: error.localizedDescription)
        }
    }

    // MARK: - Focus

    func focusSession(_ session: Session) async {
        let paneID = session.id.replacingOccurrences(of: "wez-", with: "")
        try? await shell("wezterm", "cli", "activate-pane", "--pane-id", paneID)
    }

    // MARK: - Helpers

    private func deriveLabel(from pane: WezPaneInfo) -> String {
        if let title = pane.foreground_text_label, !title.isEmpty, title != "zsh", title != "bash" {
            return title
        }
        return "pane \(pane.pane_id)"
    }
}
```

- [ ] **Step 2: Commit**

```bash
cd /Users/yangxinmeng/AIprojects/claude-island
git add Sources/ClaudeIslandCore/Adapters/WezTermAdapter.swift
git commit -m "feat: implement WezTerm adapter

Session discovery via 'wezterm cli list', command injection via send-text,
change monitoring via periodic polling."
```

---

### Task 5: tmux Adapter Implementation

**Files:**
- Create: `claude-island/Sources/ClaudeIslandCore/Adapters/TmuxAdapter.swift`

Uses `tmux list-sessions`, `tmux send-keys`, etc.

- [ ] **Step 1: Write TmuxAdapter.swift**

```swift
import Foundation

/// Adapter for tmux terminal multiplexer.
/// Works independently of any GUI terminal — tmux runs in the background.
final class TmuxAdapter: BaseAdapter, TerminalAdapter {
    let terminalType: TerminalType = .tmux

    // MARK: - Session Discovery

    func discoverSessions() async -> [Session] {
        do {
            // Format: session_name:window_index.pane_index
            let raw = try await shell("tmux", "list-sessions", "-F", "#{session_name}:#{window_index}.#{pane_index},#{pane_current_command}")
            return raw.split(separator: "\n").compactMap { line -> Session? in
                let parts = line.split(separator: ",", maxSplits: 1)
                guard parts.count == 2 else { return nil }
                let ident = parts[0]
                let currentCmd = String(parts[1])

                let components = ident.split(separator: ":")
                guard components.count == 2 else { return nil }
                let name = String(components[0])
                let location = String(components[1])

                return Session(
                    id: "tmux-\(name)",
                    label: name,
                    terminalType: .tmux,
                    shellPID: nil,
                    state: currentCmd.isEmpty || currentCmd == "zsh" || currentCmd == "bash" ? .idle : .running,
                    lastActivity: .now,
                    currentProcess: currentCmd.isEmpty ? nil : currentCmd
                )
            }
        } catch {
            return []
        }
    }

    // MARK: - Change Monitoring

    func monitorChanges() -> AsyncStream<[Session]> {
        AsyncStream { continuation in
            let timer = Timer.scheduledTimer(withTimeInterval: 2.0, repeats: true) { _ in
                Task {
                    let sessions = await self.discoverSessions()
                    continuation.yield(sessions)
                }
            }
            RunLoop.current.add(timer, forMode: .common)
        }
    }

    // MARK: - Command Execution

    func execute(_ command: QuickCommand, in session: Session) async -> CommandResult {
        let name = session.id.replacingOccurrences(of: "tmux-", with: "")

        do {
            switch command.template {
            case .interrupt:
                try await shell("tmux", "send-keys", "-t", name, "C-c")
                return .success(session.id, command: command.label)
            case .sendKeys(let text):
                // Escape special characters for tmux send-keys
                let escaped = text.replacingOccurrences(of: "'", with: "'\\''")
                try await shell("tmux", "send-keys", "-t", name, escaped, "Enter")
                return .success(session.id, command: command.label)
            case .kill:
                try await shell("tmux", "kill-session", "-t", name)
                return .success(session.id, command: command.label, output: "Session killed")
            }
        } catch {
            return .failure(session.id, command: command.label, error: error.localizedDescription)
        }
    }

    // MARK: - Focus

    func focusSession(_ session: Session) async {
        let name = session.id.replacingOccurrences(of: "tmux-", with: "")
        try? await shell("tmux", "switch-client", "-t", name)
    }
}
```

- [ ] **Step 2: Commit**

```bash
cd /Users/yangxinmeng/AIprojects/claude-island
git add Sources/ClaudeIslandCore/Adapters/TmuxAdapter.swift
git commit -m "feat: implement tmux adapter

Session discovery via 'tmux list-sessions', command injection via send-keys.
Works independently of any GUI terminal."
```

---

### Task 6: Composite Adapter + SessionManager Service

**Files:**
- Create: `claude-island/Sources/ClaudeIslandCore/Adapters/CompositeAdapter.swift`
- Create: `claude-island/Sources/ClaudeIslandCore/Services/SessionManager.swift`

The composite adapter aggregates multiple terminal backends. SessionManager owns the master session registry.

- [ ] **Step 1: Write CompositeAdapter.swift**

```swift
import Foundation

/// Aggregates multiple TerminalAdapter instances into a unified session view.
final class CompositeAdapter {
    private let adapters: [any TerminalAdapter]
    private(set) var allSessions: [Session] = []

    init(adapters: [any TerminalAdapter]) {
        self.adapters = adapters
    }

    /// Convenience factory: auto-detect available terminals
    static func autoDetect() -> Self {
        var detected: [any TerminalAdapter] = []
        if isInPath("wezterm") { detected.append(WezTermAdapter()) }
        if isInPath("tmux") { detected.append(TmuxAdapter()) }
        return self.init(adapters: detected)
    }

    /// Refresh all sessions from all adapters.
    func refreshAll() async {
        let results = await withTaskGroup(of: [(any TerminalAdapter, [Session])].self) { group in
            var collected: [(any TerminalAdapter, [Session])] = []
            for adapter in adapters {
                group.addTask {
                    let sessions = await adapter.discoverSessions()
                    return [(adapter, sessions)]
                }
            }
            for await batch in group {
                collected.append(contentsOf: batch)
            }
            return collected
        }

        allSessions = results.flatMap { $0.1 }
    }

    /// Find session by ID across all adapters.
    func findSession(id: String) -> Session? {
        allSessions.first { $0.id == id }
    }

    /// Get the adapter responsible for a session.
    func adapter(for session: Session) -> (any TerminalAdapter)? {
        adapters.first { $0.terminalType == session.terminalType }
    }

    private static func isInPath(_ command: String) -> Bool {
        let process = Process()
        process.executableURL = URL(filePath: "/usr/bin/env")
        process.arguments = ["which", command]
        process.standardOutput = Pipe()
        try? process.run()
        process.waitUntilExit()
        return process.terminationStatus == 0
    }
}
```

- [ ] **Step 2: Write SessionManager.swift**

```swift
import Foundation
import Combine

/// Central session registry. Owns the master state and coordinates monitoring.
@MainActor
final class SessionManager: ObservableObject {
    @Published var sessions: [Session] = []
    @Published var selectedSession: Session?

    private let composite: CompositeAdapter
    private var monitorTask: Task<Void, Never>?

    init(composite: CompositeAdapter) {
        self.composite = composite
    }

    /// Start continuous monitoring. Call once at app launch.
    func startMonitoring() {
        Task { [weak self] in
            guard let self else { return }
            while true {
                await composite.refreshAll()
                sessions = composite.allSessions.sorted { a, b in
                    // Idle sessions first, then running, then error
                    a.state.hashValue < b.state.hashValue
                }
                try? await Task.sleep(for: .seconds(2))
            }
        }
    }

    /// Stop monitoring.
    func stopMonitoring() {
        monitorTask?.cancel()
        monitorTask = nil
    }

    /// Execute a quick command in a session.
    func execute(_ command: QuickCommand, in session: Session) async {
        guard let adapter = composite.adapter(for: session) else { return }
        let result = await adapter.execute(command, in: session)
        if result.success {
            // Re-discover to pick up state change
            await composite.refreshAll()
            sessions = composite.allSessions
        }
    }

    /// Jump to a session in the actual terminal.
    func focus(_ session: Session) async {
        guard let adapter = composite.adapter(for: session) else { return }
        await adapter.focusSession(session)
    }

    /// Add custom preset commands to a session (stored locally).
    func addCustomCommand(_ command: QuickCommand, to sessionId: String) {
        // Stored in user preferences — placeholder for Phase 2
    }
}
```

- [ ] **Step 3: Commit**

```bash
cd /Users/yangxinmeng/AIprojects/claude-island
git add Sources/ClaudeIslandCore/Adapters/CompositeAdapter.swift \
        Sources/ClaudeIslandCore/Services/SessionManager.swift
git commit -m "feat: add CompositeAdapter and SessionManager

Composite aggregates multiple terminal backends with auto-detection.
SessionManager provides reactive session state via Combine @Published."
```

---

### Task 7: Non-Focus-Stealing Overlay Window

**Files:**
- Create: `claude-island/Sources/ClaudeIslandApp/ClaudeIslandApp.swift`
- Create: `claude-island/Sources/ClaudeIslandApp/AppDelegate.swift`

The critical UX piece — a window that sits in the notch area without stealing focus from the editor.

- [ ] **Step 1: Write AppDelegate.swift**

```swift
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
```

- [ ] **Step 2: Write ClaudeIslandApp.swift**

```swift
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
```

Note: For the full notch-overlay experience (rather than a menu bar extra), we need to modify the app to not require a main menu bar. In Xcode, set `LSUIElement = true` in Info.plist to make it a background/UI-only app. Also need to add the entitlement for accessing terminal process info.

- [ ] **Step 3: Create Info.plist configuration**

Add to the Xcode project target settings (not a file we write directly):
- `Application is agent (UIElement)` → YES
- `LSMinimumSystemVersion` → 13.0
- Enable Hardened Runtime: NO (needed for AppleScript calls)

- [ ] **Step 4: Commit**

```bash
cd /Users/yangxinmeng/AIprojects/claude-island
git add Sources/ClaudeIslandApp/*.swift
git commit -m "feat: add overlay window with non-focus-stealing behavior

Borderless NSWindow positioned in notch area, falls back to floating
pill on non-notch displays. LSUIElement mode for background-only app."
```

---

### Task 8: Session Card UI Component

**Files:**
- Create: `claude-island/Sources/ClaudeIslandUI/NotchOverlayView.swift`
- Create: `claude-island/Sources/ClaudeIslandUI/SessionCard.swift`
- Create: `claude-island/Sources/ClaudeIslandUI/ExpandedPanel.swift`
- Create: `claude-island/Sources/ClaudeIslandUI/Theme.swift`

SwiftUI views for the collapsed pill, expanded panel, and individual session cards.

- [ ] **Step 1: Write Theme.swift**

```swift
import SwiftUI

enum Theme {
    // Colors
    static let background = Color.black.opacity(0.85)
    static let cardBackground = Color.white.opacity(0.1)
    static let borderColor = Color.white.opacity(0.15)
    static let textPrimary = Color.white
    static let textSecondary = Color.gray

    // Status colors
    static let statusGreen = Color.green
    static let statusYellow = Color.yellow
    static let statusRed = Color.red
    static let statusGray = Color.gray

    // Typography
    static let capsuleFont = Font.system(size: 11, weight: .medium, design: .rounded)
    static let labelFont = Font.system(size: 13, weight: .semibold)
    static let subtitleFont = Font.system(size: 11, weight: .regular)
    static let buttonFont = Font.system(size: 10, weight: .bold, design: .monospaced)

    // Dimensions
    static let cornerRadius: CGFloat = 14
    static let cardSpacing: CGFloat = 6
    static let padding: CGFloat = 8
    static let collapsedWidth: CGFloat = 200
    static let collapsedHeight: CGFloat = 36
    static let expandedWidth: CGFloat = 320
    static let cardHeight: CGFloat = 32
}
```

- [ ] **Step 2: Write SessionCard.swift**

```swift
import SwiftUI

/// Compact row representing a single session in the expanded panel.
struct SessionCard: View {
    let session: Session
    let onTap: () -> Void
    let onInterrupt: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            // Status indicator
            Circle()
                .fill(statusColor)
                .frame(width: 8, height: 8)

            // Label
            VStack(alignment: .leading, spacing: 0) {
                Text(session.label)
                    .font(Theme.labelFont)
                    .foregroundColor(Theme.textPrimary)

                if let proc = session.currentProcess {
                    Text(proc)
                        .font(Theme.subtitleFont)
                        .foregroundColor(Theme.textSecondary)
                }
            }

            Spacer()

            // Quick action buttons
            if session.state == .running {
                Button(action: onInterrupt) {
                    Text("⌘C")
                        .font(Theme.buttonFont)
                        .foregroundColor(Theme.textPrimary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.red.opacity(0.3))
                        .cornerRadius(4)
                }
                .buttonStyle(.plain)
            }

            // Arrow indicator
            Image(systemName: "chevron.right")
                .font(.system(size: 10))
                .foregroundColor(Theme.textSecondary)
        }
        .padding(Theme.padding)
        .background(Theme.cardBackground)
        .cornerRadius(Theme.cornerRadius)
        .onTapGesture(perform: onTap)
    }

    private var statusColor: Color {
        switch session.state.displayColor {
        case .green: return Theme.statusGreen
        case .yellow: return Theme.statusYellow
        case .red: return Theme.statusRed
        case .gray: return Theme.statusGray
        }
    }
}
```

- [ ] **Step 3: Write ExpandedPanel.swift**

```swift
import SwiftUI

/// Expanded panel shown when user clicks the pill. Lists all sessions
/// with quick-action buttons.
struct ExpandedPanel: View {
    @ObservedObject var sessionManager: SessionManager
    @State private var animationProgress: CGFloat = 0

    var body: some View {
        VStack(spacing: Theme.cardSpacing) {
            // Header
            HStack {
                Text("Sessions")
                    .font(Theme.capsuleFont)
                    .foregroundColor(Theme.textSecondary)
                Spacer()
                Text("\(sessionManager.sessions.count)")
                    .font(Theme.capsuleFont)
                    .foregroundColor(Theme.textSecondary)
            }
            .padding(.horizontal, Theme.padding)
            .padding(.top, Theme.padding)

            // Session list
            ScrollView {
                VStack(spacing: Theme.cardSpacing) {
                    ForEach(Array(sessionManager.sessions.enumerated()), id: \.element.id) { _, session in
                        SessionCard(
                            session: session,
                            onTap: { Task { await sessionManager.focus(session) } },
                            onInterrupt: {
                                Task {
                                    await sessionManager.execute(
                                        QuickCommand(label: "⌘C", template: .interrupt),
                                        in: session
                                    )
                                }
                            }
                        )
                    }
                }
                .padding(.horizontal, Theme.padding)
            }
            .frame(maxHeight: 400)
        }
        .frame(width: Theme.expandedWidth)
        .background(Theme.background)
        .cornerRadius(Theme.cornerRadius)
        .overlay(
            RoundedRectangle(cornerRadius: Theme.cornerRadius)
                .stroke(Theme.borderColor, lineWidth: 1)
        )
    }
}
```

- [ ] **Step 4: Write NotchOverlayView.swift**

```swift
import SwiftUI

/// The root overlay view. Renders either a compact pill or an expanded panel.
struct NotchOverlayView: View {
    @StateObject private var sessionManager: SessionManager
    @State private var isExpanded = false

    init() {
        let composite = CompositeAdapter.autoDetect()
        let manager = SessionManager(composite: composite)
        _sessionManager = StateObject(wrappedValue: manager)
    }

    var body: some View {
        Group {
            if isExpanded {
                ExpandedPanel(sessionManager: sessionManager)
                    .transition(.move(edge: .top).combined(with: .opacity))
            } else {
                CompactPill(sessionCount: sessionManager.sessions.count)
            }
        }
        .onAppear {
            sessionManager.startMonitoring()
        }
        .animation(.spring(response: 0.3, dampingFraction: 0.8), value: isExpanded)
    }

    /// Compact pill shown by default — a rounded rectangle with session count dots.
    struct CompactPill: View {
        let sessionCount: Int

        var body: some View {
            HStack(spacing: 6) {
                // Logo dot
                Circle()
                    .fill(Color.blue)
                    .frame(width: 8, height: 8)

                // Session count indicators
                ForEach(0..<min(sessionCount, 5), id: \.self) { _ in
                    Circle()
                        .fill(Theme.statusGreen)
                        .frame(width: 6, height: 6)
                }

                // Plus indicator if more
                if sessionCount > 5 {
                    Text("+\(sessionCount - 5)")
                        .font(Theme.capsuleFont)
                        .foregroundColor(Theme.textSecondary)
                }
            }
            .padding(.horizontal, Theme.padding)
            .padding(.vertical, 6)
            .background(Theme.background)
            .cornerRadius(Theme.collapsedHeight / 2)
            .overlay(
                RoundedRectangle(cornerRadius: Theme.collapsedHeight / 2)
                    .stroke(Theme.borderColor, lineWidth: 1)
            )
        }
    }
}
```

- [ ] **Step 5: Commit**

```bash
cd /Users/yangxinmeng/AIprojects/claude-island
git add Sources/ClaudeIslandUI/*.swift
git commit -m "feat: add SwiftUI overlay views

Compact pill with session dots, expanded panel with session cards,
non-focus-stealing theme. Clean Theme constants module."
```

---

### Task 9: Build Configuration & Xcode Project Setup

**Files:**
- Modify: Xcode project settings (manual steps)
- Create: `claude-island/README.md`
- Create: `claude-island/scripts/setup-xcode.sh`

Document the Xcode setup since some things (entitlements, LSUIElement, signing) can't be fully automated via SPM.

- [ ] **Step 1: Write README.md**

```markdown
# Claude Island

A macOS Dynamic Island-style overlay for managing multiple terminal sessions.

## Features

- Real-time session status cards (idle/running/error) for WezTerm and tmux
- One-click command injection (Ctrl+C, Enter, etc.) without switching windows
- Pluggable adapter architecture for easy addition of iTerm2/Terminal.app/Ghostty support
- Non-focus-stealing overlay that respects your editor keyboard focus

## Requirements

- macOS 13.0+ (Ventura or later)
- Swift 5.9+ / Xcode 15+
- At least one supported terminal: WezTerm, tmux

## Setup

### Option A: Xcode (recommended for full overlay)

1. Open Xcode and create a new macOS App project
2. Set deployment target to macOS 13.0
3. In Info.plist, add `Application is agent (UIElement)` = YES
4. Copy sources from `Sources/` into the project
5. Add the framework references (AppKit, SwiftUI)
6. Build & Run

### Option B: Swift Package (CLI only, no UI)

```bash
swift build
swift run ClaudeIslandApp
```

## Architecture

```
┌─────────────┐   ┌──────────────┐   ┌─────────────┐
│  SwiftUI UI │ ← │ SessionMgr   │ → │ Adapters    │
│  (overlay)  │   │ (@Published) │   │ Wez/tmux    │
└─────────────┘   └──────────────┘   └─────────────┘
```

See `docs/` for detailed design documents.
```

- [ ] **Step 2: Write setup-xcode.sh**

```bash
#!/bin/bash
# Helper script to verify Xcode is configured correctly.
set -euo pipefail

echo "Checking requirements..."

# Check Swift version
swift_version=$(swift --version | head -1)
echo "Swift: $swift_version"

# Check Xcode
if ! xcode-select -p >/dev/null 2>&1; then
    echo "ERROR: Xcode command line tools not installed."
    echo "Run: xcode-select --install"
    exit 1
fi

# Check supported terminals
for cmd in wezterm tmux; do
    if command -v "$cmd" &>/dev/null; then
        echo "✓ Found: $cmd ($(which $cmd))"
    else
        echo "✗ Not found: $cmd (optional)"
    fi
done

echo ""
echo "Setup complete. Open Xcode and build!"
```

```bash
chmod +x claude-island/scripts/setup-xcode.sh
```

- [ ] **Step 3: Final commit**

```bash
cd /Users/yangxinmeng/AIprojects/claude-island
git add README.md scripts/setup-xcode.sh
git commit -m "docs: add README and setup scripts

Build instructions for both Xcode and SPM modes.
Requirements check helper script."
```

---

## Testing Strategy

Phase 1 focuses on getting the core loop working: detect sessions → display overlay → execute commands. Unit tests will be added in Phase 2 alongside each adapter. For Phase 1:

1. **Manual test**: Launch app with WezTerm open, verify session dots appear in notch
2. **Manual test**: Click pill to expand, verify session list shows correct labels
3. **Manual test**: Click ⌘C on a running session, verify process stops
4. **Manual test**: Open tmux session separately, verify it appears too
5. **Manual test**: Verify app never steals focus — type in Xcode while overlay is visible

## Rollout Plan

| Milestone | Deliverable | Verification |
|-----------|-------------|--------------|
| M1: Core loop | Detect + display WezTerm sessions | Session dots update in real-time |
| M2: tmux support | tmux sessions appear alongside WezTerm | Both types visible simultaneously |
| M3: Commands | Interrupt/Enter work on all sessions | Ctrl+C kills running process |
| M4: Polish | Expand/collapse animation, correct notch positioning | Visual match with reference screenshots |

## Future Adapters (Phase 2+)

| Terminal | Mechanism | Effort |
|----------|-----------|--------|
| iTerm2 | AppleScript (`osascript`) + `iTerm2` scripting bridge | ~80 lines |
| Terminal.app | AppleScript (`tell application "Terminal"`) | ~50 lines |
| Ghostty | IPC socket (once Ghostty exposes it) | TBD |
| Alacritty | IPC via named pipes | TBD |
| Kitty | `kitty @ list-windows` + `kitty @ send-text` | ~60 lines |

Each new adapter implements the 4-method `TerminalAdapter` protocol and registers itself in `CompositeAdapter.autoDetect()`. No other code changes needed.
