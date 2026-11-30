import CryptoKit
import Foundation
import SukunCore
import Testing

@Suite("AppUpdateService & Versioning")
struct AppUpdateServiceTests {

    @Test("Parses semantic versions with optional v prefix and prerelease tags")
    func versionParsingAndComparison() {
        let v1 = AppVersion(parsing: "v1.2.0")
        let v2 = AppVersion(parsing: "1.10.0")
        let vBeta = AppVersion(parsing: "1.10.0-beta.1")
        let vBeta2 = AppVersion(parsing: "1.10.0-beta.2")

        #expect(v1 != nil)
        #expect(v2 != nil)
        #expect(vBeta != nil)
        #expect(vBeta2 != nil)

        // Numeric comparison prevents string bugs ("1.10.0" > "1.2.0")
        #expect(v1! < v2!)
        // Pre-release precedes stable release
        #expect(vBeta! < v2!)
        #expect(vBeta! < vBeta2!)

        #expect(AppVersion(parsing: "not-a-version") == nil)
        #expect(AppVersion(parsing: "1.2.3.4") == nil)
    }

    @Test("Detects newer version or higher numeric build on equal version")
    func newerVersionAndBuildComparison() {
        let v110 = AppVersion(major: 1, minor: 1, patch: 0)
        let v120 = AppVersion(major: 1, minor: 2, patch: 0)

        #expect(AppVersion.isNewer(candidateVersion: v120, candidateBuild: 2, than: v110, currentBuild: 2) == true)
        #expect(AppVersion.isNewer(candidateVersion: v110, candidateBuild: 3, than: v110, currentBuild: 2) == true)
        #expect(AppVersion.isNewer(candidateVersion: v110, candidateBuild: 2, than: v110, currentBuild: 2) == false)
        #expect(AppVersion.isNewer(candidateVersion: v110, candidateBuild: 1, than: v120, currentBuild: 5) == false)
    }

    @Test("Parses GitHub /releases/latest redirect Location tag accurately")
    func redirectLocationTagParsing() {
        let tag = AppUpdateService.parseTagFromRedirectLocation("https://github.com/kolesar/sukun/releases/tag/v1.3.2")
        #expect(tag == "v1.3.2")
        #expect(AppUpdateService.parseTagFromRedirectLocation("https://github.com/kolesar/sukun/releases") == nil)
    }

    @Test("Verifies SHA-256 digests with normalization and rejects tampering")
    func sha256Verification() {
        let payload = Data("sukun-release-archive-test".utf8)
        let digest = UpdateSignatureVerifier.sha256Hex(of: payload)
        #expect(digest.count == 64)

        #expect(UpdateSignatureVerifier.verifySHA256(expectedHex: "sha256:\(digest.uppercased())", actualHex: digest) == true)
        #expect(UpdateSignatureVerifier.verifySHA256(expectedHex: "\(digest)  Sukun-v1.2.0-macos-arm64.zip\n", actualHex: digest) == true)
        #expect(UpdateSignatureVerifier.verifySHA256(expectedHex: String(repeating: "0", count: 64), actualHex: digest) == false)
    }

    @Test("Verifies Ed25519 signature over archive SHA-256 and rejects forged signatures")
    func ed25519Verification() throws {
        let privateKey = Curve25519.Signing.PrivateKey()
        let publicKeyBase64 = privateKey.publicKey.rawRepresentation.base64EncodedString()

        let sha = UpdateSignatureVerifier.sha256Hex(of: Data("authentic-archive".utf8))
        let signature = try privateKey.signature(for: Data(sha.utf8)).base64EncodedString()

        let valid = try UpdateSignatureVerifier.verifyEd25519Signature(
            signatureBase64: signature,
            publicKeyBase64: publicKeyBase64,
            sha256Hex: sha
        )
        #expect(valid == true)

        let tamperedSHA = UpdateSignatureVerifier.sha256Hex(of: Data("tampered-archive".utf8))
        let validTampered = try UpdateSignatureVerifier.verifyEd25519Signature(
            signatureBase64: signature,
            publicKeyBase64: publicKeyBase64,
            sha256Hex: tamperedSHA
        )
        #expect(validTampered == false)

        let wrongKeyBase64 = Curve25519.Signing.PrivateKey().publicKey.rawRepresentation.base64EncodedString()
        let validWrongKey = try UpdateSignatureVerifier.verifyEd25519Signature(
            signatureBase64: signature,
            publicKeyBase64: wrongKeyBase64,
            sha256Hex: sha
        )
        #expect(validWrongKey == false)
    }

