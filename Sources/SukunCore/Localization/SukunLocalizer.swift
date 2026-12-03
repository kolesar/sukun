import Foundation

// MARK: - App Appearance Theme

/// User-selectable color appearance for Sukun windows (SSOT).
public enum AppTheme: String, CaseIterable, Codable, Hashable, Identifiable, Sendable {
    case system
    case dark
    case light

    public var id: String { rawValue }

    public var localizationKey: String {
        switch self {
        case .system: return "general.followSystem"
        case .dark: return "general.dark"
        case .light: return "general.light"
        }
    }

    public var displayName: String {
        switch self {
        case .system: return "Follow system"
        case .dark: return "Dark"
        case .light: return "Light"
        }
    }
}

// MARK: - Supported App Languages

/// Metadata for a supported interface language.
public struct LanguageInfo: Identifiable, Equatable, Hashable, Sendable {
    public var id: String { code }
    public let code: String
    public let nativeName: String
    public let englishName: String
    public let isRightToLeft: Bool

    public init(code: String, nativeName: String, englishName: String, isRightToLeft: Bool = false) {
        self.code = code
        self.nativeName = nativeName
        self.englishName = englishName
        self.isRightToLeft = isRightToLeft
    }

    public var pickerLabel: String {
        if nativeName.caseInsensitiveCompare(englishName) == .orderedSame {
            return nativeName
        }
        return "\(nativeName) (\(englishName))"
    }
}

/// Single source of truth for all supported Sukun interface languages (SSOT).
public enum AppLanguages {
    public static let systemCode = "system"
    public static let defaultCode = "en"

    public static let all: [LanguageInfo] = [
        LanguageInfo(code: "en", nativeName: "English", englishName: "English", isRightToLeft: false),
        LanguageInfo(code: "bs", nativeName: "Bosanski", englishName: "Bosnian", isRightToLeft: false),
        LanguageInfo(code: "de", nativeName: "Deutsch", englishName: "German", isRightToLeft: false),
        LanguageInfo(code: "sl", nativeName: "Slovenščina", englishName: "Slovenian", isRightToLeft: false),
        LanguageInfo(code: "mk", nativeName: "Македонски", englishName: "Macedonian", isRightToLeft: false),
        LanguageInfo(code: "sq", nativeName: "Shqip", englishName: "Albanian", isRightToLeft: false),
        LanguageInfo(code: "ar", nativeName: "العربية", englishName: "Arabic", isRightToLeft: true),
        LanguageInfo(code: "ur", nativeName: "اردو", englishName: "Urdu", isRightToLeft: true),
        LanguageInfo(code: "tr", nativeName: "Türkçe", englishName: "Turkish", isRightToLeft: false),
        LanguageInfo(code: "fr", nativeName: "Français", englishName: "French", isRightToLeft: false)
    ]

    public static var supportedCodes: [String] {
        all.map(\.code)
    }

    /// Maps an OS locale tag (e.g. `"bs-BA"`, `"hr_HR"`, `"de-AT"`, `"ar-SA"`) or preference code
    /// into a supported 2-letter Sukun catalog code.
    public static func resolve(_ rawCode: String?, preferredLanguages: [String] = Locale.preferredLanguages) -> String {
        let trimmed = (rawCode ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if trimmed.isEmpty || trimmed == systemCode {
            for tag in preferredLanguages {
                if let matched = matchLanguageTag(tag) {
                    return matched
                }
            }
            return defaultCode
        }
        return matchLanguageTag(trimmed) ?? defaultCode
    }

    public static func info(for code: String) -> LanguageInfo {
        let resolved = resolve(code)
        return all.first { $0.code == resolved } ?? all[0]
    }

    public static func isRightToLeft(_ code: String) -> Bool {
        info(for: code).isRightToLeft
    }

    private static func matchLanguageTag(_ rawTag: String) -> String? {
        let normalized = rawTag.replacingOccurrences(of: "_", with: "-").lowercased()
        let primary = normalized.split(separator: "-").first.map(String.init) ?? normalized
        if supportedCodes.contains(primary) {
            return primary
        }
        if primary == "hr" || primary == "sr" || primary == "cnr" {
            return "bs"
        }
        return nil
    }
}

// MARK: - Runtime Localizer

/// Thread-safe, bundle-backed JSON localization store with optional community locale overrides
/// (`~/Library/Application Support/Sukun/locales/strings.<code>.json`) and deterministic English fallback.
public final class SukunLocalizer: @unchecked Sendable {
    public static let shared = SukunLocalizer()

