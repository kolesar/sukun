import CoreGraphics
import Foundation
import Testing
@testable import SukunCore

// MARK: - Mock HTTP Transport for Local AI Coach Tests

private actor MockLocalAIHTTPTransport: LocalAIHTTPTransport {
    typealias Handler = @Sendable (URLRequest) throws -> (Data, Int)
    private let handler: Handler
    private(set) var requestCount: Int = 0
    private(set) var requestedURLs: [String] = []

    init(handler: @escaping Handler) {
        self.handler = handler
    }

    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        requestCount += 1
        let urlString = request.url?.absoluteString ?? ""
        requestedURLs.append(urlString)
        let (data, status) = try handler(request)
        let url = request.url ?? URL(string: "http://127.0.0.1:11434/v1/models")!
        let response = HTTPURLResponse(
            url: url,
            statusCode: status,
            httpVersion: "HTTP/1.1",
            headerFields: ["Content-Type": "application/json"]
        )!
        return (data, response)
    }

    func totalRequests() -> Int { requestCount }
}

@Suite("Sukun Cross-Platform Parity & Feature Verification")
struct FeatureParityTests {

    // MARK: - 1. Shared Lottie Motion Pipeline

    @Test("Motion manifest resolves and decodes all 13 bundled Lottie exercise animations")
    func motionCatalogLoadsAllThirteenAssets() {
        let catalog = MotionAssetCatalog.shared
        let allExercises = ExerciseLibrary.exercises + [ExerciseLibrary.eyeReset]
        #expect(allExercises.count == 13)
        let manifest = catalog.manifest()
        #expect(manifest.version >= 1)

        for exercise in allExercises {
            let entry = manifest.exercises[exercise.id]
            #expect(entry != nil, "Missing manifest entry for \(exercise.id)")
            #expect(entry?.reducedMotionFrame == 0.55)

            let loaded = catalog.asset(for: exercise.id)
            #expect(loaded != nil, "Failed to decode Lottie JSON for \(exercise.id)")
            #expect((loaded?.composition.layers.count ?? 0) > 0, "Zero layers in \(exercise.id)")
            #expect((loaded?.composition.width ?? 0) > 0)
            #expect((loaded?.composition.height ?? 0) > 0)
            #expect((loaded?.composition.outPoint ?? 0) > (loaded?.composition.inPoint ?? 0))
        }
    }

    @Test("LottieAnimatedValue interpolates smoothly across keyframes and clamps bounds")
    func lottieKeyframeInterpolation() {
        let anim = LottieAnimatedValue.keyframes([
            LottieKeyframe(frame: 0, start: [0, 10], end: [100, 30]),
            LottieKeyframe(frame: 100, start: [100, 30], end: [100, 30])
        ])

        let startPt = anim.point(at: 0)
        #expect(abs(startPt.x - 0) < 0.001)
        #expect(abs(startPt.y - 10) < 0.001)

        let midPt = anim.point(at: 50)
        // Smoothstep at t=0.5 equals 0.5 exactly.
        #expect(abs(midPt.x - 50) < 0.001)
        #expect(abs(midPt.y - 20) < 0.001)

        let endPt = anim.point(at: 120)
        #expect(abs(endPt.x - 100) < 0.001)
        #expect(abs(endPt.y - 30) < 0.001)
    }

    // MARK: - 2. Community Locale Override Folder & Localization Hygiene

    @Test("SukunLocalizer merges valid community locale overrides and ignores invalid JSON or empty values")
    func communityLocaleOverrideDirectory() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("sukun-locale-test-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        // Valid English override with one real override and one empty value (must be ignored).
        let enOverride: [String: String] = [
            "app.tagline": "Community Custom Tagline",
            "app.name": "   "
        ]
        let enData = try JSONEncoder().encode(enOverride)
        try enData.write(to: tempDir.appendingPathComponent("strings.en.json"))

        // Malformed Bosnian override file (must not break bundled Bosnian strings).
        try "{ broken json".data(using: .utf8)!.write(to: tempDir.appendingPathComponent("strings.bs.json"))

        let localizer = SukunLocalizer(userCatalogDirectory: tempDir)
        localizer.apply(preferenceCode: "en")
        #expect(localizer.string("app.tagline") == "Community Custom Tagline")
        #expect(localizer.string("app.name") == "Sukun")

        localizer.apply(preferenceCode: "bs")
        #expect(localizer.string("prayer.dhuhr") == "Podne")

        // Now fix Bosnian override and verify reloadCatalogs() picks up the change.
        let bsOverride = try JSONEncoder().encode(["hud.startStretch": "Kreni odmah"])
        try bsOverride.write(to: tempDir.appendingPathComponent("strings.bs.json"))
        localizer.reloadCatalogs()
        #expect(localizer.string("hud.startStretch") == "Kreni odmah")
        #expect(localizer.string("prayer.fajr") == "Zora")
    }

