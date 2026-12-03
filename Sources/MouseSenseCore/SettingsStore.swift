import Foundation

/// Persists `MouseSettings` and initial `SystemBaseline` in `UserDefaults`.
public final class SettingsStore {
    public static let defaultKey = "com.mousesense.settings.v1"
    public static let baselineKey = "com.mousesense.baseline.v1"

    private let userDefaults: UserDefaults
    private let key: String
    private let baselineStorageKey: String

    public init(
        userDefaults: UserDefaults = .standard,
        key: String = SettingsStore.defaultKey,
        baselineStorageKey: String = SettingsStore.baselineKey
    ) {
        self.userDefaults = userDefaults
        self.key = key
        self.baselineStorageKey = baselineStorageKey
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

    public func loadBaseline() -> SystemBaseline? {
        guard let data = userDefaults.data(forKey: baselineStorageKey) else { return nil }
        return try? JSONDecoder().decode(SystemBaseline.self, from: data)
    }

    public func saveBaseline(_ baseline: SystemBaseline) {
        guard let data = try? JSONEncoder().encode(baseline) else { return }
        userDefaults.set(data, forKey: baselineStorageKey)
    }

    public func resetBaseline() {
        userDefaults.removeObject(forKey: baselineStorageKey)
    }
}