    /// Default per-user community locale override directory on macOS.
    public static var defaultUserCatalogDirectory: URL {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support", isDirectory: true)
        return appSupport
            .appendingPathComponent("Sukun", isDirectory: true)
            .appendingPathComponent("locales", isDirectory: true)
    }

    private let lock = NSLock()
    private let bundle: Bundle
    public let userCatalogDirectory: URL?
    private var catalogs: [String: [String: String]] = [:]
    private var activeCode: String = AppLanguages.defaultCode

    public init(
        bundle: Bundle? = nil,
        userCatalogDirectory: URL? = SukunLocalizer.defaultUserCatalogDirectory
    ) {
        let resolvedBundle = bundle ?? Self.resolveResourceBundle()
        self.bundle = resolvedBundle
        self.userCatalogDirectory = userCatalogDirectory
        self.catalogs[AppLanguages.defaultCode] = Self.loadCatalog(
            code: AppLanguages.defaultCode,
            bundle: resolvedBundle,
            userCatalogDirectory: userCatalogDirectory
        )
    }

    /// Locates `Sukun_SukunCore.bundle` safely across standalone macOS `.app` bundles,
    /// Xcode builds, SwiftPM CLI builds, and unit tests without tripping SwiftPM's hardcoded
    /// build-path `fatalError` in `Bundle.module`.
    public static func resolveResourceBundle(
        mainBundleURL: URL = Bundle.main.bundleURL,
        mainResourceURL: URL? = Bundle.main.resourceURL,
        fallbackToModule: Bool = true
    ) -> Bundle {
        let bundleFilename = "Sukun_SukunCore.bundle"
        var candidates: [URL] = []

        if let mainResourceURL {
            candidates.append(mainResourceURL.appendingPathComponent(bundleFilename))
        }
        candidates.append(
            mainBundleURL
                .appendingPathComponent("Contents", isDirectory: true)
                .appendingPathComponent("Resources", isDirectory: true)
                .appendingPathComponent(bundleFilename)
        )
        candidates.append(mainBundleURL.appendingPathComponent(bundleFilename))

        if fallbackToModule {
            let classBundle = Bundle(for: SukunLocalizer.self)
            if let classResourceURL = classBundle.resourceURL {
                candidates.append(classResourceURL.appendingPathComponent(bundleFilename))
            }
            // SwiftPM CLI places resource bundles as siblings next to the test bundle / executable.
            candidates.append(
                classBundle.bundleURL
                    .deletingLastPathComponent()
                    .appendingPathComponent(bundleFilename)
            )
        }

        for candidate in candidates {
            if FileManager.default.fileExists(atPath: candidate.path),
               let resolved = Bundle(url: candidate) {
                return resolved
            }
        }

        return fallbackToModule ? .module : .main
    }

    public var currentLanguageCode: String {
        lock.lock()
        defer { lock.unlock() }
        return activeCode
    }

    public var currentLanguageInfo: LanguageInfo {
        AppLanguages.info(for: currentLanguageCode)
    }

    public var isRightToLeft: Bool {
        currentLanguageInfo.isRightToLeft
    }

    /// Applies a stored preference (`"system"` or a 2-letter language code) and returns the resolved active code.
    @discardableResult
    public func apply(preferenceCode: String, preferredLanguages: [String] = Locale.preferredLanguages) -> String {
        let resolved = AppLanguages.resolve(preferenceCode, preferredLanguages: preferredLanguages)
        lock.lock()
        defer { lock.unlock() }
        if catalogs[resolved] == nil {
            catalogs[resolved] = Self.loadCatalog(
                code: resolved,
                bundle: bundle,
                userCatalogDirectory: userCatalogDirectory
            )
        }
        activeCode = resolved
        return resolved
    }