    @Test("All 10 localization catalogs contain macOS-native copy with zero Windows leftovers and clean Bosnian pacing")
    func localizationCatalogMacOSHygiene() {
        let localizer = SukunLocalizer(userCatalogDirectory: nil)
        let forbiddenSubstrings = [
            "%LOCALAPPDATA%",
            "SHQueryUserNotificationState",
            ".NET 8",
            "WPF",
            "Windows Registry",
            "Win32"
        ]

        for code in AppLanguages.supportedCodes {
            localizer.apply(preferenceCode: code)
            let aboutSubtitle = localizer.string("about.subtitle")
            let privacyBody = localizer.string("about.privacyBody")
            let localesHint = localizer.string("about.localesPathHint")
            for forbidden in forbiddenSubstrings {
                #expect(!aboutSubtitle.contains(forbidden), "Found '\(forbidden)' in \(code) about.subtitle")
                #expect(!privacyBody.contains(forbidden), "Found '\(forbidden)' in \(code) about.privacyBody")
                #expect(!localesHint.contains(forbidden), "Found '\(forbidden)' in \(code) about.localesPathHint")
            }
            // Verify v1.3.1 action keys exist across all 10 languages.
            #expect(!localizer.string("hud.startStretch").isEmpty)
            #expect(!localizer.string("hud.chooseAnother").isEmpty)
            #expect(!localizer.string("hud.remindIn5m").isEmpty)
            #expect(!localizer.string("hud.skipThisBreak").isEmpty)
            #expect(!localizer.string("hud.collapse").isEmpty)
            #expect(!localizer.string("hud.expand").isEmpty)
            #expect(!localizer.string("prayerHud.markPrayed").isEmpty)
            #expect(!localizer.string("prayerHud.remindIn15m").isEmpty)
            #expect(!localizer.string("prayerHud.dismiss").isEmpty)
        }

        // Verify Bosnian calf-raise-ankle-pump timing was fixed from 2s to 4s.
        localizer.apply(preferenceCode: "bs")
        let calfInstructions = localizer.string("exercise.calf-raise-ankle-pump.instructions")
        #expect(calfInstructions.contains("4"))
    }

    // MARK: - 3. Prayer Window Progress & .prayerReady Status Icon State

    @Test("ResolvedPrayerEntry.windowElapsedProgress clamps cleanly across window boundaries")
    func prayerWindowElapsedProgress() {
        let start = Date(timeIntervalSince1970: 1_700_000_000)
        let end = start.addingTimeInterval(3600) // 60 minutes
        let entry = ResolvedPrayerEntry(
            prayer: .dhuhr,
            officialStart: start,
            effectiveTime: start,
            windowEnd: end,
            ruleApplied: .standard,
            wasClampedToValidWindow: false,
            isDaylightSavingTime: false
        )

        #expect(entry.windowElapsedProgress(at: start.addingTimeInterval(-300)) == 0.0)
        #expect(entry.windowElapsedProgress(at: start) == 0.0)
        #expect(abs(entry.windowElapsedProgress(at: start.addingTimeInterval(1800)) - 0.5) < 0.0001)
        #expect(entry.windowElapsedProgress(at: end) == 1.0)
        #expect(entry.windowElapsedProgress(at: end.addingTimeInterval(300)) == 1.0)
    }