    @Test("Allows only HTTPS GitHub release hosts for update downloads")
    func trustedDownloadHostValidation() {
        #expect(UpdateSignatureVerifier.isTrustedDownloadURL(URL(string: "https://github.com/kolesar/sukun/releases/download/v1.2.0/Sukun.zip")!) == true)
        #expect(UpdateSignatureVerifier.isTrustedDownloadURL(URL(string: "https://objects.githubusercontent.com/github-production-release-asset/123")!) == true)
        #expect(UpdateSignatureVerifier.isTrustedDownloadURL(URL(string: "https://release-assets.githubusercontent.com/123")!) == true)
        #expect(UpdateSignatureVerifier.isTrustedDownloadURL(URL(string: "http://github.com/kolesar/sukun/releases/download/v1.2.0/Sukun.zip")!) == false)
        #expect(UpdateSignatureVerifier.isTrustedDownloadURL(URL(string: "https://evil.example.com/Sukun.zip")!) == false)
    }

    @Test("Evaluates UpdateManifest accurately for newer, equal, and untrusted payloads")
    func manifestEvaluation() throws {
        let service = AppUpdateService(configuration: AppUpdateConfiguration())
        let current = AppVersion(major: 1, minor: 1, patch: 0)

        let newerManifest = UpdateManifest(
            version: "1.2.0",
            build: 3,
            releaseNotes: "Added calm GitHub release auto-updater.",
            releaseURL: URL(string: "https://github.com/kolesar/sukun/releases/tag/v1.2.0")!,
            downloadURL: URL(string: "https://github.com/kolesar/sukun/releases/download/v1.2.0/Sukun-v1.2.0-macos-arm64.zip")!,
            sha256: String(repeating: "a", count: 64)
        )
        let outcome = try service.evaluateManifest(newerManifest, currentVersion: current, currentBuild: 2)
        if case .updateAvailable(let update) = outcome {
            #expect(update.version == AppVersion(major: 1, minor: 2, patch: 0))
            #expect(update.build == 3)
            #expect(update.tagName == "v1.2.0")
        } else {
            Issue.record("Expected updateAvailable, got \(outcome)")
        }

        let sameManifest = UpdateManifest(
            version: "1.1.0",
            build: 2,
            releaseNotes: "Current release",
            releaseURL: URL(string: "https://github.com/kolesar/sukun/releases/tag/v1.1.0")!,
            downloadURL: URL(string: "https://github.com/kolesar/sukun/releases/download/v1.1.0/Sukun.zip")!
        )
        let sameOutcome = try service.evaluateManifest(sameManifest, currentVersion: current, currentBuild: 2)
        #expect(sameOutcome == .upToDate)

        let untrustedManifest = UpdateManifest(
            version: "2.0.0",
            build: 10,
            releaseNotes: "Untrusted host",
            releaseURL: URL(string: "https://github.com/kolesar/sukun/releases/tag/v2.0.0")!,
            downloadURL: URL(string: "https://malicious.example.org/Sukun.zip")!
        )
        #expect(throws: UpdateError.self) {
            _ = try service.evaluateManifest(untrustedManifest, currentVersion: current, currentBuild: 2)
        }
    }

    @Test("Detects App Translocation and non-app bundle paths safely")
    func installCapabilityDetection() {
        let translocated = URL(fileURLWithPath: "/private/var/folders/xx/yy/T/AppTranslocation/1234-ABCD/d/Sukun.app")
        if case .translocated = AppUpdateService.evaluateInstallCapability(bundleURL: translocated) {
            // Expected
        } else {
            Issue.record("Expected .translocated for AppTranslocation path")
        }

        let devBinary = URL(fileURLWithPath: "/Users/dev/sukun/.build/debug/Sukun")
        if case .notAppBundle = AppUpdateService.evaluateInstallCapability(bundleURL: devBinary) {
            // Expected
        } else {
            Issue.record("Expected .notAppBundle for raw SwiftPM binary")
        }
    }

    @Test("Backwards-compatible decoding of ErgonomicPreferences preserves update defaults")
    func ergonomicPreferencesUpdateDefaultsMigration() throws {
        let legacyJSON = Data(#"{"isEnabled": true, "microBreakIntervalMinutes": 30}"#.utf8)
        let decoded = try JSONDecoder().decode(ErgonomicPreferences.self, from: legacyJSON)
        #expect(decoded.autoCheckForUpdates == true)
        #expect(decoded.skippedUpdateVersion == "")
        #expect(decoded.lastUpdateCheckTimestamp == 0)
    }
}