    /// Clears cached catalogs and reloads English + active language from bundle and user override directory.
    public func reloadCatalogs() {
        lock.lock()
        defer { lock.unlock() }
        catalogs.removeAll(keepingCapacity: true)
        catalogs[AppLanguages.defaultCode] = Self.loadCatalog(
            code: AppLanguages.defaultCode,
            bundle: bundle,
            userCatalogDirectory: userCatalogDirectory
        )
        if activeCode != AppLanguages.defaultCode {
            catalogs[activeCode] = Self.loadCatalog(
                code: activeCode,
                bundle: bundle,
                userCatalogDirectory: userCatalogDirectory
            )
        }
    }

    /// Loads and returns the raw dictionary for a specific language code (useful for QA parity tests).
    public func catalog(for languageCode: String) -> [String: String] {
        let resolved = AppLanguages.resolve(languageCode)
        lock.lock()
        defer { lock.unlock() }
        if let existing = catalogs[resolved] {
            return existing
        }
        let loaded = Self.loadCatalog(
            code: resolved,
            bundle: bundle,
            userCatalogDirectory: userCatalogDirectory
        )
        catalogs[resolved] = loaded
        return loaded
    }

    /// Looks up a localized string with fallback chain: active language -> English -> explicit fallback -> key.
    public func string(_ key: String, fallback: String? = nil) -> String {
        lock.lock()
        let code = activeCode
        let activeCatalog = catalogs[code]
        let englishCatalog = catalogs[AppLanguages.defaultCode]
        lock.unlock()

        if let value = activeCatalog?[key], !value.isEmpty {
            return value
        }
        if let value = englishCatalog?[key], !value.isEmpty {
            return value
        }
        return fallback ?? key
    }

    /// Formats a localized template supporting `{0}`, `{1}`, ... and `{n:00}` zero-padded integer tokens.
    public func format(_ key: String, _ args: [Any], fallback: String? = nil) -> String {
        let template = string(key, fallback: fallback)
        return Self.interpolate(template: template, args: args)
    }

    /// Pure deterministic placeholder interpolation (`{0}`, `{1}`, `{1:00}`).
    public static func interpolate(template: String, args: [Any]) -> String {
        guard !args.isEmpty, template.contains("{") else { return template }
        var output = template
        for (index, arg) in args.enumerated() {
            let zeroPadToken = "{\(index):00}"
            if output.contains(zeroPadToken) {
                let formatted: String
                if let intVal = arg as? Int {
                    formatted = String(format: "%02d", intVal)
                } else {
                    formatted = String(describing: arg)
                }
                output = output.replacingOccurrences(of: zeroPadToken, with: formatted)
            }
            let plainToken = "{\(index)}"
            if output.contains(plainToken) {
                output = output.replacingOccurrences(of: plainToken, with: String(describing: arg))
            }
        }
        return output
    }

    // MARK: - Private Bundle & Override Loader

    private static func loadCatalog(
        code: String,
        bundle: Bundle,
        userCatalogDirectory: URL?
    ) -> [String: String] {
        var merged = loadBundledCatalog(code: code, bundle: bundle)

        // Layer optional community/user override file `strings.<code>.json` if present and valid JSON.
        // Malformed files or empty values are safely ignored so the UI never breaks.
        if let userCatalogDirectory {
            let overrideURL = userCatalogDirectory.appendingPathComponent("strings.\(code).json")
            if FileManager.default.fileExists(atPath: overrideURL.path),
               let data = try? Data(contentsOf: overrideURL),
               let overrides = try? JSONDecoder().decode([String: String].self, from: data) {
                for (key, value) in overrides where !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    merged[key] = value
                }
            }
        }

        return merged
    }