    @Test("PrayerStatusSnapshot.isPrayerReadyForStatusIcon reflects active, imminent, completed, and disabled states")
    func prayerReadyStatusIconLogic() {
        let now = Date()
        let entry = ResolvedPrayerEntry(
            prayer: .asr,
            officialStart: now.addingTimeInterval(-600),
            effectiveTime: now.addingTimeInterval(-600),
            windowEnd: now.addingTimeInterval(3600),
            ruleApplied: .standard,
            wasClampedToValidWindow: false,
            isDaylightSavingTime: false
        )

        var prefs = PrayerPreferences()
        prefs.isEnabled = false
        prefs.prePrayerReminderMinutes = 10

        let activeSnapshot = PrayerStatusSnapshot(
            currentWindow: entry,
            nextPrayer: nil,
            timeUntilNextPrayer: nil,
            timeRemainingInCurrentWindow: 3600,
            currentWindowProgress: 0.15,
            completedPrayersToday: []
        )
        // Disabled -> false
        #expect(!activeSnapshot.isPrayerReadyForStatusIcon(preferences: prefs))

        // Enabled + active uncompleted obligatory prayer -> true
        prefs.isEnabled = true
        #expect(activeSnapshot.isPrayerReadyForStatusIcon(preferences: prefs))

        // Completed active prayer -> false
        let completedSnapshot = PrayerStatusSnapshot(
            currentWindow: entry,
            nextPrayer: nil,
            timeUntilNextPrayer: nil,
            timeRemainingInCurrentWindow: 3600,
            currentWindowProgress: 0.15,
            completedPrayersToday: [.asr]
        )
        #expect(!completedSnapshot.isPrayerReadyForStatusIcon(preferences: prefs))

        // Imminent next prayer within prePrayerReminderMinutes -> true
        let imminentSnapshot = PrayerStatusSnapshot(
            currentWindow: nil,
            nextPrayer: entry,
            timeUntilNextPrayer: 8 * 60,
            timeRemainingInCurrentWindow: nil,
            currentWindowProgress: 0,
            completedPrayersToday: []
        )
        #expect(imminentSnapshot.isPrayerReadyForStatusIcon(preferences: prefs))

        // Distant next prayer outside prePrayerReminderMinutes -> false
        let distantSnapshot = PrayerStatusSnapshot(
            currentWindow: nil,
            nextPrayer: entry,
            timeUntilNextPrayer: 45 * 60,
            timeRemainingInCurrentWindow: nil,
            currentWindowProgress: 0,
            completedPrayersToday: []
        )
        #expect(!distantSnapshot.isPrayerReadyForStatusIcon(preferences: prefs))
    }

    // MARK: - 4. Local OpenAI-Compatible AI Coach & Backward-Compatible Preferences

    @Test("LocalAICoachClient normalizes endpoints, filters non-chat models, and ranks chat families")
    func localAIModelSelectionAndNormalization() {
        #expect(LocalAICoachClient.normalizedBaseURL(from: "http://127.0.0.1:11434")?.absoluteString == "http://127.0.0.1:11434/v1")
        #expect(LocalAICoachClient.normalizedBaseURL(from: "127.0.0.1:1234/v1/chat/completions")?.absoluteString == "http://127.0.0.1:1234/v1")
        #expect(LocalAICoachClient.normalizedBaseURL(from: "ftp://example.com") == nil)
        #expect(LocalAICoachClient.normalizedBaseURL(from: "   ") == nil)

        #expect(!LocalAICoachClient.isLikelyChatModel("nomic-embed-text:latest"))
        #expect(!LocalAICoachClient.isLikelyChatModel("whisper-large-v3"))
        #expect(!LocalAICoachClient.isLikelyChatModel("flux-schnell"))
        #expect(LocalAICoachClient.isLikelyChatModel("llama3.2:3b"))

        let mixedModels = ["nomic-embed-text", "whisper-small", "mistral:7b", "llama3.2:3b"]
        #expect(LocalAICoachClient.selectBestChatModel(from: mixedModels) == "llama3.2:3b")
        #expect(LocalAICoachClient.selectBestChatModel(from: mixedModels, preferred: "mistral") == "mistral:7b")
        #expect(LocalAICoachClient.selectBestChatModel(from: ["nomic-embed-text", "bge-m3"]) == nil)
    }

