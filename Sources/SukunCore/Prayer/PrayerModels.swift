import Foundation

// MARK: - Prayer Identity & Schedule Sources

/// Represents the five obligatory daily prayers plus sunrise (used as the end of Fajr and anchor for custom rules).
public enum PrayerName: String, CaseIterable, Codable, Hashable, Identifiable, Sendable {
    case fajr
    case sunrise
    case dhuhr
    case asr
    case maghrib
    case isha

    public var id: String { rawValue }

    /// Obligatory prayers shown for reminders and completion tracking.
    public static var obligatoryPrayers: [PrayerName] {
        [.fajr, .dhuhr, .asr, .maghrib, .isha]
    }

    public var isObligatoryPrayer: Bool {
        self != .sunrise
    }

    public var displayName: String {
        switch self {
        case .fajr: return "Fajr"
        case .sunrise: return "Sunrise"
        case .dhuhr: return "Dhuhr"
        case .asr: return "Asr"
        case .maghrib: return "Maghrib"
        case .isha: return "Isha"
        }
    }

    public var sfSymbol: String {
        switch self {
        case .fajr: return "sun.horizon.fill"
        case .sunrise: return "sunrise.fill"
        case .dhuhr: return "sun.max.fill"
        case .asr: return "sun.min.fill"
        case .maghrib: return "sunset.fill"
        case .isha: return "moon.stars.fill"
        }
    }
}

/// Source used to obtain daily astronomical or official prayer timings.
public enum PrayerScheduleSource: String, CaseIterable, Codable, Sendable {
    case vaktijaBA
    case vaktijaEU
    case alAdhan
    case offlineAstronomical

    public var displayName: String {
        switch self {
        case .vaktijaBA: return "Vaktija.ba (BiH & Sandzak)"
        case .vaktijaEU: return "Vaktija.eu (Europe)"
        case .alAdhan: return "AlAdhan API (Global)"
        case .offlineAstronomical: return "Offline Astronomical"
        }
    }

    public var shortLabel: String {
        switch self {
        case .vaktijaBA: return "Vaktija.ba"
        case .vaktijaEU: return "Vaktija.eu"
        case .alAdhan: return "AlAdhan"
        case .offlineAstronomical: return "Offline"
        }
    }
}

/// Standard prayer calculation conventions used for global AlAdhan and offline astronomical calculations.
public enum PrayerCalculationMethod: String, CaseIterable, Codable, Sendable {
    case turkeyDiyanet
    case muslimWorldLeague
    case isna
    case egyptian
    case ummAlQura
    case karachi
    case singapore
    case kuwait
    case qatar
    case tehran
    case moonsightingCommittee

    public var displayName: String {
        switch self {
        case .turkeyDiyanet: return "Diyanet (Turkey / Balkans)"
        case .muslimWorldLeague: return "Muslim World League (MWL)"
        case .isna: return "ISNA (North America)"
        case .egyptian: return "Egyptian General Authority"
        case .ummAlQura: return "Umm Al-Qura (Makkah)"
        case .karachi: return "University of Islamic Sciences, Karachi"
        case .singapore: return "MUIS (Singapore)"
        case .kuwait: return "Kuwait"
        case .qatar: return "Qatar"
        case .tehran: return "Tehran (Geophysics)"
        case .moonsightingCommittee: return "Moonsighting Committee"
        }
    }

    /// Corresponding `method` parameter for `https://api.aladhan.com/v1`.
    public var alAdhanMethodID: Int {
        switch self {
        case .turkeyDiyanet: return 13
        case .muslimWorldLeague: return 3
        case .isna: return 2
        case .egyptian: return 5
        case .ummAlQura: return 4
        case .karachi: return 1
        case .singapore: return 11
        case .kuwait: return 9
        case .qatar: return 10
        case .tehran: return 7
        case .moonsightingCommittee: return 15
        }
    }

    /// Solar depression angle below the horizon for Fajr (degrees).
    public var fajrAngle: Double {
        switch self {
        case .turkeyDiyanet: return 18.0
        case .muslimWorldLeague: return 18.0
        case .isna: return 15.0
        case .egyptian: return 19.5
        case .ummAlQura: return 18.5
        case .karachi: return 18.0
        case .singapore: return 20.0
        case .kuwait: return 18.0
        case .qatar: return 18.0
        case .tehran: return 17.7
        case .moonsightingCommittee: return 18.0
        }
    }

