import Foundation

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