    @Test("LocalAICoachClient discovers loopback server, caches for 30s, and parses fenced JSON prescriptions")
    func localAIDiscoveryCachingAndPrescriptionParsing() async {
        let transport = MockLocalAIHTTPTransport { request in
            let path = request.url?.absoluteString ?? ""
            if path.contains("11434/v1/models") {
                let json = #"{"data":[{"id":"nomic-embed-text"},{"id":"qwen2.5:3b"}]}"#
                return (Data(json.utf8), 200)
            }
            if path.contains("11434/v1/chat/completions") {
                let content = #"```json\n{"exerciseId":"chin-tucks","coachingNote":"Ease neck load after steady coding.","focusCue":"Lengthen the back of your neck gently."}\n```"#
                let json = "{\"choices\":[{\"message\":{\"content\":\"\(content.replacingOccurrences(of: "\"", with: "\\\""))\"}}]}"
                return (Data(json.utf8), 200)
            }
            return (Data(), 404)
        }

        let client = LocalAICoachClient(transport: transport, cacheTTLSeconds: 30)
        let config = LocalAICoachConfig(mode: .localOpenAIOnly)
        let t0 = Date(timeIntervalSince1970: 1_700_000_000)

        let first = await client.discover(config: config, forceRefresh: false, now: t0)
        #expect(first?.providerName == "Ollama")
        #expect(first?.modelID == "qwen2.5:3b")
        let countAfterFirst = await transport.totalRequests()
        #expect(countAfterFirst == 1)

        // Second call within 30s must hit cache (0 additional HTTP requests).
        let second = await client.discover(config: config, forceRefresh: false, now: t0.addingTimeInterval(10))
        #expect(second == first)
        let countAfterSecond = await transport.totalRequests()
        #expect(countAfterSecond == 1)

        // forceRefresh bypasses cache.
        _ = await client.discover(config: config, forceRefresh: true, now: t0.addingTimeInterval(12))
        let countAfterForced = await transport.totalRequests()
        #expect(countAfterForced == 2)

        // Parse fenced JSON prescription directly.
        let fenced = """
        ```json
        {"exerciseId": "chin-tucks", "coachingNote": "Relax your jaw.", "focusCue": "Glide chin softly back."}
        ```
        """
        let parsed = LocalAICoachClient.parseBreakPrescriptionJSON(fenced)
        #expect(parsed?.exerciseId == "chin-tucks")
        #expect(parsed?.coachingNote == "Relax your jaw.")
        #expect(parsed?.focusCue == "Glide chin softly back.")
    }

    @Test("BreakCoachService honors Guided Only mode and Local OpenAI-compatible recommendations")
    @MainActor
    func breakCoachServiceModesAndLocalFallback() async {
        // 1. Guided-only mode reports honest deterministic fallback label and never calls network.
        let failingTransport = MockLocalAIHTTPTransport { _ in
            throw URLError(.cannotConnectToHost)
        }
        let offlineCoach = BreakCoachService(localAIClient: LocalAICoachClient(transport: failingTransport))
        let guidedState = await offlineCoach.resolvedAvailability(
            config: LocalAICoachConfig(mode: .guidedOnly),
            forceRefresh: true
        )
        #expect(!guidedState.isAIReady)
        #expect(guidedState.label.localizedCaseInsensitiveContains("Guided"))

        // 2. Local OpenAI-compatible server produces AI-generated BreakRecommendation.
        let workingTransport = MockLocalAIHTTPTransport { request in
            let urlStr = request.url?.absoluteString ?? ""
            if urlStr.hasSuffix("/models") {
                return (Data(#"{"data":[{"id":"llama3.2:3b"}]}"#.utf8), 200)
            }
            if urlStr.hasSuffix("/chat/completions") {
                let response = """
                {"choices":[{"message":{"content":"{\\"exerciseId\\":\\"scapular-retractions\\",\\"coachingNote\\":\\"Open your chest after back-to-back calls.\\",\\"focusCue\\":\\"Draw shoulder blades softly down and back.\\"}"}}]}
                """
                return (Data(response.utf8), 200)
            }
            return (Data(), 404)
        }

        let localCoach = BreakCoachService(localAIClient: LocalAICoachClient(transport: workingTransport))
        let localConfig = LocalAICoachConfig(mode: .localOpenAIOnly)
        let localState = await localCoach.resolvedAvailability(config: localConfig, forceRefresh: true)
        #expect(localState == .localOpenAI(provider: "Ollama", model: "llama3.2:3b"))
        #expect(localState.isAIReady)

        let context = BreakCoachContext(
            kind: .microStretch,
            reason: "45 min focused work",
            stats: DailyErgonomicStats(dateKey: "2026-12-03")
        )
        let rec = await localCoach.recommendBreak(context: context, useAI: true, localAIConfig: localConfig)
        #expect(rec.generatedByAI)
        #expect(rec.exercise.id == "scapular-retractions")
        #expect(rec.coachingNote.contains("Open your chest"))
    }

    @Test("ErgonomicPreferences decodes legacy JSON without local AI fields and round-trips new fields")
    func preferencesLocalAIBackwardCompatibility() throws {
        // Legacy payload missing localAICoachMode, localAIEndpointURL, localAIModelName.
        let legacyJSON = Data(#"{"isEnabled":true,"stretchIntervalMinutes":45}"#.utf8)
        let decoded = try JSONDecoder().decode(ErgonomicPreferences.self, from: legacyJSON)
        #expect(decoded.localAICoachMode == .auto)
        #expect(decoded.localAIEndpointURL == "")
        #expect(decoded.localAIModelName == "")

        var updated = decoded
        updated.localAICoachMode = .localOpenAIOnly
        updated.localAIEndpointURL = "http://127.0.0.1:1234/v1"
        updated.localAIModelName = "qwen2.5:3b"

        let roundTripped = try JSONDecoder().decode(
            ErgonomicPreferences.self,
            from: JSONEncoder().encode(updated)
        )
        #expect(roundTripped.localAICoachMode == .localOpenAIOnly)
        #expect(roundTripped.localAIEndpointURL == "http://127.0.0.1:1234/v1")
        #expect(roundTripped.localAIModelName == "qwen2.5:3b")
        #expect(roundTripped.localAICoachConfig == LocalAICoachConfig(
            mode: .localOpenAIOnly,
            customEndpointURL: "http://127.0.0.1:1234/v1",
            preferredModel: "qwen2.5:3b"
        ))
    }
}
