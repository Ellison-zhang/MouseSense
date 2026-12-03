import Foundation

/// Persists `MouseSettings` in `UserDefaults`.
public final class SettingsStore {
    public static let defaultKey = "com.mousesense.settings.v1"

    private let userDefaults: UserDefaults
    private let key: String

    public init(userDefaults: UserDefaults = .standard, key: String = SettingsStore.defaultKey) {
        self.userDefaults = userDefaults
        self.key = key
    }

    public func hasSavedSettings() -> Bool {
        userDefaults.data(forKey: key) != nil
    }

    public func load() -> MouseSettings? {
        guard let data = userDefaults.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(MouseSettings.self, from: data)
    }

    public func save(_ settings: MouseSettings) {
        guard let data = try? JSONEncoder().encode(settings) else { return }
        userDefaults.set(data, forKey: key)
    }

    public func reset() {
        userDefaults.removeObject(forKey: key)
    }
}
