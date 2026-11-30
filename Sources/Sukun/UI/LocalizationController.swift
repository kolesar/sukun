import AppKit
import Observation
import SukunCore
import SwiftUI

/// Observable MainActor facade synchronizing `SukunLocalizer`, RTL layout direction, and
/// macOS `NSApp.appearance` live across all open windows without requiring an app restart (SRP + SSOT).
@Observable
@MainActor
final class LocalizationController {
    private(set) var version: Int = 0
    private(set) var languagePreference: String = AppLanguages.systemCode
    private(set) var activeLanguageCode: String = AppLanguages.defaultCode
    private(set) var isRightToLeft: Bool = false
    private(set) var theme: AppTheme = .system

    var layoutDirection: LayoutDirection {
        isRightToLeft ? .rightToLeft : .leftToRight
    }

    init(languagePreference: String = AppLanguages.systemCode, theme: AppTheme = .system) {
        apply(languagePreference: languagePreference)
        apply(theme: theme)
    }

    func apply(languagePreference: String) {
        let resolved = Loc.setLanguage(languagePreference)
        self.languagePreference = languagePreference
        self.activeLanguageCode = resolved
        self.isRightToLeft = AppLanguages.isRightToLeft(resolved)
        self.version &+= 1
        applyLayoutDirectionToOpenWindows()
    }

    func applyLayoutDirectionToOpenWindows() {
        let direction: NSUserInterfaceLayoutDirection = isRightToLeft ? .rightToLeft : .leftToRight
        NSApp?.windows.forEach { window in
            window.contentView?.userInterfaceLayoutDirection = direction
        }
    }

    func apply(theme: AppTheme) {
        self.theme = theme
        switch theme {
        case .system:
            NSApp?.appearance = nil
        case .dark:
            NSApp?.appearance = NSAppearance(named: .darkAqua)
        case .light:
            NSApp?.appearance = NSAppearance(named: .aqua)
        }
    }

    /// Reads a localized string while registering an Observation dependency on `version`.
    func t(_ key: String, fallback: String? = nil) -> String {
        _ = version
        return Loc.t(key, fallback: fallback)
    }

    /// Formats a localized template while registering an Observation dependency on `version`.
    func f(_ key: String, _ args: Any..., fallback: String? = nil) -> String {
        _ = version
        return SukunLocalizer.shared.format(key, args, fallback: fallback)
    }
}
