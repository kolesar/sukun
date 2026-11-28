import Foundation
import SukunCore

/// Dependency-inverted persistence boundary for ergonomic preferences, daily stats, 30-day history, and learned habits (DIP).
@MainActor
protocol ErgonomicPersistence {
    func loadPreferences() -> ErgonomicPreferences
    func savePreferences(_ preferences: ErgonomicPreferences)

    func loadStats(for today: Date) -> DailyErgonomicStats
    func saveStats(_ stats: DailyErgonomicStats)

    func loadHistory() -> ErgonomicHistory
    func saveHistory(_ history: ErgonomicHistory)

    func loadAdaptation() -> AdaptationProfile
    func saveAdaptation(_ profile: AdaptationProfile)
    func clearAdaptation()
}

@MainActor
final class UserDefaultsPersistenceStore: ErgonomicPersistence {
    private let defaults: UserDefaults
    private let legacyDefaults: UserDefaults?
    private let historyFileURL: URL?

    private enum Keys {
        static let preferences = "ergonomicPreferences.v2"
        static let stats = "dailyErgonomicStats.v2"
        static let historyFallback = "ergonomicHistory.v1"
        static let adaptation = "adaptationProfile.v1"
        static let legacyBundleIdentifier = "com.kolesar.stretch-reminder"
    }

    init(
        defaults: UserDefaults = .standard,
        legacySuiteName: String? = Keys.legacyBundleIdentifier,
        historyDirectory: URL? = nil
    ) {
        self.defaults = defaults
        self.legacyDefaults = legacySuiteName.flatMap { UserDefaults(suiteName: $0) }

        if let historyDirectory {
            self.historyFileURL = historyDirectory.appendingPathComponent("ergonomic-history-v1.json")
        } else if let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first {
            self.historyFileURL = appSupport
                .appendingPathComponent("Sukun", isDirectory: true)
                .appendingPathComponent("ergonomic-history-v1.json")
        } else {
            self.historyFileURL = nil
        }
    }

    func loadPreferences() -> ErgonomicPreferences {
        if let current = decode(ErgonomicPreferences.self, from: defaults, forKey: Keys.preferences) {
            return current
        }
        if let legacyDefaults,
           let migrated = decode(ErgonomicPreferences.self, from: legacyDefaults, forKey: Keys.preferences) {
            encode(migrated, forKey: Keys.preferences)
            return migrated
        }
        return ErgonomicPreferences()
    }

    func savePreferences(_ preferences: ErgonomicPreferences) {
        encode(preferences, forKey: Keys.preferences)
    }

    func loadStats(for today: Date = Date()) -> DailyErgonomicStats {
        let todayKey = DailyErgonomicStats.makeDateKey(for: today)
        if let decoded = decode(DailyErgonomicStats.self, from: defaults, forKey: Keys.stats),
           decoded.dateKey == todayKey {
            return decoded
        }
        if let legacyDefaults,
           let migrated = decode(DailyErgonomicStats.self, from: legacyDefaults, forKey: Keys.stats),
           migrated.dateKey == todayKey {
            encode(migrated, forKey: Keys.stats)
            return migrated
        }
        return DailyErgonomicStats(dateKey: todayKey)
    }

    func saveStats(_ stats: DailyErgonomicStats) {
        encode(stats, forKey: Keys.stats)
    }

    func loadHistory() -> ErgonomicHistory {
        if let url = historyFileURL,
           let data = try? Data(contentsOf: url),
           let decoded = try? JSONDecoder().decode(ErgonomicHistory.self, from: data) {
            return decoded
        }
        if let fallback = decode(ErgonomicHistory.self, from: defaults, forKey: Keys.historyFallback) {
            return fallback
        }
        return ErgonomicHistory()
    }

    func saveHistory(_ history: ErgonomicHistory) {
        guard let data = try? JSONEncoder().encode(history) else { return }
        if let url = historyFileURL {
            let dir = url.deletingLastPathComponent()
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            if (try? data.write(to: url, options: .atomic)) != nil {
                return
            }
        }
        defaults.set(data, forKey: Keys.historyFallback)
    }

    func loadAdaptation() -> AdaptationProfile {
        if let current = decode(AdaptationProfile.self, from: defaults, forKey: Keys.adaptation) {
            return current
        }
        if let legacyDefaults,
           let migrated = decode(AdaptationProfile.self, from: legacyDefaults, forKey: Keys.adaptation) {
            encode(migrated, forKey: Keys.adaptation)
            return migrated
        }
        return AdaptationProfile()
    }

    func saveAdaptation(_ profile: AdaptationProfile) {
        encode(profile, forKey: Keys.adaptation)
    }

    func clearAdaptation() {
        defaults.removeObject(forKey: Keys.adaptation)
    }

    // MARK: - Generic DRY JSON Helpers

    private func encode<T: Encodable>(_ value: T, forKey key: String) {
        if let data = try? JSONEncoder().encode(value) {
            defaults.set(data, forKey: key)
        }
    }

    private func decode<T: Decodable>(_ type: T.Type, from store: UserDefaults, forKey key: String) -> T? {
        guard let data = store.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }
}