    /// Solar depression angle below the horizon for Isha (degrees), or `nil` when defined by fixed minutes after Maghrib.
    public var ishaAngle: Double? {
        switch self {
        case .turkeyDiyanet: return 17.0
        case .muslimWorldLeague: return 17.0
        case .isna: return 15.0
        case .egyptian: return 17.5
        case .ummAlQura: return nil
        case .karachi: return 18.0
        case .singapore: return 18.0
        case .kuwait: return 17.5
        case .qatar: return nil
        case .tehran: return 14.0
        case .moonsightingCommittee: return 18.0
        }
    }

    /// Fixed interval in minutes after Maghrib when `ishaAngle` is `nil`.
    public var ishaFixedMinutesAfterMaghrib: Int? {
        switch self {
        case .ummAlQura, .qatar: return 90
        default: return nil
        }
    }
}

/// Juristic school for Asr shadow length calculation.
public enum AsrJuristicSchool: String, CaseIterable, Codable, Sendable {
    case standard
    case hanafi

    public var displayName: String {
        switch self {
        case .standard: return "Standard (Shafi / Maliki / Hanbali)"
        case .hanafi: return "Hanafi"
        }
    }

    /// AlAdhan `school` query parameter (`0` = Standard, `1` = Hanafi).
    public var alAdhanSchoolID: Int {
        self == .hanafi ? 1 : 0
    }

    /// Shadow multiplier used in astronomical Asr altitude calculation.
    public var shadowFactor: Double {
        self == .hanafi ? 2.0 : 1.0
    }
}

/// Fallback adjustment method for locations above 48.5 degrees latitude during summer twilight anomalies.
public enum HighLatitudeRule: String, CaseIterable, Codable, Sendable {
    case twilightAngle
    case middleOfTheNight
    case seventhOfTheNight

    public var displayName: String {
        switch self {
        case .twilightAngle: return "Twilight Angle (1/60th)"
        case .middleOfTheNight: return "Middle of the Night (1/2)"
        case .seventhOfTheNight: return "Seventh of the Night (1/7)"
        }
    }

    /// AlAdhan `latitudeAdjustmentMethod` query parameter (`1` = Middle of Night, `2` = One Seventh, `3` = Angle Based).
    public var alAdhanLatitudeAdjustmentID: Int {
        switch self {
        case .middleOfTheNight: return 1
        case .seventhOfTheNight: return 2
        case .twilightAngle: return 3
        }
    }
}

// MARK: - Custom Per-Prayer Scheduling Rules

/// Defines how a user customizes when a specific prayer reminder fires relative to its official Vaktija time.
public enum PrayerRuleMode: String, CaseIterable, Codable, Sendable {
    case standard
    case seasonalFixed
    case beforeSunrise
    case offsetMinutes

    public var displayName: String {
        switch self {
        case .standard: return "Official Vaktija Time"
        case .seasonalFixed: return "Fixed Seasonal (Summer / Winter)"
        case .beforeSunrise: return "Minutes Before Sunrise"
        case .offsetMinutes: return "Minute Offset (+/-)"
        }
    }
}

/// Per-prayer customization rule supporting fixed summer/winter times (e.g. Dhuhr 13:30 / 12:30)
/// and sunrise-anchored scheduling (e.g. Fajr 30 minutes before sunrise).
public struct PrayerCustomRule: Codable, Equatable, Hashable, Sendable {
    public var mode: PrayerRuleMode
    public var summerHour: Int
    public var summerMinute: Int
    public var winterHour: Int
    public var winterMinute: Int
    public var minutesBeforeSunrise: Int
    public var offsetMinutes: Int
    /// Ensures a fixed custom time never fires before the official astronomical prayer start
    /// (for instance, when winter Dhuhr starts at 12:04 in late January).
    public var clampToEarliestValid: Bool

    public init(
        mode: PrayerRuleMode = .standard,
        summerHour: Int = 13,
        summerMinute: Int = 30,
        winterHour: Int = 12,
        winterMinute: Int = 30,
        minutesBeforeSunrise: Int = 30,
        offsetMinutes: Int = 0,
        clampToEarliestValid: Bool = true
    ) {
        self.mode = mode
        self.summerHour = min(max(summerHour, 0), 23)
        self.summerMinute = min(max(summerMinute, 0), 59)
        self.winterHour = min(max(winterHour, 0), 23)
        self.winterMinute = min(max(winterMinute, 0), 59)
        self.minutesBeforeSunrise = min(max(minutesBeforeSunrise, 5), 120)
        self.offsetMinutes = min(max(offsetMinutes, -90), 90)
        self.clampToEarliestValid = clampToEarliestValid
    }

