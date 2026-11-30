import CryptoKit
import Foundation
import Security

/// Cryptographic verification utilities for update archives (SHA-256 + Ed25519).
public enum UpdateSignatureVerifier {
    /// Computes lowercase hex SHA-256 digest of a file using chunked streaming so memory stays constant.
    public static func sha256Hex(ofFileAt url: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var hasher = SHA256()
        while true {
            let chunk = try handle.read(upToCount: 256 * 1024)
            guard let chunk, !chunk.isEmpty else { break }
            hasher.update(data: chunk)
        }
        let digest = hasher.finalize()
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    /// Computes lowercase hex SHA-256 digest for in-memory data.
    public static func sha256Hex(of data: Data) -> String {
        let digest = SHA256.hash(data: data)
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    /// Verifies a SHA-256 hex digest using constant-time byte comparison.
    public static func verifySHA256(expectedHex: String, actualHex: String) -> Bool {
        let lhs = normalizeHexDigest(expectedHex)
        let rhs = normalizeHexDigest(actualHex)
        guard lhs.count == 64, rhs.count == 64 else { return false }
        let lBytes = Array(lhs.utf8)
        let rBytes = Array(rhs.utf8)
        var diff: UInt8 = 0
        for i in 0..<lBytes.count {
            diff |= lBytes[i] ^ rBytes[i]
        }
        return diff == 0
    }

    /// Strips optional `sha256:` prefix or trailing filename from `.sha256` files and lowercases.
    public static func normalizeHexDigest(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let withoutPrefix: String
        if trimmed.lowercased().hasPrefix("sha256:") {
            withoutPrefix = String(trimmed.dropFirst("sha256:".count))
        } else {
            withoutPrefix = trimmed
        }
        let firstToken = withoutPrefix.split(whereSeparator: { $0.isWhitespace }).first.map(String.init) ?? withoutPrefix
        return firstToken.lowercased()
    }

    /// Verifies a Base64-encoded Ed25519 signature over the UTF-8 lowercase hex SHA-256 digest of the archive.
    public static func verifyEd25519Signature(
        signatureBase64: String,
        publicKeyBase64: String,
        sha256Hex: String
    ) throws -> Bool {
        guard let keyData = Data(base64Encoded: publicKeyBase64.trimmingCharacters(in: .whitespacesAndNewlines)),
              let publicKey = try? Curve25519.Signing.PublicKey(rawRepresentation: keyData) else {
            throw UpdateError.invalidEd25519PublicKey
        }
        guard let sigData = Data(base64Encoded: signatureBase64.trimmingCharacters(in: .whitespacesAndNewlines)) else {
            return false
        }
        let payload = Data(normalizeHexDigest(sha256Hex).utf8)
        return publicKey.isValidSignature(sigData, for: payload)
    }

    /// Validates that a download URL uses HTTPS and belongs to GitHub's official release hosts.
    public static func isTrustedDownloadURL(_ url: URL) -> Bool {
        guard url.scheme?.lowercased() == "https",
              let host = url.host?.lowercased() else {
            return false
        }
        let trustedExact: Set<String> = [
            "github.com",
            "objects.githubusercontent.com",
            "release-assets.githubusercontent.com",
            "github-releases.githubusercontent.com"
        ]
        if trustedExact.contains(host) { return true }
        return host.hasSuffix(".githubusercontent.com")
    }
}

/// Zero-dependency GitHub Releases update checker & atomic macOS `.app` bundle installer.
///
/// Discovery uses a rate-limit-safe strategy:
/// 1. Primary: fetches `releases/latest/download/latest.json` (GitHub CDN asset, 0 REST API quota).
/// 2. Fallback: if `latest.json` is not published on a release yet, checks the `302` redirect on
///    `/releases/latest` (0 REST API quota) and only calls the GitHub REST API when a newer tag exists.
public final class AppUpdateService: Sendable {
    public let configuration: AppUpdateConfiguration
    private let session: URLSession

    public init(
        configuration: AppUpdateConfiguration = .fromMainBundle(),
        session: URLSession? = nil
    ) {
        self.configuration = configuration
        if let session {
            self.session = session
        } else {
            let config = URLSessionConfiguration.ephemeral
            config.timeoutIntervalForRequest = 20
            config.timeoutIntervalForResource = 300
            config.requestCachePolicy = .reloadIgnoringLocalCacheData
            config.httpAdditionalHeaders = [
                "User-Agent": "Sukun-macOS-Updater",
                "Accept": "application/json"
            ]
            self.session = URLSession(configuration: config)
        }
    }

    // MARK: - Current Installed Version & Capability Pre-Flight

    public static func currentInstalledVersion(bundle: Bundle = .main) -> (version: AppVersion, build: Int?) {
        let info = bundle.infoDictionary ?? [:]
        let rawVersion = (info["CFBundleShortVersionString"] as? String) ?? "1.0.0"
        let version = AppVersion(parsing: rawVersion) ?? AppVersion(major: 1, minor: 0, patch: 0)
        let build = (info["CFBundleVersion"] as? String).flatMap(Int.init)
        return (version, build)
    }

    /// Evaluates whether the running bundle can perform an atomic in-place `.app` replacement.
    public static func evaluateInstallCapability(bundleURL: URL = Bundle.main.bundleURL) -> UpdateInstallCapability {
        guard bundleURL.pathExtension == "app" else {
            return .notAppBundle(
                "Sukun is currently running outside an installed .app bundle. Download the new release from GitHub to update."
            )
        }
        let path = bundleURL.path
        if path.contains("/AppTranslocation/") {
            return .translocated(
                "macOS is running Sukun from a temporary translocated folder. Move Sukun.app to /Applications to enable 1-click updates."
            )
        }
        let parentDir = bundleURL.deletingLastPathComponent()
        if !FileManager.default.isWritableFile(atPath: parentDir.path) {
            return .notWritable(
                "Sukun does not have write permission to \(parentDir.path). Move Sukun.app to a writable Applications folder or download the release manually."
            )
        }
        return .canInstallInPlace
    }

    // MARK: - Checking for Updates

    /// Checks GitHub Releases for an update newer than the installed version.
    public func checkForUpdate(
        currentVersion: AppVersion? = nil,
        currentBuild: Int? = nil
    ) async throws -> UpdateCheckOutcome {
        let installed = Self.currentInstalledVersion()
        let activeVersion = currentVersion ?? installed.version
        let activeBuild = currentBuild ?? installed.build

        // Step 1: Try CDN-backed `latest.json` manifest first (zero GitHub API rate-limit usage).
        if let manifest = try await fetchStaticManifestIfAvailable() {
            return try evaluateManifest(manifest, currentVersion: activeVersion, currentBuild: activeBuild)
        }

        // Step 2: Fallback for manual GitHub Releases without `latest.json`:
        // Inspect the `/releases/latest` 302 redirect (zero REST API quota) before touching api.github.com.
        if let redirectTag = try await fetchLatestTagViaRedirect() {
            if let redirectVersion = AppVersion(parsing: redirectTag),
               redirectVersion <= activeVersion {
                return .upToDate
            }
        }

        // Step 3: Only when a newer tag is detected (or redirect unavailable), fetch full release metadata.
        return try await fetchViaGitHubReleasesAPI(currentVersion: activeVersion, currentBuild: activeBuild)
    }

    /// Evaluates a decoded `UpdateManifest` against the current version and returns a check outcome.
    public func evaluateManifest(
        _ manifest: UpdateManifest,
        currentVersion: AppVersion,
        currentBuild: Int?
    ) throws -> UpdateCheckOutcome {
        guard let candidateVersion = AppVersion(parsing: manifest.version) else {
            throw UpdateError.invalidManifest("Invalid semantic version '\(manifest.version)'")
        }
        guard UpdateSignatureVerifier.isTrustedDownloadURL(manifest.downloadURL) else {
            throw UpdateError.untrustedDownloadHost(manifest.downloadURL.host ?? manifest.downloadURL.absoluteString)
        }
        if !AppVersion.isNewer(
            candidateVersion: candidateVersion,
            candidateBuild: manifest.build,
            than: currentVersion,
            currentBuild: currentBuild
        ) {
            return .upToDate
        }
        let tagName = manifest.version.hasPrefix("v") ? manifest.version : "v\(candidateVersion.description)"
        let update = AvailableUpdate(
            version: candidateVersion,
            build: manifest.build,
            tagName: tagName,
            publishedAt: manifest.publishedAt,
            releaseNotes: manifest.releaseNotes,
            releaseURL: manifest.releaseURL,
            downloadURL: manifest.downloadURL,
            sha256: manifest.sha256.map(UpdateSignatureVerifier.normalizeHexDigest),
            ed25519Signature: manifest.ed25519Signature,
            fileSizeBytes: manifest.fileSizeBytes
        )
        return .updateAvailable(update)
    }

    /// Parses a tag name from a GitHub `/releases/latest` redirect `Location` URL
    /// (e.g. `https://github.com/kolesar/sukun/releases/tag/v1.2.0` -> `"v1.2.0"`).
    public static func parseTagFromRedirectLocation(_ location: String) -> String? {
        guard let url = URL(string: location) else { return nil }
        let components = url.pathComponents
        guard let tagIdx = components.firstIndex(of: "tag"),
              tagIdx + 1 < components.count else {
            return nil
        }
        let tag = components[tagIdx + 1].trimmingCharacters(in: .whitespacesAndNewlines)
        return tag.isEmpty ? nil : tag
    }

    // MARK: - Download, Verify & Atomic In-Place Install

    /// Downloads, cryptographically verifies, unpacks with `ditto`, validates code signature & bundle ID,
    /// and atomically swaps `targetBundleURL` using `.usingNewMetadataOnly` to avoid quarantine inheritance.
    public func downloadAndInstall(
        update: AvailableUpdate,
        targetBundleURL: URL = Bundle.main.bundleURL,
        currentVersion: AppVersion? = nil,
        onProgress: @Sendable (Double) -> Void,
        onStageChange: @Sendable (UpdateInstallStage) -> Void
    ) async throws {
        let capability = Self.evaluateInstallCapability(bundleURL: targetBundleURL)
        guard capability.canInstallInPlace else {
            throw UpdateError.cannotInstallInPlace(capability.reason ?? "Cannot replace app bundle in place.")
        }
        guard UpdateSignatureVerifier.isTrustedDownloadURL(update.downloadURL) else {
            throw UpdateError.untrustedDownloadHost(update.downloadURL.host ?? update.downloadURL.absoluteString)
        }

        // Create staging directory on the SAME filesystem volume as the installed app (avoids EXDEV).
        let stagingDir = try FileManager.default.url(
            for: .itemReplacementDirectory,
            in: .userDomainMask,
            appropriateFor: targetBundleURL,
            create: true
        )
        defer {
            try? FileManager.default.removeItem(at: stagingDir)
        }

        let zipURL = stagingDir.appendingPathComponent("update.zip")
        let extractDir = stagingDir.appendingPathComponent("extracted", isDirectory: true)
        try FileManager.default.createDirectory(at: extractDir, withIntermediateDirectories: true)

        // 1. Download archive with streaming progress
        onStageChange(.downloading)
        try await downloadFile(from: update.downloadURL, to: zipURL, expectedBytes: update.fileSizeBytes, onProgress: onProgress)

        // 2. Cryptographic integrity checks (SHA-256 + optional Ed25519)
        onStageChange(.verifying)
        let actualSHA256 = try UpdateSignatureVerifier.sha256Hex(ofFileAt: zipURL)
        if let expectedSHA256 = update.sha256, !expectedSHA256.isEmpty {
            guard UpdateSignatureVerifier.verifySHA256(expectedHex: expectedSHA256, actualHex: actualSHA256) else {
                throw UpdateError.checksumMismatch(expected: expectedSHA256, actual: actualSHA256)
            }
        }
        if let publicKey = configuration.ed25519PublicKeyBase64 {
            guard let signature = update.ed25519Signature, !signature.isEmpty else {
                throw UpdateError.missingEd25519Signature
            }
            let valid = try UpdateSignatureVerifier.verifyEd25519Signature(
                signatureBase64: signature,
                publicKeyBase64: publicKey,
                sha256Hex: actualSHA256
            )
            guard valid else {
                throw UpdateError.invalidEd25519Signature
            }
        }

        // 3. Extract with `ditto` so symlinks, permissions, and code signatures stay intact
        onStageChange(.installing)
        try extractArchiveWithDitto(zipURL: zipURL, destinationDir: extractDir)

        // 4. Locate extracted .app bundle and validate metadata + code signature
        let extractedAppURL = try locateAppBundle(in: extractDir)
        let installedVersion = currentVersion ?? Self.currentInstalledVersion().version
        try validateExtractedAppBundle(
            at: extractedAppURL,
            expectedBundleID: configuration.expectedBundleIdentifier,
            minimumVersion: installedVersion
        )

        // 5. Atomic swap using `.usingNewMetadataOnly` so old com.apple.quarantine attributes are never inherited
        do {
            _ = try FileManager.default.replaceItemAt(
                targetBundleURL,
                withItemAt: extractedAppURL,
                backupItemName: nil,
                options: .usingNewMetadataOnly
            )
        } catch {
            throw UpdateError.replaceFailed(error.localizedDescription)
        }
    }

    /// Spawns a detached `/bin/sh` helper that waits for the current PID to exit, then reopens the updated app.
    public func scheduleRelaunch(bundleURL: URL = Bundle.main.bundleURL) throws {
        let pid = String(ProcessInfo.processInfo.processIdentifier)
        let script = """
        while kill -0 "$1" 2>/dev/null; do sleep 0.2; done
        open "$2"
        """
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = ["-c", script, "_", pid, bundleURL.path]
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        do {
            try process.run()
        } catch {
            throw UpdateError.relaunchFailed(error.localizedDescription)
        }
    }

    // MARK: - Private Networking Helpers

    private func fetchStaticManifestIfAvailable() async throws -> UpdateManifest? {
        var request = URLRequest(url: configuration.manifestURL)
        request.cachePolicy = .reloadIgnoringLocalCacheData
        let (data, response): (Data, URLResponse)
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            throw UpdateError.networkFailure(error.localizedDescription)
        }
        guard let http = response as? HTTPURLResponse else {
            return nil
        }
        if http.statusCode == 404 {
            return nil
        }
        guard (200...299).contains(http.statusCode) else {
            return nil
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        do {
            return try decoder.decode(UpdateManifest.self, from: data)
        } catch {
            throw UpdateError.invalidManifest(error.localizedDescription)
        }
    }

    private func fetchLatestTagViaRedirect() async throws -> String? {
        let redirectCatcher = NoRedirectDelegate()
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 15
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        let noRedirectSession = URLSession(configuration: config, delegate: redirectCatcher, delegateQueue: nil)
        defer { noRedirectSession.finishTasksAndInvalidate() }

        var request = URLRequest(url: configuration.latestReleaseRedirectURL)
        request.httpMethod = "HEAD"
        do {
            let (_, response) = try await noRedirectSession.data(for: request)
            guard let http = response as? HTTPURLResponse,
                  (300...399).contains(http.statusCode),
                  let location = http.value(forHTTPHeaderField: "Location") else {
                return nil
            }
            return Self.parseTagFromRedirectLocation(location)
        } catch {
            return nil
        }
    }

    private func fetchViaGitHubReleasesAPI(
        currentVersion: AppVersion,
        currentBuild: Int?
    ) async throws -> UpdateCheckOutcome {
        var request = URLRequest(url: configuration.latestReleaseAPIURL)
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("2022-11-28", forHTTPHeaderField: "X-GitHub-Api-Version")

        let (data, response): (Data, URLResponse)
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            throw UpdateError.networkFailure(error.localizedDescription)
        }
        guard let http = response as? HTTPURLResponse else {
            throw UpdateError.networkFailure("No HTTP response")
        }
        if http.statusCode == 403 || http.statusCode == 429 {
            throw UpdateError.rateLimited
        }
        if http.statusCode == 404 {
            return .upToDate
        }
        guard (200...299).contains(http.statusCode) else {
            throw UpdateError.networkFailure("HTTP \(http.statusCode)")
        }

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let release: GitHubReleaseDTO
        do {
            release = try decoder.decode(GitHubReleaseDTO.self, from: data)
        } catch {
            throw UpdateError.invalidManifest(error.localizedDescription)
        }

        guard let candidateVersion = AppVersion(parsing: release.tagName) else {
            throw UpdateError.invalidManifest("Unrecognized release tag '\(release.tagName)'")
        }
        if !AppVersion.isNewer(
            candidateVersion: candidateVersion,
            candidateBuild: nil,
            than: currentVersion,
            currentBuild: currentBuild
        ) {
            return .upToDate
        }

        guard let zipAsset = selectPreferredMacOSZipAsset(from: release.assets) else {
            throw UpdateError.noCompatibleAsset
        }
        guard UpdateSignatureVerifier.isTrustedDownloadURL(zipAsset.browserDownloadURL) else {
            throw UpdateError.untrustedDownloadHost(zipAsset.browserDownloadURL.host ?? "")
        }

        var sha256: String? = zipAsset.digest.map(UpdateSignatureVerifier.normalizeHexDigest)
        if sha256 == nil || sha256?.count != 64,
           let shaAsset = release.assets.first(where: { $0.name == "\(zipAsset.name).sha256" || $0.name.hasSuffix(".sha256") }),
           UpdateSignatureVerifier.isTrustedDownloadURL(shaAsset.browserDownloadURL),
           let (shaData, shaResp) = try? await session.data(from: shaAsset.browserDownloadURL),
           let shaHTTP = shaResp as? HTTPURLResponse,
           (200...299).contains(shaHTTP.statusCode),
           let shaText = String(data: shaData, encoding: .utf8) {
            let normalized = UpdateSignatureVerifier.normalizeHexDigest(shaText)
            if normalized.count == 64 {
                sha256 = normalized
            }
        }

        let notes = release.body?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let update = AvailableUpdate(
            version: candidateVersion,
            build: nil,
            tagName: release.tagName,
            publishedAt: release.publishedAt,
            releaseNotes: notes,
            releaseURL: release.htmlURL,
            downloadURL: zipAsset.browserDownloadURL,
            sha256: sha256,
            ed25519Signature: nil,
            fileSizeBytes: zipAsset.size
        )
        return .updateAvailable(update)
    }

    private func selectPreferredMacOSZipAsset(from assets: [GitHubAssetDTO]) -> GitHubAssetDTO? {
        let zipAssets = assets.filter { $0.name.lowercased().hasSuffix(".zip") }
        #if arch(arm64)
        let preferredArch = "arm64"
        #else
        let preferredArch = "x86_64"
        #endif
        if let exact = zipAssets.first(where: { $0.name.lowercased().contains(preferredArch) }) {
            return exact
        }
        if let universal = zipAssets.first(where: { $0.name.lowercased().contains("universal") }) {
            return universal
        }
        return zipAssets.first
    }

    private func downloadFile(
        from url: URL,
        to destinationURL: URL,
        expectedBytes: Int64?,
        onProgress: @Sendable (Double) -> Void
    ) async throws {
        var request = URLRequest(url: url)
        request.cachePolicy = .reloadIgnoringLocalCacheData

        let (asyncBytes, response): (URLSession.AsyncBytes, URLResponse)
        do {
            (asyncBytes, response) = try await session.bytes(for: request)
        } catch {
            throw UpdateError.networkFailure(error.localizedDescription)
        }
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            let code = (response as? HTTPURLResponse)?.statusCode ?? -1
            throw UpdateError.networkFailure("Download HTTP \(code)")
        }
        if let finalURL = http.url, !UpdateSignatureVerifier.isTrustedDownloadURL(finalURL) {
            throw UpdateError.untrustedDownloadHost(finalURL.host ?? finalURL.absoluteString)
        }

        FileManager.default.createFile(atPath: destinationURL.path, contents: nil)
        let handle = try FileHandle(forWritingTo: destinationURL)
        defer { try? handle.close() }

        let totalBytes: Int64 = http.expectedContentLength > 0 ? http.expectedContentLength : (expectedBytes ?? -1)
        var writtenBytes: Int64 = 0
        var buffer = Data()
        buffer.reserveCapacity(64 * 1024)

        for try await byte in asyncBytes {
            buffer.append(byte)
            if buffer.count >= 64 * 1024 {
                try handle.write(contentsOf: buffer)
                writtenBytes += Int64(buffer.count)
                buffer.removeAll(keepingCapacity: true)
                if totalBytes > 0 {
                    onProgress(min(1.0, Double(writtenBytes) / Double(totalBytes)))
                }
            }
        }
        if !buffer.isEmpty {
            try handle.write(contentsOf: buffer)
            writtenBytes += Int64(buffer.count)
        }
        onProgress(1.0)
    }

