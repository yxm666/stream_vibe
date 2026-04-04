import Foundation

extension Notification.Name {
    static let appSettingsDidChange = Notification.Name("StreamVibe.appSettingsDidChange")
}

@MainActor
final class AppSettingsStore: ObservableObject {
    static let shared = AppSettingsStore()

    private enum Keys {
        static let overlayEnabled = "claudeIsland.overlayEnabled"
        static let showOnAllSpaces = "claudeIsland.showOnAllSpaces"
    }

    @Published var overlayEnabled: Bool {
        didSet { persist(Keys.overlayEnabled, value: overlayEnabled) }
    }

    @Published var showOnAllSpaces: Bool {
        didSet { persist(Keys.showOnAllSpaces, value: showOnAllSpaces) }
    }

    private init(defaults: UserDefaults = .standard) {
        overlayEnabled = defaults.object(forKey: Keys.overlayEnabled) as? Bool ?? true
        showOnAllSpaces = defaults.object(forKey: Keys.showOnAllSpaces) as? Bool ?? true
    }

    private func persist(_ key: String, value: Bool) {
        UserDefaults.standard.set(value, forKey: key)
        NotificationCenter.default.post(name: .appSettingsDidChange, object: nil)
    }
}
