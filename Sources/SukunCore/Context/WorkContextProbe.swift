import AppKit
import Foundation

public enum WorkAppCategory: String, Codable, CaseIterable, Sendable {
    case codingAndWriting
    case videoOrComms
    case designOrCreative
    case readingOrBrowsing
    case other

    public var displayName: String {
        switch self {
        case .codingAndWriting: return "Coding & Writing"
        case .videoOrComms: return "Calls & Messaging"
        case .designOrCreative: return "Design & Slides"
        case .readingOrBrowsing: return "Reading & Web"
        case .other: return "General Desk Work"
        }
    }

    public var preferredRegions: [BodyRegion] {
        switch self {
        case .codingAndWriting:
            return [.wrists, .neck, .chest, .spine]
        case .videoOrComms:
            return [.chest, .shoulders, .neck, .hips]
        case .designOrCreative:
            return [.shoulders, .wrists, .neck, .spine]
        case .readingOrBrowsing:
            return [.hips, .legs, .calves, .spine]
        case .other:
            return [.neck, .shoulders, .spine, .hips]
        }
    }

    public var coachHint: String {
        switch self {
        case .codingAndWriting:
            return "Focused keyboard/mouse work — prioritize wrists, neck, and thoracic extension."
        case .videoOrComms:
            return "Screen calls and messaging — prioritize chest opening, shoulder release, and standing."
        case .designOrCreative:
            return "Precision pointer work — prioritize shoulders, wrists, and cervical alignment."
        case .readingOrBrowsing:
            return "Sustained visual focus — prioritize hip mobility, legs, and posture reset."
        case .other:
            return "Balanced full-body desk mobility."
        }
    }
}

public struct WorkContextSnapshot: Equatable, Sendable {
    public let category: WorkAppCategory
    public let appName: String?
    public let bundleID: String?

    public init(category: WorkAppCategory, appName: String?, bundleID: String?) {
        self.category = category
        self.appName = appName
        self.bundleID = bundleID
    }
}

public enum WorkContextProbe {
    private static let codingBundlePrefixes = [
        "com.apple.dt.Xcode",
        "com.microsoft.VSCode",
        "com.todesktop.230313mzl4w4u92", // Cursor
        "com.jetbrains.",
        "com.apple.Terminal",
        "com.googlecode.iterm2",
        "com.mitchellh.ghostty",
        "dev.warp.",
        "com.sublimetext.",
        "md.obsidian",
        "notion.id",
        "com.microsoft.Word",
        "com.apple.iWork.Pages",
        "com.apple.Notes",
        "com.linear"
    ]

    private static let commsBundlePrefixes = [
        "com.microsoft.teams",
        "com.microsoft.Outlook",
        "us.zoom.",
        "com.tinyspeck.slackmacgap",
        "com.cisco.webex",
        "com.hnc.Discord",
        "com.apple.FaceTime",
        "com.apple.MobileSMS",
        "com.apple.mail",
        "com.google.Meet"
    ]

    private static let designBundlePrefixes = [
        "com.figma.",
        "com.bohemiancoding.sketch",
        "com.adobe.",
        "com.microsoft.Powerpoint",
        "com.apple.iWork.Keynote",
        "com.apple.FinalCut",
        "com.apple.logic"
    ]

    private static let browserBundlePrefixes = [
        "com.apple.Safari",
        "com.google.Chrome",
        "com.microsoft.edgemac",
        "company.thebrowser.Browser", // Arc
        "org.mozilla.firefox",
        "com.brave.Browser",
        "com.apple.Preview"
    ]

    @MainActor
    public static func currentFrontmostApp() -> WorkContextSnapshot {
        let app = NSWorkspace.shared.frontmostApplication
        let bundleID = app?.bundleIdentifier
        let name = app?.localizedName
        return WorkContextSnapshot(
            category: categorize(bundleIdentifier: bundleID),
            appName: name,
            bundleID: bundleID
        )
    }

    public static func categorize(bundleIdentifier: String?) -> WorkAppCategory {
        guard let id = bundleIdentifier?.trimmingCharacters(in: .whitespacesAndNewlines), !id.isEmpty else {
            return .other
        }
        if codingBundlePrefixes.contains(where: { id.hasPrefix($0) }) {
            return .codingAndWriting
        }
        if commsBundlePrefixes.contains(where: { id.hasPrefix($0) }) {
            return .videoOrComms
        }
        if designBundlePrefixes.contains(where: { id.hasPrefix($0) }) {
            return .designOrCreative
        }
        if browserBundlePrefixes.contains(where: { id.hasPrefix($0) }) {
            return .readingOrBrowsing
        }
        return .other
    }
}