    public static let standard = PrayerCustomRule(mode: .standard)

    public static func bosnianDhuhrDefault() -> PrayerCustomRule {
        PrayerCustomRule(
            mode: .seasonalFixed,
            summerHour: 13,
            summerMinute: 30,
            winterHour: 12,
            winterMinute: 30,
            clampToEarliestValid: true
        )
    }

    public static func fajrBeforeSunriseDefault(minutes: Int = 30) -> PrayerCustomRule {
        PrayerCustomRule(
            mode: .beforeSunrise,
            minutesBeforeSunrise: minutes,
            clampToEarliestValid: true
        )
    }

    public func shortSummary(isDaylightSavingTime: Bool) -> String {
        switch mode {
        case .standard:
            return "Official"
        case .seasonalFixed:
            let h = isDaylightSavingTime ? summerHour : winterHour
            let m = isDaylightSavingTime ? summerMinute : winterMinute
            let season = isDaylightSavingTime ? "Summer" : "Winter"
            return String(format: "%@ %02d:%02d", season, h, m)
        case .beforeSunrise:
            return "-\(minutesBeforeSunrise)m before Sunrise"
        case .offsetMinutes:
            return offsetMinutes >= 0 ? "+\(offsetMinutes)m" : "\(offsetMinutes)m"
        }
    }
}

/// Built-in rule presets for quick one-click configuration.
public enum PrayerCustomRulePreset: String, CaseIterable, Sendable {
    case standardOfficial
    case bosnianJamaat

    public var displayName: String {
        switch self {
        case .standardOfficial: return "Standard Vaktija (All Official)"
        case .bosnianJamaat: return "Jamaat Preset (Dhuhr 13:30/12:30, Fajr -30m)"
        }
    }

    public func rules() -> [PrayerName: PrayerCustomRule] {
        switch self {
        case .standardOfficial:
            return [:]
        case .bosnianJamaat:
            return [
                .fajr: .fajrBeforeSunriseDefault(minutes: 30),
                .dhuhr: .bosnianDhuhrDefault()
            ]
        }
    }
}

// MARK: - Dhikr Languages & Display Modes

public enum DhikrLanguage: String, CaseIterable, Codable, Hashable, Sendable {
    case followApp
    case english
    case bosnian
    case german
    case slovenian
    case macedonian
    case albanian
    case turkish
    case french
    case urdu
    case indonesian
    case arabicOnly

    public var displayName: String {
        switch self {
        case .followApp: return "Match app language"
        case .english: return "English"
        case .bosnian: return "Bosnian (Bosanski)"
        case .german: return "German (Deutsch)"
        case .slovenian: return "Slovenian (Slovenščina)"
        case .macedonian: return "Macedonian (Македонски)"
        case .albanian: return "Albanian (Shqip)"
        case .turkish: return "Turkish (Türkçe)"
        case .french: return "French (Français)"
        case .urdu: return "Urdu (اردو)"
        case .indonesian: return "Indonesian (Bahasa)"
        case .arabicOnly: return "Arabic Only"
        }
    }

    /// Maps an active 2-letter Sukun app language code to its corresponding Dhikr language.
    /// Arabic app UI maps directly to `.arabicOnly` so no redundant Latin transliteration is rendered.
    public static func fromAppLanguageCode(_ code: String) -> DhikrLanguage {
        switch AppLanguages.resolve(code) {
        case "bs": return .bosnian
        case "de": return .german
        case "sl": return .slovenian
        case "mk": return .macedonian
        case "sq": return .albanian
        case "tr": return .turkish
        case "fr": return .french
        case "ur": return .urdu
        case "ar": return .arabicOnly
        default: return .english
        }
    }
}

public enum DhikrRotationMode: String, CaseIterable, Codable, Sendable {
    case rotatePerBreak
    case matchBreathing

    public var displayName: String {
        switch self {
        case .rotatePerBreak: return "Rotate each stretch break"
        case .matchBreathing: return "Prioritize breath-paced Dhikr"
        }
    }
}

// MARK: - Prayer Preferences (Persisted inside ErgonomicPreferences)

