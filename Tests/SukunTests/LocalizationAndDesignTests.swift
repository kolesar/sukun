import Foundation
import SukunCore
import Testing

@Suite("Localization, Dhikr Policy, ACSM Pacing & WCAG Contrast")
struct LocalizationAndDesignTests {
    @Test("All 10 localization catalogs load from Bundle.module with key and placeholder parity against English")
    func all10LocalizationCatalogsHaveParity() {
        let localizer = SukunLocalizer()
        let english = localizer.catalog(for: "en")
        #expect(english.count >= 250, "Expected complete English string catalog")

        let placeholderRegex = try! NSRegularExpression(pattern: #"\{\d+(?::00)?\}"#)

        func placeholders(in text: String) -> Set<String> {
            let range = NSRange(text.startIndex..<text.endIndex, in: text)
            let matches = placeholderRegex.matches(in: text, range: range)
            return Set(matches.compactMap { Range($0.range, in: text).map { String(text[$0]) } })
        }

        for lang in AppLanguages.all {
            let catalog = localizer.catalog(for: lang.code)
            #expect(!catalog.isEmpty, "Catalog '\(lang.code)' failed to load")

            // Verify every core UI key in English exists and is non-empty
            for (key, enValue) in english {
                let localized = catalog[key]
                #expect(localized != nil && !(localized?.isEmpty ?? true), "Missing or empty key '\(key)' in '\(lang.code)'")

                if let localized {
                    let enTokens = placeholders(in: enValue)
                    let locTokens = placeholders(in: localized)
                    #expect(enTokens == locTokens, "Placeholder mismatch for '\(key)' in '\(lang.code)': expected \(enTokens), got \(locTokens)")
                }
            }
        }
    }

    @Test("resolveResourceBundle loads standalone .app/Contents/Resources bundles across flat and nested SwiftPM layouts")
    func standaloneAppBundleResourceResolution() throws {
        let fm = FileManager.default
        let tempRoot = fm.temporaryDirectory.appendingPathComponent("SukunBundleTest-\(UUID().uuidString)", isDirectory: true)
        defer { try? fm.removeItem(at: tempRoot) }

        // 1. Flat SwiftPM CLI layout: Fake.app/Contents/Resources/Sukun_SukunCore.bundle/Resources/Localization/strings.en.json
        let flatApp = tempRoot.appendingPathComponent("FlatSukun.app", isDirectory: true)
        let flatResources = flatApp.appendingPathComponent("Contents/Resources", isDirectory: true)
        let flatLocDir = flatResources.appendingPathComponent("Sukun_SukunCore.bundle/Resources/Localization", isDirectory: true)
        try fm.createDirectory(at: flatLocDir, withIntermediateDirectories: true)
        try Data(#"{"test.hello":"Hello Flat"}"#.utf8)
            .write(to: flatLocDir.appendingPathComponent("strings.en.json"))

        let flatBundle = SukunLocalizer.resolveResourceBundle(
            mainBundleURL: flatApp,
            mainResourceURL: flatResources,
            fallbackToModule: false
        )
        let flatLocalizer = SukunLocalizer(bundle: flatBundle)
        #expect(flatLocalizer.string("test.hello") == "Hello Flat")

        // 2. Nested SwiftBuild/Xcode layout: Fake.app/Contents/Resources/Sukun_SukunCore.bundle/Contents/Resources/Resources/Localization/strings.en.json
        let nestedApp = tempRoot.appendingPathComponent("NestedSukun.app", isDirectory: true)
        let nestedResources = nestedApp.appendingPathComponent("Contents/Resources", isDirectory: true)
        let nestedLocDir = nestedResources.appendingPathComponent("Sukun_SukunCore.bundle/Contents/Resources/Resources/Localization", isDirectory: true)
        try fm.createDirectory(at: nestedLocDir, withIntermediateDirectories: true)
        try Data(#"{"test.hello":"Hello Nested"}"#.utf8)
            .write(to: nestedLocDir.appendingPathComponent("strings.en.json"))

        let nestedBundle = SukunLocalizer.resolveResourceBundle(
            mainBundleURL: nestedApp,
            mainResourceURL: nestedResources,
            fallbackToModule: false
        )
        let nestedLocalizer = SukunLocalizer(bundle: nestedBundle)
        #expect(nestedLocalizer.string("test.hello") == "Hello Nested")

        // 3. Deleting temporary test bundles must never poison default resolution via Bundle.allBundles
        try fm.removeItem(at: tempRoot)
        let defaultLocalizer = SukunLocalizer()
        #expect(defaultLocalizer.catalog(for: "en").count >= 250)
    }

    @Test("Language resolution supports RTL metadata and maps hr/sr/cnr locales to Bosnian")
    func languageResolutionAndRTLMetadata() {
        #expect(AppLanguages.all.count == 10)
        #expect(AppLanguages.isRightToLeft("ar") == true)
        #expect(AppLanguages.isRightToLeft("ur") == true)
        #expect(AppLanguages.isRightToLeft("en") == false)
        #expect(AppLanguages.isRightToLeft("bs") == false)

        #expect(AppLanguages.resolve("system", preferredLanguages: ["hr-HR", "en-US"]) == "bs")
        #expect(AppLanguages.resolve("system", preferredLanguages: ["sr-Latn-RS"]) == "bs")
        #expect(AppLanguages.resolve("system", preferredLanguages: ["cnr-ME"]) == "bs")
        #expect(AppLanguages.resolve("system", preferredLanguages: ["de-AT"]) == "de")
        #expect(AppLanguages.resolve("system", preferredLanguages: ["ar-SA"]) == "ar")
        #expect(AppLanguages.resolve("xx-ZZ") == "en")
    }

    @Test("Bosnian catalog contains cultural prayer terms and full ACSM clinical exercise pack")
    func bosnianCatalogQuality() {
        let localizer = SukunLocalizer()
        let bs = localizer.catalog(for: "bs")

        #expect(bs["prayer.fajr"] == "Zora")
        #expect(bs["prayer.dhuhr"] == "Podne")
        #expect(bs["prayer.asr"] == "Ikindija")
        #expect(bs["prayer.maghrib"] == "Akšam")
        #expect(bs["prayer.isha"] == "Jacija")

        // Every exercise has a Bosnian localized name and safety cue
        for ex in ExerciseLibrary.exercises + [ExerciseLibrary.eyeReset] {
            #expect(bs["exercise.\(ex.id).name"] != nil, "Missing Bosnian name for \(ex.id)")
            #expect(bs["exercise.\(ex.id).safety"] != nil, "Missing Bosnian safety cue for \(ex.id)")
        }
    }

    @Test("DhikrPresentation strictly hides transliteration, meaning, and Latin breath cues in Arabic-only mode")
    func dhikrPresentationPolicy() {
        let sample = DhikrLibrary.items[0]

        // Explicit .arabicOnly
        #expect(DhikrPresentation.isArabicOnly(preference: .arabicOnly, appLanguageCode: "en") == true)
        #expect(DhikrPresentation.showsTransliteration(preference: .arabicOnly, appLanguageCode: "en") == false)
        #expect(DhikrPresentation.showsMeaning(preference: .arabicOnly, appLanguageCode: "en") == false)
        #expect(DhikrPresentation.showsBreathGuidance(preference: .arabicOnly, appLanguageCode: "en") == false)
        #expect(DhikrPresentation.meaning(for: sample, preference: .arabicOnly, appLanguageCode: "en") == nil)

        // .followApp when app language is Arabic ("ar")
        #expect(DhikrPresentation.isArabicOnly(preference: .followApp, appLanguageCode: "ar") == true)
        #expect(DhikrPresentation.showsTransliteration(preference: .followApp, appLanguageCode: "ar") == false)
        #expect(DhikrPresentation.showsBreathGuidance(preference: .followApp, appLanguageCode: "ar") == false)
        #expect(DhikrPresentation.meaning(for: sample, preference: .followApp, appLanguageCode: "ar") == nil)

        // Legacy persisted non-Arabic DhikrLanguage (e.g. .bosnian from v1.0) also follows active app language (SSOT)
        #expect(DhikrPresentation.resolvedLanguage(preference: .bosnian, appLanguageCode: "en") == .english)
        #expect(DhikrPresentation.resolvedLanguage(preference: .bosnian, appLanguageCode: "de") == .german)
        #expect(DhikrPresentation.resolvedLanguage(preference: .bosnian, appLanguageCode: "ar") == .arabicOnly)
        #expect(DhikrPresentation.isArabicOnly(preference: .bosnian, appLanguageCode: "ar") == true)

        // .followApp when app language is Bosnian / Urdu / Slovenian / Albanian / Macedonian / etc.
        for code in ["bs", "sl", "mk", "sq", "ur", "de", "tr", "fr", "en"] {
            #expect(DhikrPresentation.isArabicOnly(preference: .followApp, appLanguageCode: code) == false)
            #expect(DhikrPresentation.showsTransliteration(preference: .followApp, appLanguageCode: code) == true)
            #expect(DhikrPresentation.showsMeaning(preference: .followApp, appLanguageCode: code) == true)
            for item in DhikrLibrary.items {
                let meaning = DhikrPresentation.meaning(for: item, preference: .followApp, appLanguageCode: code)
                #expect(meaning != nil && !(meaning?.isEmpty ?? true), "Missing Dhikr meaning for '\(item.id)' in '\(code)'")
            }
        }
    }

    @Test("ACSM clinical pacing for chin-tucks (32s) and calf-raise-ankle-pump (34s)")
    func acsmClinicalExercisePacing() throws {
        let chinTucks = try #require(ExerciseLibrary.exercise(withID: "chin-tucks"))
        #expect(chinTucks.durationSeconds == 32)
        #expect(chinTucks.phases.count == 8) // 4 reps x (5s hold + 3s release)
        #expect(chinTucks.phases.reduce(0) { $0 + $1.durationSeconds } == 32)
        #expect(chinTucks.phases[0].durationSeconds == 5)
        #expect(chinTucks.phases[1].durationSeconds == 3)

        let calfRaise = try #require(ExerciseLibrary.exercise(withID: "calf-raise-ankle-pump"))
        #expect(calfRaise.durationSeconds == 34)
        #expect(calfRaise.phases.count == 9) // 2s setup + 4 reps x (4s rise + 4s lower)
        #expect(calfRaise.phases.reduce(0) { $0 + $1.durationSeconds } == 34)
        #expect(calfRaise.phases[0].durationSeconds == 2)
        #expect(calfRaise.phases[1].durationSeconds == 4)
        #expect(calfRaise.phases[2].durationSeconds == 4)
    }

    @Test("ErgonomicPreferences backward-compatibly decodes legacy payloads missing language, theme, and shortcut keys")
    func preferencesDecodeNewFieldsWithSafeDefaults() throws {
        let legacyJSON = #"{"isEnabled":true,"microBreakIntervalMinutes":30}"#.data(using: .utf8)!
        let decoded = try JSONDecoder().decode(ErgonomicPreferences.self, from: legacyJSON)
        #expect(decoded.appLanguage == AppLanguages.systemCode)
        #expect(decoded.appTheme == .system)
        #expect(decoded.globalShortcutEnabled == true)

        var updated = decoded
        updated.appLanguage = "bs"
        updated.appTheme = .dark
        updated.globalShortcutEnabled = false
        let reencoded = try JSONEncoder().encode(updated)
        let redecoded = try JSONDecoder().decode(ErgonomicPreferences.self, from: reencoded)
        #expect(redecoded.appLanguage == "bs")
        #expect(redecoded.appTheme == .dark)
        #expect(redecoded.globalShortcutEnabled == false)
    }

    @Test("WCAG 2.2 AA contrast ratios and 12pt minimum font floor hold across dark and light palettes")
    func wcagAccessibilityContrastGuards() {
        #expect(SukunAccessibilityPalette.minimumReadableFontPoints >= 12.0)

        // Dark palette checks against surface and elevated backgrounds
        #expect(SukunAccessibilityPalette.darkPrimaryText.contrastRatio(with: SukunAccessibilityPalette.darkSurface) >= SukunAccessibilityPalette.wcagAANormalTextRatio)
        #expect(SukunAccessibilityPalette.darkSecondaryText.contrastRatio(with: SukunAccessibilityPalette.darkSurface) >= SukunAccessibilityPalette.wcagAANormalTextRatio)
        #expect(SukunAccessibilityPalette.darkAccentMint.contrastRatio(with: SukunAccessibilityPalette.darkSurface) >= SukunAccessibilityPalette.wcagAANormalTextRatio)
        #expect(SukunAccessibilityPalette.darkAccentAmber.contrastRatio(with: SukunAccessibilityPalette.darkSurface) >= SukunAccessibilityPalette.wcagAANormalTextRatio)
        #expect(SukunAccessibilityPalette.darkPrimaryText.contrastRatio(with: SukunAccessibilityPalette.darkElevated) >= SukunAccessibilityPalette.wcagAANormalTextRatio)
        #expect(SukunAccessibilityPalette.darkSecondaryText.contrastRatio(with: SukunAccessibilityPalette.darkElevated) >= SukunAccessibilityPalette.wcagAANormalTextRatio)

        // Light palette checks against surface and elevated backgrounds
        #expect(SukunAccessibilityPalette.lightPrimaryText.contrastRatio(with: SukunAccessibilityPalette.lightSurface) >= SukunAccessibilityPalette.wcagAANormalTextRatio)
        #expect(SukunAccessibilityPalette.lightSecondaryText.contrastRatio(with: SukunAccessibilityPalette.lightSurface) >= SukunAccessibilityPalette.wcagAANormalTextRatio)
        #expect(SukunAccessibilityPalette.lightAccentSage.contrastRatio(with: SukunAccessibilityPalette.lightSurface) >= SukunAccessibilityPalette.wcagAANormalTextRatio)
        #expect(SukunAccessibilityPalette.lightAccentAmber.contrastRatio(with: SukunAccessibilityPalette.lightSurface) >= SukunAccessibilityPalette.wcagAANormalTextRatio)
        #expect(SukunAccessibilityPalette.lightPrimaryText.contrastRatio(with: SukunAccessibilityPalette.lightElevated) >= SukunAccessibilityPalette.wcagAANormalTextRatio)
        #expect(SukunAccessibilityPalette.lightSecondaryText.contrastRatio(with: SukunAccessibilityPalette.lightElevated) >= SukunAccessibilityPalette.wcagAANormalTextRatio)
    }
}
