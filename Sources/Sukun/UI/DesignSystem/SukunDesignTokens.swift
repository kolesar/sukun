import SukunCore
import SwiftUI

// MARK: - Atomic Design Tokens (SSOT)

/// Typography scale enforcing a strict 12pt legibility floor across the entire macOS UI.
enum SukunType {
    static let minimumFontSize: CGFloat = CGFloat(SukunAccessibilityPalette.minimumReadableFontPoints)

    static let heroTitle: Font = .system(size: 22, weight: .semibold, design: .rounded)
    static let pageTitle: Font = .system(size: 20, weight: .semibold, design: .rounded)
    static let sectionTitle: Font = .system(size: 14, weight: .semibold)
    static let cardTitle: Font = .system(size: 13, weight: .semibold)
    static let body: Font = .system(size: 13, weight: .regular)
    static let bodyMedium: Font = .system(size: 13, weight: .medium)
    static let callout: Font = .system(size: 12.5, weight: .regular)
    static let caption: Font = .system(size: 12, weight: .regular)
    static let captionMedium: Font = .system(size: 12, weight: .medium)
    static let eyebrow: Font = .system(size: 12, weight: .semibold)
    static let badge: Font = .system(size: 12, weight: .medium)

    static let metricLarge: Font = .system(size: 28, weight: .light, design: .rounded).monospacedDigit()
    static let metricMedium: Font = .system(size: 20, weight: .medium, design: .rounded).monospacedDigit()
    static let metricSmall: Font = .system(size: 14, weight: .medium, design: .rounded).monospacedDigit()
}

/// 4pt spatial rhythm scale.
enum SukunSpace {
    static let xxs: CGFloat = 4
    static let xs: CGFloat = 6
    static let sm: CGFloat = 8
    static let md: CGFloat = 12
    static let lg: CGFloat = 16
    static let xl: CGFloat = 20
    static let xxl: CGFloat = 28
}

/// Consistent corner radii across surfaces and controls.
enum SukunRadius {
    static let chip: CGFloat = 8
    static let control: CGFloat = 10
    static let card: CGFloat = 14
    static let panel: CGFloat = 18
}

/// Semantic calm color helpers respecting dark/light appearance and Increase Contrast.
enum SukunColor {
    static func cardBackground(contrast: ColorSchemeContrast) -> Color {
        contrast == .increased
            ? Color(nsColor: .controlBackgroundColor)
            : Color(nsColor: .controlBackgroundColor).opacity(0.65)
    }

    static func cardBorder(contrast: ColorSchemeContrast) -> Color {
        contrast == .increased
            ? Color.primary.opacity(0.32)
            : Color.primary.opacity(0.08)
    }

    static func accentMint(scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color(red: 0.43, green: 0.91, blue: 0.72)
            : Color(red: 0.09, green: 0.42, blue: 0.33)
    }

    static func accentWarm(scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color(red: 0.98, green: 0.75, blue: 0.14)
            : Color(red: 0.57, green: 0.25, blue: 0.05)
    }
}

/// Motion policy honoring `@Environment(\.accessibilityReduceMotion)` everywhere.
enum SukunMotion {
    static func standard(reduceMotion: Bool) -> Animation? {
        reduceMotion ? nil : .easeInOut(duration: 0.22)
    }

    static func gentle(reduceMotion: Bool) -> Animation? {
        reduceMotion ? nil : .easeInOut(duration: 0.36)
    }

    static func spring(reduceMotion: Bool) -> Animation? {
        reduceMotion ? nil : .spring(response: 0.35, dampingFraction: 0.85)
    }
}