public struct PrayerPreferences: Codable, Equatable, Sendable {
    public var isEnabled: Bool = false
    public var source: PrayerScheduleSource = .vaktijaBA
    public var vaktijaLocationID: Int = 77
    public var vaktijaLocationName: String = "Sarajevo"
    public var vaktijaEULocationID: Int = 288
    public var vaktijaEULocationSlug: String = "wien"
    public var vaktijaEULocationName: String = "Wien"
    public var vaktijaEUCountryCode: String = "AT"
    public var vaktijaEUAPIKey: String = ""
    public var cityName: String = "Sarajevo"
    public var countryName: String = "Bosnia and Herzegovina"
    public var latitude: Double = 43.8563
    public var longitude: Double = 18.4131
    public var timeZoneIdentifier: String = "Europe/Sarajevo"
    public var calculationMethod: PrayerCalculationMethod = .turkeyDiyanet
    public var asrSchool: AsrJuristicSchool = .standard
    public var highLatitudeRule: HighLatitudeRule = .twilightAngle

    /// Minutes before a prayer's effective time to display a soft pre-prayer reminder.
    public var prePrayerReminderMinutes: Int = 10
    /// Enables context-aware adaptive timing (waits for typing lull and respects calls/meetings).
    public var smartAdaptiveNotifications: Bool = true
    /// Suppresses audible prayer chimes during active calls/Focus unless the prayer window is closing soon.
    public var quietDuringMeetingsUntilUrgent: Bool = true
    /// Minutes remaining before the current prayer window closes when an urgent reminder triggers.
    public var urgentWindowEndingMinutes: Int = 15
    /// Plays synthesized serene chime for prayer alerts.
    public var playPrayerChime: Bool = true
    /// Temporarily defers stretch nudges when a prayer begins within this many minutes.
    public var deferStretchMinutesBeforePrayer: Int = 5

    /// Per-prayer custom scheduling overrides keyed by `PrayerName.rawValue`.
    public var customRulesByRawKey: [String: PrayerCustomRule] = [:]

    /// Optional Dhikr display inside the Tier-2 full-screen stretch overlay.
    public var showDhikrInStretchOverlay: Bool = false
    public var dhikrLanguage: DhikrLanguage = .followApp
    public var dhikrRotationMode: DhikrRotationMode = .rotatePerBreak

    public init() {}

    public func customRule(for prayer: PrayerName) -> PrayerCustomRule {
        customRulesByRawKey[prayer.rawValue] ?? .standard
    }

    public mutating func setCustomRule(_ rule: PrayerCustomRule, for prayer: PrayerName) {
        if rule.mode == .standard {
            customRulesByRawKey.removeValue(forKey: prayer.rawValue)
        } else {
            customRulesByRawKey[prayer.rawValue] = rule
        }
    }