    private static func loadBundledCatalog(code: String, bundle: Bundle) -> [String: String] {
        let filename = "strings.\(code)"
        let fileWithExt = "\(filename).json"
        let bundleRoot = bundle.bundleURL
        let candidateURLs: [URL?] = [
            bundle.url(forResource: filename, withExtension: "json", subdirectory: "Resources/Localization"),
            bundle.url(forResource: filename, withExtension: "json", subdirectory: "Localization"),
            bundle.url(forResource: filename, withExtension: "json"),
            bundleRoot.appendingPathComponent("Resources/Localization/\(fileWithExt)"),
            bundleRoot.appendingPathComponent("Contents/Resources/Resources/Localization/\(fileWithExt)"),
            bundleRoot.appendingPathComponent("Contents/Resources/Localization/\(fileWithExt)"),
            bundleRoot.appendingPathComponent("Localization/\(fileWithExt)")
        ]
        for candidate in candidateURLs {
            if let url = candidate,
               let data = try? Data(contentsOf: url),
               let decoded = try? JSONDecoder().decode([String: String].self, from: data) {
                return decoded
            }
        }
        return [:]
    }
}

// MARK: - Concise Facade

/// Lightweight global accessor delegating to `SukunLocalizer.shared`.
public enum Loc {
    public static var currentCode: String {
        SukunLocalizer.shared.currentLanguageCode
    }

    public static var isRTL: Bool {
        SukunLocalizer.shared.isRightToLeft
    }

    @discardableResult
    public static func setLanguage(_ preferenceCode: String) -> String {
        SukunLocalizer.shared.apply(preferenceCode: preferenceCode)
    }

    public static func t(_ key: String, fallback: String? = nil) -> String {
        SukunLocalizer.shared.string(key, fallback: fallback)
    }

    public static func f(_ key: String, _ args: Any..., fallback: String? = nil) -> String {
        SukunLocalizer.shared.format(key, args, fallback: fallback)
    }
}

// MARK: - Domain Content Localization (SSOT)

/// Maps SukunCore domain models & enums to their localized labels with English fallback.
public enum ContentText {
    public static func exerciseName(_ exercise: Exercise) -> String {
        Loc.t("exercise.\(exercise.id).name", fallback: exercise.name)
    }

    public static func exerciseInstructions(_ exercise: Exercise) -> String {
        Loc.t("exercise.\(exercise.id).instructions", fallback: exercise.instructions)
    }

    public static func exerciseSafety(_ exercise: Exercise) -> String {
        Loc.t("exercise.\(exercise.id).safety", fallback: exercise.safetyCue)
    }

    public static func phaseHeadline(exerciseID: String, phase: ExercisePhase) -> String {
        Loc.t("exercise.\(exerciseID).phase.\(phase.id).headline", fallback: phase.headline)
    }

    public static func phaseCue(exerciseID: String, phase: ExercisePhase) -> String {
        Loc.t("exercise.\(exerciseID).phase.\(phase.id).cue", fallback: phase.cue)
    }

    public static func healthFactText(_ fact: HealthFact) -> String {
        Loc.t("fact.\(fact.id).text", fallback: fact.text)
    }

    public static func bodyRegion(_ region: BodyRegion) -> String {
        Loc.t("region.\(region.rawValue)", fallback: region.displayName)
    }

    public static func breakKind(_ kind: BreakKind) -> String {
        Loc.t("breakKind.\(kind.rawValue)", fallback: kind.title)
    }

    public static func exerciseSide(_ side: ExerciseSide) -> String? {
        switch side {
        case .neutral: return nil
        case .right: return Loc.t("side.right", fallback: "RIGHT SIDE")
        case .left: return Loc.t("side.left", fallback: "LEFT SIDE")
        case .transition: return Loc.t("side.transition", fallback: "SWITCH")
        }
    }

    public static func prayerName(_ prayer: PrayerName) -> String {
        Loc.t("prayer.\(prayer.rawValue)", fallback: prayer.displayName)
    }

