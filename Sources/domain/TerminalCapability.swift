import Foundation

/// Declares what a terminal backend is actually capable of.
/// Not all terminals support the same operations.
struct TerminalCapability: OptionSet, Sendable {
    let rawValue: Int

    /// Can discover active sessions/panes
    static let discoverSessions = TerminalCapability(rawValue: 1 << 0)

    /// Can inject arbitrary text into a specific session (e.g. `wezterm send-text`)
    static let sendKeys = TerminalCapability(rawValue: 1 << 1)

    /// Can focus/activate a specific pane or tab within the terminal
    static let focusToPane = TerminalCapability(rawValue: 1 << 2)

    /// Can only bring the terminal app to front (no pane-level focus)
    static let focusToWindow = TerminalCapability(rawValue: 1 << 3)

    /// Supports event-driven monitoring (not just polling)
    static let monitorRealTime = TerminalCapability(rawValue: 1 << 4)

    /// Can kill a session or pane
    static let killSession = TerminalCapability(rawValue: 1 << 5)

    /// Convenience: all capabilities
    static let all: TerminalCapability = [
        .discoverSessions, .sendKeys, .focusToPane,
        .focusToWindow, .monitorRealTime, .killSession
    ]
}