    public mutating func applyPreset(_ preset: PrayerCustomRulePreset) {
        customRulesByRawKey.removeAll()
        for (prayer, rule) in preset.rules() {
            setCustomRule(rule, for: prayer)
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let defaults = PrayerPreferences()
        isEnabled = try container.decodeIfPresent(Bool.self, forKey: .isEnabled) ?? defaults.isEnabled
        source = try container.decodeIfPresent(PrayerScheduleSource.self, forKey: .source) ?? defaults.source
        vaktijaLocationID = try container.decodeIfPresent(Int.self, forKey: .vaktijaLocationID) ?? defaults.vaktijaLocationID
        vaktijaLocationName = try container.decodeIfPresent(String.self, forKey: .vaktijaLocationName) ?? defaults.vaktijaLocationName
        vaktijaEULocationID = try container.decodeIfPresent(Int.self, forKey: .vaktijaEULocationID) ?? defaults.vaktijaEULocationID
        vaktijaEULocationSlug = try container.decodeIfPresent(String.self, forKey: .vaktijaEULocationSlug) ?? defaults.vaktijaEULocationSlug
        vaktijaEULocationName = try container.decodeIfPresent(String.self, forKey: .vaktijaEULocationName) ?? defaults.vaktijaEULocationName
        vaktijaEUCountryCode = try container.decodeIfPresent(String.self, forKey: .vaktijaEUCountryCode) ?? defaults.vaktijaEUCountryCode
        vaktijaEUAPIKey = try container.decodeIfPresent(String.self, forKey: .vaktijaEUAPIKey) ?? defaults.vaktijaEUAPIKey
        cityName = try container.decodeIfPresent(String.self, forKey: .cityName) ?? defaults.cityName
        countryName = try container.decodeIfPresent(String.self, forKey: .countryName) ?? defaults.countryName
        latitude = try container.decodeIfPresent(Double.self, forKey: .latitude) ?? defaults.latitude
        longitude = try container.decodeIfPresent(Double.self, forKey: .longitude) ?? defaults.longitude
        timeZoneIdentifier = try container.decodeIfPresent(String.self, forKey: .timeZoneIdentifier) ?? defaults.timeZoneIdentifier
        calculationMethod = try container.decodeIfPresent(PrayerCalculationMethod.self, forKey: .calculationMethod) ?? defaults.calculationMethod
        asrSchool = try container.decodeIfPresent(AsrJuristicSchool.self, forKey: .asrSchool) ?? defaults.asrSchool
        highLatitudeRule = try container.decodeIfPresent(HighLatitudeRule.self, forKey: .highLatitudeRule) ?? defaults.highLatitudeRule
        prePrayerReminderMinutes = try container.decodeIfPresent(Int.self, forKey: .prePrayerReminderMinutes) ?? defaults.prePrayerReminderMinutes
        smartAdaptiveNotifications = try container.decodeIfPresent(Bool.self, forKey: .smartAdaptiveNotifications) ?? defaults.smartAdaptiveNotifications
        quietDuringMeetingsUntilUrgent = try container.decodeIfPresent(Bool.self, forKey: .quietDuringMeetingsUntilUrgent) ?? defaults.quietDuringMeetingsUntilUrgent
        urgentWindowEndingMinutes = try container.decodeIfPresent(Int.self, forKey: .urgentWindowEndingMinutes) ?? defaults.urgentWindowEndingMinutes
        playPrayerChime = try container.decodeIfPresent(Bool.self, forKey: .playPrayerChime) ?? defaults.playPrayerChime
        deferStretchMinutesBeforePrayer = try container.decodeIfPresent(Int.self, forKey: .deferStretchMinutesBeforePrayer) ?? defaults.deferStretchMinutesBeforePrayer
        customRulesByRawKey = try container.decodeIfPresent([String: PrayerCustomRule].self, forKey: .customRulesByRawKey) ?? defaults.customRulesByRawKey
        showDhikrInStretchOverlay = try container.decodeIfPresent(Bool.self, forKey: .showDhikrInStretchOverlay) ?? defaults.showDhikrInStretchOverlay
        dhikrLanguage = try container.decodeIfPresent(DhikrLanguage.self, forKey: .dhikrLanguage) ?? defaults.dhikrLanguage
        dhikrRotationMode = try container.decodeIfPresent(DhikrRotationMode.self, forKey: .dhikrRotationMode) ?? defaults.dhikrRotationMode
    }

    // MARK: - Single Source of Truth Helpers

    /// Single source of truth for the active city label across all schedule sources.
    public var activeLocationLabel: String {
        switch source {
        case .vaktijaBA:
            return vaktijaLocationName
        case .vaktijaEU:
            return vaktijaEULocationName
        case .alAdhan, .offlineAstronomical:
            return cityName
        }
    }

    /// Single source of truth for the resolved local `TimeZone` across fetching, scheduling, and UI formatting.
    public var effectiveTimeZone: TimeZone {
        switch source {
        case .vaktijaBA:
            return TimeZone(identifier: "Europe/Sarajevo") ?? .current
        case .vaktijaEU:
            let countryCode = vaktijaEUCountryCode.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
            // Avoid accidentally pinning non-BA European cities to the default Sarajevo timezone.
            if !countryCode.isEmpty && (timeZoneIdentifier.isEmpty || (timeZoneIdentifier == "Europe/Sarajevo" && countryCode != "BA")) {
                return TimeZone(identifier: Self.defaultTimeZoneIdentifier(forEUCountryCode: countryCode)) ?? .current
            }
            return TimeZone(identifier: timeZoneIdentifier)
                ?? TimeZone(identifier: Self.defaultTimeZoneIdentifier(forEUCountryCode: countryCode))
                ?? .current
        case .alAdhan, .offlineAstronomical:
            return TimeZone(identifier: timeZoneIdentifier) ?? .current
        }
    }

    /// Repairs drifted Vaktija.ba location IDs from older installs and syncs offline BiH coordinates.
    public func repairedVaktijaSelection() -> PrayerPreferences {
        var copy = self
        guard copy.source == .vaktijaBA else { return copy }
        let canonicalID = VaktijaBAProvider.canonicalLocationID(copy.vaktijaLocationID, name: copy.vaktijaLocationName)
        copy.vaktijaLocationID = canonicalID
        if let canonical = VaktijaBAProvider.fallbackLocations.first(where: { $0.id == canonicalID }) {
            copy.vaktijaLocationName = canonical.name
            if let coords = BiHLocationCatalog.coordinates(for: canonical.name) {
                copy.latitude = coords.latitude
                copy.longitude = coords.longitude
            }
        }
        return copy
    }

    /// Canonical cache key for persisting daily prayer times cleanly per source, city identity, and date.
    ///
    /// Includes normalized city/slug tokens alongside numeric IDs so cache files can never collide
    /// across location index migrations or city changes.
    public func cacheKey(forDateKey dateKey: String) -> String {
        switch source {
        case .vaktijaBA:
            let canonicalID = VaktijaBAProvider.canonicalLocationID(vaktijaLocationID, name: vaktijaLocationName)
            let cityToken = CitySearch.cacheToken(vaktijaLocationName)
            return "vaktija-\(canonicalID)-\(cityToken)-\(dateKey)"
        case .vaktijaEU:
            let cityToken = CitySearch.cacheToken(
                vaktijaEULocationName.isEmpty ? vaktijaEULocationSlug : vaktijaEULocationName
            )
            return "vaktija-eu-\(vaktijaEULocationID)-\(cityToken)-\(dateKey)"
        case .alAdhan:
            let lat = String(format: "%.2f", latitude)
            let lon = String(format: "%.2f", longitude)
            return "aladhan-\(lat)-\(lon)-\(calculationMethod.rawValue)-\(asrSchool.rawValue)-\(highLatitudeRule.rawValue)-\(dateKey)"
        case .offlineAstronomical:
            let lat = String(format: "%.2f", latitude)
            let lon = String(format: "%.2f", longitude)
            return "offline-\(lat)-\(lon)-\(calculationMethod.rawValue)-\(asrSchool.rawValue)-\(highLatitudeRule.rawValue)-\(dateKey)"
        }
    }

    /// Validates that a cached `RawDailyPrayerTimes` entry truly belongs to this source, date, and city.
    public func acceptsCached(_ entry: RawDailyPrayerTimes, dateKey: String) -> Bool {
        guard entry.source == source, entry.dateKey == dateKey else {
            return false
        }
        switch source {
        case .vaktijaBA, .vaktijaEU:
            let expected = CitySearch.normalize(activeLocationLabel)
            let actual = CitySearch.normalize(entry.locationLabel)
            guard !expected.isEmpty, !actual.isEmpty else { return true }
            return actual == expected || CitySearch.matches(entry.locationLabel, normalizedQuery: expected)
        case .alAdhan, .offlineAstronomical:
            return true
        }
    }

    /// Maps ISO-3166-1 alpha-2 European country codes to their primary IANA time zone identifier.
    public static func defaultTimeZoneIdentifier(forEUCountryCode code: String) -> String {
        switch code.uppercased() {
        case "AT": return "Europe/Vienna"
        case "DE": return "Europe/Berlin"
        case "CH": return "Europe/Zurich"
        case "FR": return "Europe/Paris"
        case "NL": return "Europe/Amsterdam"
        case "BE": return "Europe/Brussels"
        case "LU": return "Europe/Luxembourg"
        case "SE": return "Europe/Stockholm"
        case "DK": return "Europe/Copenhagen"
        case "NO": return "Europe/Oslo"
        case "FI": return "Europe/Helsinki"
        case "GB", "UK": return "Europe/London"
        case "IE": return "Europe/Dublin"
        case "PT": return "Europe/Lisbon"
        case "IT": return "Europe/Rome"
        case "ES": return "Europe/Madrid"
        case "PL": return "Europe/Warsaw"
        case "CZ": return "Europe/Prague"
        case "HU": return "Europe/Budapest"
        case "SK": return "Europe/Bratislava"
        case "SI": return "Europe/Ljubljana"
        case "HR": return "Europe/Zagreb"
        case "BA": return "Europe/Sarajevo"
        case "RS", "XK": return "Europe/Belgrade"
        case "ME": return "Europe/Podgorica"
        case "MK": return "Europe/Skopje"
        case "AL": return "Europe/Tirane"
        case "GR": return "Europe/Athens"
        case "RO": return "Europe/Bucharest"
        case "BG": return "Europe/Sofia"
        case "LI": return "Europe/Vaduz"
        case "MT": return "Europe/Malta"
        default: return TimeZone.current.identifier
        }
    }
}

// MARK: - Schedule & Location Models

public struct VaktijaLocation: Identifiable, Codable, Equatable, Hashable, Sendable {
    public let id: Int
    public let name: String

