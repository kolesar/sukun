import Foundation

/// Semantic version representation supporting optional leading `v` prefixes and pre-release tags
/// (e.g. `1.2.0`, `v1.10.2`, `1.3.0-beta.1`).
public struct AppVersion: Comparable, Hashable, Codable, Sendable, CustomStringConvertible {
    public let major: Int
    public let minor: Int
    public let patch: Int
    public let prerelease: String?

    public init(major: Int, minor: Int, patch: Int = 0, prerelease: String? = nil) {
        self.major = max(0, major)
        self.minor = max(0, minor)
        self.patch = max(0, patch)
        let trimmed = prerelease?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.prerelease = (trimmed?.isEmpty == false) ? trimmed : nil
    }

    public init?(parsing raw: String) {
        var cleaned = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleaned.hasPrefix("v") || cleaned.hasPrefix("V") {
            cleaned.removeFirst()
        }
        // Strip optional build metadata (+...)
        if let plusIndex = cleaned.firstIndex(of: "+") {
            cleaned = String(cleaned[..<plusIndex])
        }

        let corePart: String
        let prereleasePart: String?
        if let hyphenIndex = cleaned.firstIndex(of: "-") {
            corePart = String(cleaned[..<hyphenIndex])
            let suffix = String(cleaned[cleaned.index(after: hyphenIndex)...])
            prereleasePart = suffix.isEmpty ? nil : suffix
        } else {
            corePart = cleaned
            prereleasePart = nil
        }

        let components = corePart.split(separator: ".", omittingEmptySubsequences: false)
        guard !components.isEmpty, components.count <= 3 else { return nil }
        let numbers = components.compactMap { Int($0) }
        guard numbers.count == components.count, numbers.allSatisfy({ $0 >= 0 }) else { return nil }

        self.major = numbers[0]
        self.minor = numbers.count > 1 ? numbers[1] : 0
        self.patch = numbers.count > 2 ? numbers[2] : 0
        self.prerelease = prereleasePart
    }

    public var description: String {
        let base = "\(major).\(minor).\(patch)"
        if let prerelease {
            return "\(base)-\(prerelease)"
        }
        return base
    }

    public static func < (lhs: AppVersion, rhs: AppVersion) -> Bool {
        if lhs.major != rhs.major { return lhs.major < rhs.major }
        if lhs.minor != rhs.minor { return lhs.minor < rhs.minor }
        if lhs.patch != rhs.patch { return lhs.patch < rhs.patch }

        // Per SemVer 2.0.0: a release without a pre-release tag has higher precedence
        // than one with a pre-release tag (e.g. 1.2.0-beta.1 < 1.2.0).
        switch (lhs.prerelease, rhs.prerelease) {
        case (nil, nil):
            return false
        case (nil, .some):
            return false
        case (.some, nil):
            return true
        case let (.some(lPre), .some(rPre)):
            return comparePrerelease(lPre, rPre)
        }
    }

    /// Returns `true` if `candidate` (with optional numeric build) is strictly newer than `current`.
    public static func isNewer(
        candidateVersion: AppVersion,
        candidateBuild: Int?,
        than currentVersion: AppVersion,
        currentBuild: Int?
    ) -> Bool {
        if candidateVersion != currentVersion {
            return candidateVersion > currentVersion
        }
        if let candidateBuild, let currentBuild {
            return candidateBuild > currentBuild
        }
        return false
    }

    private static func comparePrerelease(_ lhs: String, _ rhs: String) -> Bool {
        let lParts = lhs.split(separator: ".")
        let rParts = rhs.split(separator: ".")
        let count = min(lParts.count, rParts.count)
        for i in 0..<count {
            let l = String(lParts[i])
            let r = String(rParts[i])
            if l == r { continue }
            if let lNum = Int(l), let rNum = Int(r) {
                return lNum < rNum
            }
            // Numeric identifiers have lower precedence than non-numeric identifiers
            if Int(l) != nil { return true }
            if Int(r) != nil { return false }
            return l.localizedStandardCompare(r) == .orderedAscending
        }
        return lParts.count < rParts.count
    }
}