    // MARK: - Private Bundle Extraction & Validation Helpers

    private func extractArchiveWithDitto(zipURL: URL, destinationDir: URL) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
        process.arguments = ["-x", "-k", zipURL.path, destinationDir.path]
        let stderrPipe = Pipe()
        process.standardError = stderrPipe
        do {
            try process.run()
            process.waitUntilExit()
        } catch {
            throw UpdateError.extractionFailed(error.localizedDescription)
        }
        guard process.terminationStatus == 0 else {
            let errData = stderrPipe.fileHandleForReading.readDataToEndOfFile()
            let errMsg = String(data: errData, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines)
            throw UpdateError.extractionFailed(errMsg?.isEmpty == false ? errMsg! : "exit status \(process.terminationStatus)")
        }
    }

    private func locateAppBundle(in directory: URL) throws -> URL {
        let contents = try FileManager.default.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        )
        if let direct = contents.first(where: { $0.pathExtension == "app" }) {
            return direct
        }
        // Check one level deeper in case the archive wrapped the app inside a release folder
        for child in contents {
            if let nested = try? FileManager.default.contentsOfDirectory(
                at: child,
                includingPropertiesForKeys: [.isDirectoryKey],
                options: [.skipsHiddenFiles]
            ), let app = nested.first(where: { $0.pathExtension == "app" }) {
                return app
            }
        }
        throw UpdateError.appBundleNotFoundInArchive
    }

    private func validateExtractedAppBundle(
        at appURL: URL,
        expectedBundleID: String,
        minimumVersion: AppVersion
    ) throws {
        guard let candidateBundle = Bundle(url: appURL),
              let candidateID = candidateBundle.bundleIdentifier else {
            throw UpdateError.appBundleNotFoundInArchive
        }
        guard candidateID == expectedBundleID else {
            throw UpdateError.bundleIdentifierMismatch(expected: expectedBundleID, actual: candidateID)
        }
        let rawVersion = (candidateBundle.infoDictionary?["CFBundleShortVersionString"] as? String) ?? ""
        if let candidateVersion = AppVersion(parsing: rawVersion), candidateVersion < minimumVersion {
            throw UpdateError.downgradeBlocked(current: minimumVersion.description, candidate: candidateVersion.description)
        }

        // Verify structural code-signature integrity (works for both Developer ID and ad-hoc signed bundles).
        var staticCode: SecStaticCode?
        let createStatus = SecStaticCodeCreateWithPath(appURL as CFURL, [], &staticCode)
        guard createStatus == errSecSuccess, let staticCode else {
            throw UpdateError.codeSignatureInvalid(createStatus)
        }
        let flags = SecCSFlags(rawValue: UInt32(kSecCSCheckNestedCode | kSecCSStrictValidate))
        let validityStatus = SecStaticCodeCheckValidity(staticCode, flags, nil)
        guard validityStatus == errSecSuccess else {
            throw UpdateError.codeSignatureInvalid(validityStatus)
        }
    }
}

/// High-level installation phases reported back to the coordinator UI.
public enum UpdateInstallStage: Sendable {
    case downloading
    case verifying
    case installing
}

// MARK: - Internal DTOs & Redirect Catcher

private final class NoRedirectDelegate: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest,
        completionHandler: @escaping (URLRequest?) -> Void
    ) {
        completionHandler(nil)
    }
}

private struct GitHubReleaseDTO: Decodable {
    let tagName: String
    let htmlURL: URL
    let body: String?
    let publishedAt: Date?
    let assets: [GitHubAssetDTO]

    enum CodingKeys: String, CodingKey {
        case tagName = "tag_name"
        case htmlURL = "html_url"
        case body
        case publishedAt = "published_at"
        case assets
    }
}

private struct GitHubAssetDTO: Decodable {
    let name: String
    let browserDownloadURL: URL
    let size: Int64?
    let digest: String?

    enum CodingKeys: String, CodingKey {
        case name
        case browserDownloadURL = "browser_download_url"
        case size
        case digest
    }
}
