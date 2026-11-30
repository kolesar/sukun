import Foundation

/// Configuration describing where Sukun checks for GitHub Releases and how updates are verified.
public struct AppUpdateConfiguration: Equatable, Sendable {
    public let repositoryOwner: String
    public let repositoryName: String
    public let expectedBundleIdentifier: String
    /// Optional Base64-encoded Curve25519 (Ed25519) public key for cryptographic archive verification.
    /// When provided (via `SukunUpdatePublicEDKey` in `Info.plist`), updates without a valid Ed25519
    /// signature are strictly rejected.
    public let ed25519PublicKeyBase64: String?

    public init(
        repositoryOwner: String = "kolesar",
        repositoryName: String = "sukun",
        expectedBundleIdentifier: String = "com.sukun.app",
        ed25519PublicKeyBase64: String? = nil
    ) {
        self.repositoryOwner = repositoryOwner
        self.repositoryName = repositoryName
        self.expectedBundleIdentifier = expectedBundleIdentifier
        let trimmed = ed25519PublicKeyBase64?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.ed25519PublicKeyBase64 = (trimmed?.isEmpty == false) ? trimmed : nil
    }

    public static func fromMainBundle(
        defaultOwner: String = "kolesar",
        defaultRepo: String = "sukun"
    ) -> AppUpdateConfiguration {
        let info = Bundle.main.infoDictionary ?? [:]
        let owner = (info["SukunGitHubOwner"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
        let repo = (info["SukunGitHubRepo"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
        let bundleID = Bundle.main.bundleIdentifier ?? "com.sukun.app"
        let publicKey = info["SukunUpdatePublicEDKey"] as? String
        return AppUpdateConfiguration(
            repositoryOwner: (owner?.isEmpty == false ? owner! : defaultOwner),
            repositoryName: (repo?.isEmpty == false ? repo! : defaultRepo),
            expectedBundleIdentifier: bundleID,
            ed25519PublicKeyBase64: publicKey
        )
    }

    /// CDN-backed static manifest URL on GitHub Releases (does NOT count against GitHub REST API rate limits).
    public var manifestURL: URL {
        URL(string: "https://github.com/\(repositoryOwner)/\(repositoryName)/releases/latest/download/latest.json")!
    }

    /// Lightweight redirect endpoint (`302 Found` -> `/releases/tag/vX.Y.Z`, zero REST API rate-limit usage).
    public var latestReleaseRedirectURL: URL {
        URL(string: "https://github.com/\(repositoryOwner)/\(repositoryName)/releases/latest")!
    }

    /// Fallback GitHub Releases REST API endpoint (used only when `latest.json` is absent AND the redirect indicates a newer tag).
    public var latestReleaseAPIURL: URL {
        URL(string: "https://api.github.com/repos/\(repositoryOwner)/\(repositoryName)/releases/latest")!
    }

    /// Public GitHub Releases web page for manual fallback.
    public var releasesPageURL: URL {
        URL(string: "https://github.com/\(repositoryOwner)/\(repositoryName)/releases")!
    }
}

/// Static JSON manifest uploaded alongside each GitHub Release (`latest.json`).
public struct UpdateManifest: Codable, Equatable, Sendable {
    public let version: String
    public let build: Int?
    public let publishedAt: Date?
    public let releaseNotes: String
    public let releaseURL: URL
    public let downloadURL: URL
    public let sha256: String?
    public let ed25519Signature: String?
    public let minimumSystemVersion: String?
    public let fileSizeBytes: Int64?

    public init(
        version: String,
        build: Int? = nil,
        publishedAt: Date? = nil,
        releaseNotes: String,
        releaseURL: URL,
        downloadURL: URL,
        sha256: String? = nil,
        ed25519Signature: String? = nil,
        minimumSystemVersion: String? = nil,
        fileSizeBytes: Int64? = nil
    ) {
        self.version = version
        self.build = build
        self.publishedAt = publishedAt
        self.releaseNotes = releaseNotes
        self.releaseURL = releaseURL
        self.downloadURL = downloadURL
        self.sha256 = sha256
        self.ed25519Signature = ed25519Signature
        self.minimumSystemVersion = minimumSystemVersion
        self.fileSizeBytes = fileSizeBytes
    }
}

/// Normalized representation of an update ready to present to the user and install.
public struct AvailableUpdate: Equatable, Identifiable, Sendable {
    public var id: String { "\(version.description)-\(build.map(String.init) ?? "0")" }

    public let version: AppVersion
    public let build: Int?
    public let tagName: String
    public let publishedAt: Date?
    public let releaseNotes: String
    public let releaseURL: URL
    public let downloadURL: URL
    public let sha256: String?
    public let ed25519Signature: String?
    public let fileSizeBytes: Int64?

    public init(
        version: AppVersion,
        build: Int? = nil,
        tagName: String,
        publishedAt: Date? = nil,
        releaseNotes: String,
        releaseURL: URL,
        downloadURL: URL,
        sha256: String? = nil,
        ed25519Signature: String? = nil,
        fileSizeBytes: Int64? = nil
    ) {
        self.version = version
        self.build = build
        self.tagName = tagName
        self.publishedAt = publishedAt
        self.releaseNotes = releaseNotes
        self.releaseURL = releaseURL
        self.downloadURL = downloadURL
        self.sha256 = sha256
        self.ed25519Signature = ed25519Signature
        self.fileSizeBytes = fileSizeBytes
    }

    public var displayVersion: String {
        "v\(version.description)"
    }
}

/// Indicates whether the currently running binary can safely perform an atomic in-place `.app` swap.
public enum UpdateInstallCapability: Equatable, Sendable {
    case canInstallInPlace
    case translocated(String)
    case notWritable(String)
    case notAppBundle(String)

    public var canInstallInPlace: Bool {
        if case .canInstallInPlace = self { return true }
        return false
    }

    public var reason: String? {
        switch self {
        case .canInstallInPlace:
            return nil
        case .translocated(let msg), .notWritable(let msg), .notAppBundle(let msg):
            return msg
        }
    }
}

/// Lifecycle state machine for the update coordinator and SwiftUI views.
public enum UpdateState: Equatable, Sendable {
    case idle
    case checking
    case upToDate(checkedAt: Date)
    case available(AvailableUpdate)
    case downloading(AvailableUpdate, progress: Double)
    case verifying(AvailableUpdate)
    case installing(AvailableUpdate)
    case readyToRelaunch(AvailableUpdate)
    case failed(String)
}

/// Errors thrown during update discovery, cryptographic verification, extraction, or installation.
public enum UpdateError: LocalizedError, Equatable, Sendable {
    case networkFailure(String)
    case rateLimited
    case invalidManifest(String)
    case noCompatibleAsset
    case untrustedDownloadHost(String)
    case checksumMismatch(expected: String, actual: String)
    case missingEd25519Signature
    case invalidEd25519PublicKey
    case invalidEd25519Signature
    case extractionFailed(String)
    case appBundleNotFoundInArchive
    case bundleIdentifierMismatch(expected: String, actual: String)
    case downgradeBlocked(current: String, candidate: String)
    case codeSignatureInvalid(Int32)
    case cannotInstallInPlace(String)
    case replaceFailed(String)
    case relaunchFailed(String)

    public var errorDescription: String? {
        switch self {
        case .networkFailure(let detail):
            return "Could not reach GitHub Releases (\(detail))."
        case .rateLimited:
            return "GitHub temporarily rate-limited update checks from this network. Please try again later."
        case .invalidManifest(let detail):
            return "The release metadata could not be read (\(detail))."
        case .noCompatibleAsset:
            return "No compatible macOS ZIP archive was found in the latest GitHub release."
        case .untrustedDownloadHost(let host):
            return "Blocked download from an unexpected host (\(host))."
        case .checksumMismatch:
            return "The downloaded archive failed SHA-256 integrity verification and was discarded."
        case .missingEd25519Signature:
            return "This release is missing a required cryptographic Ed25519 signature."
        case .invalidEd25519PublicKey:
            return "The configured Ed25519 public key is invalid."
        case .invalidEd25519Signature:
            return "The downloaded archive failed Ed25519 cryptographic signature verification."
        case .extractionFailed(let detail):
            return "Could not unpack the downloaded archive (\(detail))."
        case .appBundleNotFoundInArchive:
            return "The downloaded archive did not contain a valid .app bundle."
        case .bundleIdentifierMismatch(let expected, let actual):
            return "Bundle identifier mismatch (expected \(expected), got \(actual))."
        case .downgradeBlocked(let current, let candidate):
            return "Blocked update to an older version (\(candidate) < \(current))."
        case .codeSignatureInvalid(let status):
            return "The downloaded app bundle failed macOS code-signature integrity checks (OSStatus \(status))."
        case .cannotInstallInPlace(let reason):
            return reason
        case .replaceFailed(let detail):
            return "Could not replace the installed application (\(detail))."
        case .relaunchFailed(let detail):
            return "Update installed, but relaunching failed (\(detail)). Please reopen Sukun manually."
        }
    }
}

/// Result of checking GitHub Releases for a newer version.
public enum UpdateCheckOutcome: Equatable, Sendable {
    case upToDate
    case updateAvailable(AvailableUpdate)
}
