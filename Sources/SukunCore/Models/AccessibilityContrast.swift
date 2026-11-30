import Foundation

/// Pure WCAG 2.2 relative luminance & contrast ratio calculator + canonical Sukun surface/text
/// color tokens for automated accessibility verification (SRP + SSOT).
public struct RGBColor: Equatable, Sendable {
    public let r: Double
    public let g: Double
    public let b: Double

    public init(r: Double, g: Double, b: Double) {
        self.r = min(max(r, 0), 1)
        self.g = min(max(g, 0), 1)
        self.b = min(max(b, 0), 1)
    }

    public init(hex: UInt32) {
        self.r = Double((hex >> 16) & 0xFF) / 255.0
        self.g = Double((hex >> 8) & 0xFF) / 255.0
        self.b = Double(hex & 0xFF) / 255.0
    }

    /// Relative luminance per WCAG 2.2 §1.4.3 / W3C sRGB definition.
    public var relativeLuminance: Double {
        func linearize(_ c: Double) -> Double {
            c <= 0.04045 ? (c / 12.92) : pow((c + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linearize(r) + 0.7152 * linearize(g) + 0.0722 * linearize(b)
    }

    /// Contrast ratio in `[1.0, 21.0]` between two sRGB colors.
    public func contrastRatio(with other: RGBColor) -> Double {
        let l1 = max(relativeLuminance, other.relativeLuminance)
        let l2 = min(relativeLuminance, other.relativeLuminance)
        return (l1 + 0.05) / (l2 + 0.05)
    }
}

/// Canonical calm palette & accessibility thresholds shared between design tokens and QA tests.
public enum SukunAccessibilityPalette {
    /// Minimum font size enforced across the entire macOS interface (12pt floor).
    public static let minimumReadableFontPoints: Double = 12.0
    /// WCAG 2.2 AA contrast threshold for normal body text (< 18pt).
    public static let wcagAANormalTextRatio: Double = 4.5
    /// WCAG 2.2 AA contrast threshold for large text & UI components.
    public static let wcagAALargeOrUIRatio: Double = 3.0

    // Dark calm palette (deep slate surfaces + sage/mint accents)
    public static let darkSurface = RGBColor(hex: 0x181B20)
    public static let darkElevated = RGBColor(hex: 0x22262E)
    public static let darkPrimaryText = RGBColor(hex: 0xF2F5F7)
    public static let darkSecondaryText = RGBColor(hex: 0xAEB7C2)
    public static let darkAccentMint = RGBColor(hex: 0x6EE7B7)
    public static let darkAccentAmber = RGBColor(hex: 0xFBBF24)

    // Light calm palette (warm alabaster surfaces + deep forest sage accents)
    public static let lightSurface = RGBColor(hex: 0xF7F8F9)
    public static let lightElevated = RGBColor(hex: 0xFFFFFF)
    public static let lightPrimaryText = RGBColor(hex: 0x161A20)
    public static let lightSecondaryText = RGBColor(hex: 0x4A5563)
    public static let lightAccentSage = RGBColor(hex: 0x166B54)
    public static let lightAccentAmber = RGBColor(hex: 0x92400E)
}