    public init(id: Int, name: String) {
        self.id = id
        self.name = name
    }
}

public struct VaktijaEULocation: Identifiable, Codable, Equatable, Hashable, Sendable {
    public let id: Int
    public let name: String
    public let slug: String
    public let latitude: Double
    public let longitude: Double
    public let countryCode: String
    public let countryName: String

    public init(
        id: Int,
        name: String,
        slug: String,
        latitude: Double,
        longitude: Double,
        countryCode: String,
        countryName: String
    ) {
        self.id = id
        self.name = name
        self.slug = slug
        self.latitude = latitude
        self.longitude = longitude
        self.countryCode = countryCode
        self.countryName = countryName
    }

    public var displayCountryName: String {
        let trimmed = countryName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return countryCode }
        let lower = trimmed.lowercased()
        if lower == "bosnia" { return "Bosnia & Herzegovina" }
        if lower == "republic of kosovo" { return "Kosovo" }
        return trimmed.prefix(1).uppercased() + trimmed.dropFirst()
    }

    public var displayLabel: String {
        countryCode.isEmpty ? name : "\(name), \(countryCode)"
    }
}

public struct GeocodedCityResult: Identifiable, Codable, Equatable, Hashable, Sendable {
    public let id: String
    public let name: String
    public let country: String
    public let latitude: Double
    public let longitude: Double
    public let timeZoneIdentifier: String?

