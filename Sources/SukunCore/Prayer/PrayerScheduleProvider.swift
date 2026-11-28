import Foundation

/// Strategy protocol implemented by each remote prayer schedule source (`Vaktija.ba`, `Vaktija.eu`, `AlAdhan`).
/// Keeps `PrayerTimesService` open to new schedule sources without modifying core caching or fallback orchestration (OCP).
public protocol PrayerScheduleProvider: Sendable {
    var source: PrayerScheduleSource { get }

    /// Fetches daily prayer entries (commonly an entire month or year batch) containing `date`.
    func fetchScheduleEntries(
        for date: Date,
        preferences: PrayerPreferences,
        calendar: Calendar,
        session: URLSession
    ) async -> [RawDailyPrayerTimes]
}

public enum PrayerServiceError: Error, LocalizedError {
    case invalidPayload(String)

    public var errorDescription: String? {
        switch self {
        case .invalidPayload(let detail):
            return "Prayer schedule parsing failed: \(detail)"
        }
    }
}

/// Shared clock-time parsing helper used across all prayer schedule providers (DRY).
public enum PrayerClockParser {
    /// Parses `"HH:mm"` or `"HH:mm (CET)"` strings onto `dayStart` in `calendar`.
    public static func parse(_ raw: String, onDayStart dayStart: Date, calendar: Calendar) -> Date? {
        let clean = raw.split(separator: " ").first.map(String.init) ?? raw
        let parts = clean.trimmingCharacters(in: .whitespacesAndNewlines).split(separator: ":")
        guard parts.count >= 2,
              let hour = Int(parts[0]),
              let minute = Int(parts[1]),
              (0...23).contains(hour),
              (0...59).contains(minute) else {
            return nil
        }
        return calendar.date(bySettingHour: hour, minute: minute, second: 0, of: dayStart)
    }

    /// Handles post-midnight Isha timestamps (e.g. `"00:18"` in high-latitude summers) by rolling onto the following calendar day
    /// whenever parsed Isha precedes Maghrib.
    public static func normalizeIsha(_ isha: Date, afterMaghrib maghrib: Date, calendar: Calendar) -> Date {
        guard isha < maghrib else { return isha }
        return calendar.date(byAdding: .day, value: 1, to: isha) ?? isha.addingTimeInterval(86400)
    }
}

/// Generic JSON file cache helper eliminating repetitive disk read/write boilerplate.
struct DiskJSONCache: Sendable {
    let directory: URL?

    init(directory: URL?) {
        self.directory = directory
    }

    func load<T: Decodable>(_ type: T.Type, filename: String) -> T? {
        guard let fileURL = directory?.appendingPathComponent(filename),
              let data = try? Data(contentsOf: fileURL) else {
            return nil
        }
        return try? JSONDecoder().decode(T.self, from: data)
    }

    func save<T: Encodable>(_ value: T, filename: String) {
        guard let dir = directory else { return }
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let fileURL = dir.appendingPathComponent(filename)
        if let data = try? JSONEncoder().encode(value) {
            try? data.write(to: fileURL, options: .atomic)
        }
    }
}
