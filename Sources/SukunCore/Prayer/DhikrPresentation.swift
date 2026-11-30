import Foundation

/// Single source of truth for how Dhikr (remembrance) is presented across the overlay and settings (SSOT).
///
/// Policy:
/// - App language is the single source of truth for Dhikr translation across all 10 supported languages;
///   legacy per-language overrides automatically follow the active app language unless `.arabicOnly` is chosen.
/// - In Arabic-only mode (explicit `.arabicOnly` or when the active app UI is Arabic), display ONLY
///   the canonical Arabic script — never Latin transliteration, English translation, or Latin breath cues.
/// - In every other language, display the canonical Arabic script alongside its transliteration
///   and the meaning in the active app language.
public enum DhikrPresentation {
    /// Resolves the effective `DhikrLanguage` given a user's preference and the active app language code.
    public static func resolvedLanguage(
        preference: DhikrLanguage,
        appLanguageCode: String
    ) -> DhikrLanguage {
        if preference == .arabicOnly {
            return .arabicOnly
        }
        return DhikrLanguage.fromAppLanguageCode(appLanguageCode)
    }

    /// True when only the canonical Arabic text should be displayed.
    public static func isArabicOnly(
        preference: DhikrLanguage,
        appLanguageCode: String = "en"
    ) -> Bool {
        resolvedLanguage(preference: preference, appLanguageCode: appLanguageCode) == .arabicOnly
    }

    public static func showsTransliteration(
        preference: DhikrLanguage,
        appLanguageCode: String = "en"
    ) -> Bool {
        !isArabicOnly(preference: preference, appLanguageCode: appLanguageCode)
    }

    public static func showsMeaning(
        preference: DhikrLanguage,
        appLanguageCode: String = "en"
    ) -> Bool {
        !isArabicOnly(preference: preference, appLanguageCode: appLanguageCode)
    }

    public static func showsBreathGuidance(
        preference: DhikrLanguage,
        appLanguageCode: String = "en"
    ) -> Bool {
        !isArabicOnly(preference: preference, appLanguageCode: appLanguageCode)
    }

    public static func meaning(
        for item: DhikrItem,
        preference: DhikrLanguage,
        appLanguageCode: String = "en"
    ) -> String? {
        let resolved = resolvedLanguage(preference: preference, appLanguageCode: appLanguageCode)
        return item.translation(for: resolved)
    }
}