    public init(
        id: String,
        name: String,
        country: String,
        latitude: Double,
        longitude: Double,
        timeZoneIdentifier: String? = nil
    ) {
        self.id = id
        self.name = name
        self.country = country
        self.latitude = latitude
        self.longitude = longitude
        self.timeZoneIdentifier = timeZoneIdentifier
    }

    public var displayLabel: String {
        country.isEmpty ? name : "\(name), \(country)"
    }
}

/// Raw astronomical or official prayer times for a single calendar date before custom rules are applied.
public struct RawDailyPrayerTimes: Codable, Equatable, Sendable {
    public let dateKey: String
    public let locationLabel: String
    public let source: PrayerScheduleSource
    public let fajr: Date
    public let sunrise: Date
    public let dhuhr: Date
    public let asr: Date
    public let maghrib: Date
    public let isha: Date

    public init(
        dateKey: String,
        locationLabel: String,
        source: PrayerScheduleSource,
        fajr: Date,
        sunrise: Date,
        dhuhr: Date,
        asr: Date,
        maghrib: Date,
        isha: Date
    ) {
        self.dateKey = dateKey
        self.locationLabel = locationLabel
        self.source = source
        self.fajr = fajr
        self.sunrise = sunrise
        self.dhuhr = dhuhr
        self.asr = asr
        self.maghrib = maghrib
        self.isha = isha
    }

    public func time(for prayer: PrayerName) -> Date {
        switch prayer {
        case .fajr: return fajr
        case .sunrise: return sunrise
        case .dhuhr: return dhuhr
        case .asr: return asr
        case .maghrib: return maghrib
        case .isha: return isha
        }
    }
}

/// A resolved prayer slot with official start, custom effective reminder time, and valid prayer window end.
public struct ResolvedPrayerEntry: Identifiable, Equatable, Sendable {
    public var id: PrayerName { prayer }
    public let prayer: PrayerName
    public let officialStart: Date
    public let effectiveTime: Date
    public let windowEnd: Date
    public let ruleApplied: PrayerCustomRule
    public let wasClampedToValidWindow: Bool
    public let isDaylightSavingTime: Bool

    public init(
        prayer: PrayerName,
        officialStart: Date,
        effectiveTime: Date,
        windowEnd: Date,
        ruleApplied: PrayerCustomRule,
        wasClampedToValidWindow: Bool,
        isDaylightSavingTime: Bool
    ) {
        self.prayer = prayer
        self.officialStart = officialStart
        self.effectiveTime = effectiveTime
        self.windowEnd = windowEnd
        self.ruleApplied = ruleApplied
        self.wasClampedToValidWindow = wasClampedToValidWindow
        self.isDaylightSavingTime = isDaylightSavingTime
    }

    public var isCustomized: Bool {
        ruleApplied.mode != .standard
    }

    /// Fraction (`0.0...1.0`) of the official prayer window (`officialStart...windowEnd`) elapsed at `now`.
    public func windowElapsedProgress(at now: Date) -> Double {
        let total = windowEnd.timeIntervalSince(officialStart)
        guard total > 0 else { return 0 }
        let elapsed = now.timeIntervalSince(officialStart)
        return min(1.0, max(0.0, elapsed / total))
    }
}