    public static func prayerSource(_ source: PrayerScheduleSource, short: Bool = false) -> String {
        let suffix = short ? "Short" : ""
        switch source {
        case .vaktijaBA: return Loc.t("prayerSource.vaktijaBA\(suffix)", fallback: short ? source.shortLabel : source.displayName)
        case .vaktijaEU: return Loc.t("prayerSource.vaktijaEU\(suffix)", fallback: short ? source.shortLabel : source.displayName)
        case .alAdhan: return Loc.t("prayerSource.alAdhan\(suffix)", fallback: short ? source.shortLabel : source.displayName)
        case .offlineAstronomical:
            let key = short ? "prayerSource.offlineShort" : "prayerSource.offlineAstronomical"
            return Loc.t(key, fallback: short ? source.shortLabel : source.displayName)
        }
    }

    public static func prayerMethod(_ method: PrayerCalculationMethod) -> String {
        Loc.t("prayerMethod.\(method.rawValue)", fallback: method.displayName)
    }

    public static func asrSchool(_ school: AsrJuristicSchool) -> String {
        Loc.t("asrSchool.\(school.rawValue)", fallback: school.displayName)
    }

    public static func highLatitude(_ rule: HighLatitudeRule) -> String {
        Loc.t("highLatitude.\(rule.rawValue)", fallback: rule.displayName)
    }

    public static func prayerRuleMode(_ mode: PrayerRuleMode) -> String {
        Loc.t("prayerRule.\(mode.rawValue)", fallback: mode.displayName)
    }

    public static func prayerRuleSummary(_ rule: PrayerCustomRule, isDaylightSavingTime: Bool) -> String {
        switch rule.mode {
        case .standard:
            return Loc.t("prayerRule.officialShort", fallback: "Official")
        case .seasonalFixed:
            let h = isDaylightSavingTime ? rule.summerHour : rule.winterHour
            let m = isDaylightSavingTime ? rule.summerMinute : rule.winterMinute
            let season = isDaylightSavingTime
                ? Loc.t("prayerRule.summer", fallback: "Summer")
                : Loc.t("prayerRule.winter", fallback: "Winter")
            return Loc.f("prayerRule.seasonalShort", season, String(format: "%02d:%02d", h, m), fallback: "\(season) \(String(format: "%02d:%02d", h, m))")
        case .beforeSunrise:
            return Loc.f("prayerRule.beforeSunriseShort", rule.minutesBeforeSunrise, fallback: "-\(rule.minutesBeforeSunrise)m before Sunrise")
        case .offsetMinutes:
            let signed = rule.offsetMinutes >= 0 ? "+\(rule.offsetMinutes)" : "\(rule.offsetMinutes)"
            return Loc.f("prayerRule.offsetShort", signed, fallback: "\(signed)m")
        }
    }

    public static func dhikrLanguage(_ language: DhikrLanguage) -> String {
        if language == .followApp {
            return Loc.t("prayer.dhikrFollowApp", fallback: language.displayName)
        }
        return Loc.t("dhikrLanguage.\(language.rawValue)", fallback: language.displayName)
    }

    public static func dhikrRotation(_ mode: DhikrRotationMode) -> String {
        Loc.t("dhikrRotation.\(mode.rawValue)", fallback: mode.displayName)
    }

    public static func soundTheme(_ theme: SoundTheme) -> String {
        Loc.t("soundTheme.\(theme.rawValue)", fallback: theme.displayName)
    }

    public static func breathCadence(_ cadence: BreathCadence, short: Bool = false) -> String {
        let suffix = short ? "Short" : ""
        return Loc.t("breathCadence.\(cadence.rawValue)\(suffix)", fallback: short ? cadence.shortLabel : cadence.displayName)
    }

    public static func breathStage(_ stage: BreathStage) -> String {
        Loc.t("breathStage.\(stage.rawValue)", fallback: stage.label)
    }

    public static func appTheme(_ theme: AppTheme) -> String {
        Loc.t(theme.localizationKey, fallback: theme.displayName)
    }

    public static func workCategory(_ category: WorkAppCategory) -> String {
        Loc.t("workCategory.\(category.rawValue)", fallback: category.displayName)
    }
}