/// Complete resolved schedule for one calendar day.
public struct DailyPrayerSchedule: Equatable, Sendable {
    public let dateKey: String
    public let locationLabel: String
    public let source: PrayerScheduleSource
    public let entries: [ResolvedPrayerEntry]

    public init(
        dateKey: String,
        locationLabel: String,
        source: PrayerScheduleSource,
        entries: [ResolvedPrayerEntry]
    ) {
        self.dateKey = dateKey
        self.locationLabel = locationLabel
        self.source = source
        self.entries = entries
    }

    public func entry(for prayer: PrayerName) -> ResolvedPrayerEntry? {
        entries.first { $0.prayer == prayer }
    }

    public var obligatoryEntries: [ResolvedPrayerEntry] {
        entries.filter { $0.prayer.isObligatoryPrayer }
    }
}

/// Live snapshot summarizing current prayer window, next upcoming prayer, and countdowns.
public struct PrayerStatusSnapshot: Equatable, Sendable {
    public let currentWindow: ResolvedPrayerEntry?
    public let nextPrayer: ResolvedPrayerEntry?
    public let timeUntilNextPrayer: TimeInterval?
    public let timeRemainingInCurrentWindow: TimeInterval?
    public let currentWindowProgress: Double
    public let completedPrayersToday: Set<PrayerName>
    public let locationLabel: String
    public let source: PrayerScheduleSource

    public init(
        currentWindow: ResolvedPrayerEntry? = nil,
        nextPrayer: ResolvedPrayerEntry? = nil,
        timeUntilNextPrayer: TimeInterval? = nil,
        timeRemainingInCurrentWindow: TimeInterval? = nil,
        currentWindowProgress: Double = 0,
        completedPrayersToday: Set<PrayerName> = [],
        locationLabel: String = "",
        source: PrayerScheduleSource = .vaktijaBA
    ) {
        self.currentWindow = currentWindow
        self.nextPrayer = nextPrayer
        self.timeUntilNextPrayer = timeUntilNextPrayer
        self.timeRemainingInCurrentWindow = timeRemainingInCurrentWindow
        self.currentWindowProgress = currentWindowProgress
        self.completedPrayersToday = completedPrayersToday
        self.locationLabel = locationLabel
        self.source = source
    }

    public static let empty = PrayerStatusSnapshot()

    /// True when Prayer First is enabled and an uncompleted obligatory prayer is either
    /// currently in its active window or imminent within the user's pre-prayer alert window.
    public func isPrayerReadyForStatusIcon(preferences: PrayerPreferences) -> Bool {
        guard preferences.isEnabled else { return false }
        if let active = currentWindow,
           active.prayer.isObligatoryPrayer,
           !completedPrayersToday.contains(active.prayer) {
            return true
        }
        if let upcoming = nextPrayer,
           upcoming.prayer.isObligatoryPrayer,
           !completedPrayersToday.contains(upcoming.prayer),
           let until = timeUntilNextPrayer,
           until >= 0,
           until <= TimeInterval(max(1, preferences.prePrayerReminderMinutes) * 60) {
            return true
        }
        return false
    }
}

// MARK: - Prayer Notification Types

public enum PrayerAlertKind: String, Codable, Sendable {
    case prePrayer
    case prayerEntered
    case windowClosingUrgent

    public var titlePrefix: String {
        switch self {
        case .prePrayer: return "Approaching"
        case .prayerEntered: return "Time for"
        case .windowClosingUrgent: return "Closing Soon"
        }
    }
}

public struct PrayerNotificationEvent: Equatable, Sendable {
    public let prayer: PrayerName
    public let alertKind: PrayerAlertKind
    public let entry: ResolvedPrayerEntry
    public let headline: String
    public let detail: String
    public let shouldPlaySound: Bool
    public let isQuietMeetingDelivery: Bool

    public init(
        prayer: PrayerName,
        alertKind: PrayerAlertKind,
        entry: ResolvedPrayerEntry,
        headline: String,
        detail: String,
        shouldPlaySound: Bool,
        isQuietMeetingDelivery: Bool
    ) {
        self.prayer = prayer
        self.alertKind = alertKind
        self.entry = entry
        self.headline = headline
        self.detail = detail
        self.shouldPlaySound = shouldPlaySound
        self.isQuietMeetingDelivery = isQuietMeetingDelivery
    }
}
