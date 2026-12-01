import Foundation
import SukunCore
import Testing

private struct SeededRandomGenerator: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64) {
        self.state = seed == 0 ? 0x9E37_79B9_7F4A_7C15 : seed
    }

    mutating func next() -> UInt64 {
        state = state &* 6364136223846793005 &+ 1442695040888963407
        return state
    }
}

@Suite("ExerciseLibrary & Integrations")
struct ExerciseAndIntegrationTests {
    @Test("Exercise selection rotates body regions and promotes walking at 90+ sitting min")
    func exerciseSelection() {
        let first = ExerciseLibrary.selectExercise(
            for: .microStretch,
            recentIDs: [],
            recentRegions: [],
            continuousSittingMinutes: 30
        )
        let second = ExerciseLibrary.selectExercise(
            for: .microStretch,
            recentIDs: [first.id],
            recentRegions: [first.bodyRegion],
            continuousSittingMinutes: 60
        )
        #expect(first.id != second.id)
        #expect(first.bodyRegion != second.bodyRegion)

        let walk = ExerciseLibrary.selectExercise(
            for: .microStretch,
            recentIDs: [],
            recentRegions: [],
            continuousSittingMinutes: 95
        )
        #expect(walk.breakKind == .walkingBreak)
    }

    @Test("Context-aware exercise selection honors preferred region priority, avoided IDs, and short seated gaps")
    func contextAwareExerciseSelection() {
        let wristPick = ExerciseLibrary.selectExercise(
            for: .microStretch,
            recentIDs: [],
            recentRegions: [],
            continuousSittingMinutes: 30,
            preferSeated: true,
            preferredRegions: [.wrists, .neck],
            avoidedIDs: [],
            maxDurationSeconds: 30
        )
        #expect(wristPick.bodyRegion == .wrists)
        #expect(!wristPick.requiresStanding)
        #expect(wristPick.durationSeconds <= 30)

        let avoidingPick = ExerciseLibrary.selectExercise(
            for: .microStretch,
            recentIDs: [],
            recentRegions: [],
            continuousSittingMinutes: 30,
            preferSeated: true,
            preferredRegions: [.wrists, .neck],
            avoidedIDs: ["wrist-median-glide"]
        )
        #expect(avoidingPick.id != "wrist-median-glide")

        // Even when all exercises are in recentIDs, avoidedIDs remain excluded
        let allIDs = ExerciseLibrary.exercises.map(\.id)
        let tierFallbackAvoid = ExerciseLibrary.selectExercise(
            for: .microStretch,
            recentIDs: allIDs,
            recentRegions: BodyRegion.allCases,
            continuousSittingMinutes: 30,
            avoidedIDs: ["neck-side-tilt", "chin-tucks"]
        )
        #expect(tierFallbackAvoid.id != "neck-side-tilt")
        #expect(tierFallbackAvoid.id != "chin-tucks")
    }

    @Test("Alternative exercise selection always switches away from current exercise and cycles through library")
    func alternativeExerciseCycling() {
        var current = ExerciseLibrary.walkingBreak
        var seen: Set<String> = [current.id]
        for _ in 0..<(ExerciseLibrary.exercises.count - 1) {
            let next = ExerciseLibrary.selectAlternativeExercise(after: current.id, excludingIDs: seen)
            #expect(next.id != current.id)
            #expect(!seen.contains(next.id))
            seen.insert(next.id)
            current = next
        }
        #expect(seen.count == ExerciseLibrary.exercises.count)

        let wrapped = ExerciseLibrary.selectAlternativeExercise(after: current.id, excludingIDs: seen)
        #expect(wrapped.id != current.id)
    }

    @Test("HealthFactLibrary provides deterministic, region-specific facts for every BodyRegion")
    func healthFactLibraryCoverage() {
        var uniqueIDs = Set<String>()
        for region in BodyRegion.allCases {
            let fact = HealthFactLibrary.fact(for: region)
            #expect(!fact.category.isEmpty)
            #expect(!fact.text.isEmpty)
            #expect(!fact.source.isEmpty)
            uniqueIDs.insert(fact.id)
        }
        #expect(uniqueIDs.count == BodyRegion.allCases.count)
    }

    @Test("WorkContextProbe categorizes IDEs, comms, browsers, and unknown bundle IDs")
    func workContextCategorization() {
        #expect(WorkContextProbe.categorize(bundleIdentifier: "com.apple.dt.Xcode") == .codingAndWriting)
        #expect(WorkContextProbe.categorize(bundleIdentifier: "com.microsoft.VSCode") == .codingAndWriting)
        #expect(WorkContextProbe.categorize(bundleIdentifier: "com.microsoft.teams2") == .videoOrComms)
        #expect(WorkContextProbe.categorize(bundleIdentifier: "com.apple.Safari") == .readingOrBrowsing)
        #expect(WorkContextProbe.categorize(bundleIdentifier: "com.figma.Desktop") == .designOrCreative)
        #expect(WorkContextProbe.categorize(bundleIdentifier: nil) == .other)
    }

    @Test("EventKit heuristic classification uses whole-word boundaries and avoids substring false positives")
    func eventKitHeuristicWordBoundaries() {
        #expect(EventKitCalendarService.heuristicClassification(for: "Architecture Walkthrough") == .meeting)
        #expect(EventKitCalendarService.heuristicClassification(for: "Breakout Room Planning") == .meeting)
        #expect(EventKitCalendarService.heuristicClassification(for: "Laptop Provisioning") == .meeting)
        #expect(EventKitCalendarService.heuristicClassification(for: "Lunch with Sara") == .personalOrAway)
        #expect(EventKitCalendarService.heuristicClassification(for: "Morning Walk") == .personalOrAway)
        #expect(EventKitCalendarService.heuristicClassification(for: "Out of Office - Zurich") == .personalOrAway)
        #expect(EventKitCalendarService.heuristicClassification(for: "Deep Work: Compiler") == .focusBlock)
        #expect(EventKitCalendarService.heuristicClassification(for: "No Meetings Afternoon") == .focusBlock)
    }

    @Test("AdaptationProfile learns favored regions, avoided exercises, and dominant work mode")
    func adaptationProfileLearning() throws {
        var profile = AdaptationProfile()
        profile.recordActiveWork(category: .codingAndWriting, seconds: 600, dateKey: "2026-11-25")
        #expect(profile.dominantWorkCategoryToday() == .codingAndWriting)

        profile.recordOutcome(.completed, exerciseID: "wrist-median-glide", bodyRegion: .wrists, hour: 14)
        profile.recordOutcome(.completed, exerciseID: "chin-tucks", bodyRegion: .neck, hour: 14)
        #expect(profile.topPreferredRegions(limit: 2).contains(.wrists))

        profile.recordOutcome(.swappedAnother, exerciseID: "standing-quad-stretch", bodyRegion: .legs, hour: 14)
        profile.recordOutcome(.swappedAnother, exerciseID: "standing-quad-stretch", bodyRegion: .legs, hour: 14)
        #expect(profile.avoidedExerciseIDs().contains("standing-quad-stretch"))

        let encoded = try JSONEncoder().encode(profile)
        let decoded = try JSONDecoder().decode(AdaptationProfile.self, from: encoded)
        #expect(decoded == profile)
    }

    @Test("Contextual Bandit learns context-specific pacing, Thompson-sampled region preferences, and decodes legacy JSON")
    func contextualBanditLearningAndLegacyDecode() throws {
        var profile = AdaptationProfile()

        // Morning coding during high focus: repeated skips/snoozes -> calmer pacing (>1.15x)
        for _ in 0..<5 {
            profile.recordContextualOutcome(
                .skipped,
                exerciseID: "standing-quad-stretch",
                bodyRegion: .legs,
                hour: 10,
                workCategory: .codingAndWriting,
                eventLoad: .highFocus
            )
        }
        let highFocusMult = profile.contextualIntervalMultiplier(
            forHour: 10,
            workCategory: .codingAndWriting,
            eventLoad: .highFocus
        )
        #expect(highFocusMult >= 1.15)

        // Afternoon comms: strong completions on wrists & neck -> crisp pacing (<=1.0x)
        for _ in 0..<6 {
            profile.recordContextualOutcome(
                .completed,
                exerciseID: "wrist-median-glide",
                bodyRegion: .wrists,
                hour: 15,
                workCategory: .videoOrComms,
                eventLoad: .standard
            )
            profile.recordContextualOutcome(
                .swappedAnother,
                exerciseID: "standing-quad-stretch",
                bodyRegion: .legs,
                hour: 15,
                workCategory: .videoOrComms,
                eventLoad: .standard
            )
        }
        let afternoonMult = profile.contextualIntervalMultiplier(
            forHour: 15,
            workCategory: .videoOrComms,
            eventLoad: .standard
        )
        #expect(afternoonMult <= 1.0)

        // Posterior mean & Thompson sampling should strongly prefer .wrists over .legs
        let deterministicTop = profile.contextualPreferredRegions(
            forHour: 15,
            workCategory: .videoOrComms,
            eventLoad: .standard,
            limit: 3,
            useExploration: false
        )
        #expect(deterministicTop.first == .wrists)
        #expect(!deterministicTop.contains(.legs))

        var rng = SeededRandomGenerator(seed: 42)
        var wristWins = 0
        for _ in 0..<40 {
            let sampled = profile.contextualPreferredRegions(
                forHour: 15,
                workCategory: .videoOrComms,
                eventLoad: .standard,
                limit: 2,
                useExploration: true,
                using: &rng
            )
            if sampled.contains(.wrists) { wristWins += 1 }
        }
        #expect(wristWins >= 28)

        let insights = profile.contextualInsights(limit: 4)
        #expect(insights.count == 2)
        #expect(insights.contains { $0.topRegions.contains(.wrists) })

        // Verify legacy pre-Phase 3 JSON decodes seamlessly without contextual bandit fields
        let legacyJSON = """
        {
            "hourlyStats": {},
            "exerciseAffinity": { "chin-tucks": 1.2 },
            "regionAffinity": { "neck": 0.9 },
            "appCategorySecondsToday": {},
            "lastTrackedDateKey": "2026-11-25",
            "totalCompletions": 3,
            "totalSnoozes": 1,
            "totalSkips": 0,
            "totalSwaps": 0
        }
        """.data(using: .utf8)!
        let decodedLegacy = try JSONDecoder().decode(AdaptationProfile.self, from: legacyJSON)
        #expect(decodedLegacy.totalCompletions == 3)
        #expect(decodedLegacy.contextualPacingBandit.isEmpty)
        #expect(decodedLegacy.contextualRegionBandit.isEmpty)
    }

    @MainActor
    @Test("BreakCoachService honors EventLoad.highFocus, routes prayer/stretch coach tools, and grounds reflections in 7-day history")
    func breakCoachPhase3DeterministicFlows() async {
        let coach = BreakCoachService()
        var stats = DailyErgonomicStats(dateKey: DailyErgonomicStats.makeDateKey(for: Date()))
        stats.activeDeskSecondsToday = 7200
        stats.continuousSittingSeconds = 1800
        stats.longestSittingStreakSeconds = 2100
        stats.stretchesCompleted = 3
        stats.eyeResetsCompleted = 2
        stats.naturalBreaksCredited = 1

        let highFocusInsight = ScheduleInsight(
            nextMeetingTitle: "Deep Work Architecture",
            minutesUntilNextMeeting: 25,
            upcomingMarathonMinutes: 0,
            isMeetingMarathonImminent: false,
            availableGapMinutes: 25,
            meetingsAheadCount: 1,
            summaryBanner: nil,
            activeMeetingLoad: .highFocus,
            upcomingMaxLoad: .highFocus
        )
        let highFocusContext = BreakCoachContext(
            kind: .microStretch,
            reason: "30 min of continuous desk work",
            stats: stats,
            workCategory: .codingAndWriting,
            scheduleInsight: highFocusInsight
        )
        let rec = coach.instantRecommendation(context: highFocusContext)
        #expect(rec.coachingNote.lowercased().contains("high-focus"))

        // Streaming fallback routing for prayer, stretch launch, eye relief, and pause
        actor Tracker {
            var prayedQueried = false
            var launchedRegions: [BodyRegion] = []
            var pausedMinutes: Int?
            func markPrayer() { prayedQueried = true }
            func recordRegion(_ r: BodyRegion) { launchedRegions.append(r) }
            func recordPause(_ m: Int) { pausedMinutes = m }
        }
        let tracker = Tracker()
        let handlers = CoachActionHandlers(
            scheduleSummary: { "Free afternoon." },
            statsSummary: { "3 stretches today." },
            updateFocusNote: { "Saved \($0)" },
            pauseMinutes: { mins in
                await tracker.recordPause(mins)
                return "Paused for \(mins)m."
            },
            prayerSummary: {
                await tracker.markPrayer()
                return "Next prayer: Asr in 22m."
            },
            startStretchForRegion: { region in
                await tracker.recordRegion(region)
                return "Started \(region.displayName) stretch."
            }
        )

        var streamedSnapshots: [String] = []
        let prayerReply = await coach.askCoachStreaming(
            question: "When is the next prayer?",
            useAI: false,
            handlers: handlers
        ) { partial in
            streamedSnapshots.append(partial)
        }
        #expect(prayerReply.contains("Asr"))
        #expect(!streamedSnapshots.isEmpty)
        #expect(await tracker.prayedQueried == true)

        let neckReply = await coach.askCoach(question: "Stretch my neck now", useAI: false, handlers: handlers)
        #expect(neckReply.contains("Neck"))

        let eyeReply = await coach.askCoach(question: "Eye relief", useAI: false, handlers: handlers)
        #expect(eyeReply.contains("Eyes"))

        let pauseReply = await coach.askCoach(question: "Busy 30m", useAI: false, handlers: handlers)
        #expect(pauseReply.contains("30"))

        #expect(await tracker.launchedRegions == [.neck, .eyes])
        #expect(await tracker.pausedMinutes == 30)

        // 7-day history-grounded reflection
        var history = ErgonomicHistory()
        var day1 = stats
        day1.recordSittingBout(durationSeconds: 1500)
        history.upsert(stats: day1)
        let reflection = await coach.summarizeDay(stats: day1, history: history, useAI: false)
        #expect(reflection.contains("1 of the last 7 days"))
        #expect(reflection.contains("shorter bouts"))
    }

    @Test("Microsoft Graph presence and calendar JSON decode cleanly")
    func microsoftGraphDecoding() throws {
        let presenceJSON = """
        {
            "availability": "Busy",
            "activity": "InACall"
        }
        """.data(using: .utf8)!

        let presence = try MicrosoftGraphService.decodePresence(from: presenceJSON)
        #expect(presence.availability == "Busy")
        #expect(presence.activity == "InACall")
        #expect(presence.isInCallOrBusy == true)

        let calendarJSON = """
        {
            "value": [
                {
                    "id": "evt-1",
                    "subject": "Architecture Sync",
                    "start": { "dateTime": "2026-11-25T10:00:00.0000000", "timeZone": "UTC" },
                    "end": { "dateTime": "2026-11-25T10:30:00.0000000", "timeZone": "UTC" },
                    "isAllDay": false,
                    "showAs": "busy",
                    "isCancelled": false
                },
                {
                    "id": "evt-2",
                    "subject": "Lunch Break",
                    "start": { "dateTime": "2026-11-25T12:00:00Z", "timeZone": "UTC" },
                    "end": { "dateTime": "2026-11-25T12:30:00Z", "timeZone": "UTC" },
                    "isAllDay": false,
                    "showAs": "busy",
                    "isCancelled": false
                },
                {
                    "id": "evt-3",
                    "subject": "Cancelled Sync",
                    "start": { "dateTime": "2026-11-25T14:00:00Z", "timeZone": "UTC" },
                    "end": { "dateTime": "2026-11-25T14:30:00Z", "timeZone": "UTC" },
                    "isAllDay": false,
                    "showAs": "busy",
                    "isCancelled": true
                }
            ]
        }
        """.data(using: .utf8)!

        let events = try MicrosoftGraphService.decodeCalendarEvents(from: calendarJSON)
        #expect(events.count == 2)
        #expect(events[0].classification == .meeting)
        #expect(events[0].source == .microsoftOutlook)
        #expect(events[1].classification == .personalOrAway)
    }

    @Test("SSOConfiguration resolves explicit overrides and trims whitespace cleanly")
    func ssoConfigurationResolution() {
        #expect(SSOConfiguration.effectiveMSClientID(userOverride: " 1234-abcd ") == "1234-abcd")
        #expect(SSOConfiguration.effectiveMSTenantID(userOverride: "contoso.com") == "contoso.com")
        #expect(SSOConfiguration.effectiveMSTenantID(userOverride: "   ") == "common")
        #expect(SSOConfiguration.effectiveMSTenantID(userOverride: " common ") == "common")
    }

    @Test("PKCE pair generates URL-safe verifier and challenge")
    func pkceGeneration() {
        let pair = PKCEPair.generate()
        #expect(pair.codeVerifier.count >= 43)
        #expect(!pair.codeChallenge.contains("+"))
        #expect(!pair.codeChallenge.contains("/"))
        #expect(!pair.codeChallenge.contains("="))
    }

    @MainActor
    @Test("OAuth2 form encoding escapes '+' as %2B and callback validation enforces CSRF state")
    func oauthFormEncodingAndCallbackValidation() throws {
        let formBody = OAuth2PKCEClient.formURLEncodedBody([
            "refresh_token": "abc+def/ghi=",
            "grant_type": "refresh_token"
        ])
        let encoded = String(data: try #require(formBody), encoding: .utf8) ?? ""
        #expect(encoded.contains("abc%2Bdef"))
        #expect(!encoded.contains("+"))

        let validURL = URL(string: "sukun://auth?code=abc-123&state=expected-csrf-token")!
        let code = try OAuth2PKCEClient.extractValidatedAuthCode(from: validURL, expectedState: "expected-csrf-token")
        #expect(code == "abc-123")

        let mismatchedURL = URL(string: "sukun://auth?code=abc-123&state=wrong-token")!
        #expect(throws: OAuth2Error.invalidState) {
            _ = try OAuth2PKCEClient.extractValidatedAuthCode(from: mismatchedURL, expectedState: "expected-csrf-token")
        }

        let missingStateURL = URL(string: "sukun://auth?code=abc-123")!
        #expect(throws: OAuth2Error.invalidState) {
            _ = try OAuth2PKCEClient.extractValidatedAuthCode(from: missingStateURL, expectedState: "expected-csrf-token")
        }
    }

    @MainActor
    @Test("Privacy probes do not crash when Info.plist usage descriptions are absent in test bundle")
    func privacyProbesFailSafelyWithoutUsageDescriptions() async {
        let focusProbe = FocusStatusProbe()
        if !focusProbe.isUsageDescriptionConfigured {
            #expect(focusProbe.authorizationStatus == .restricted)
            #expect(focusProbe.isFocused() == false)
            let requested = await focusProbe.requestAuthorizationIfNeeded()
            #expect(requested == .restricted)
        }

        let calendarService = EventKitCalendarService()
        if !calendarService.isUsageDescriptionConfigured {
            #expect(calendarService.hasReadAccess == false)
            let granted = await calendarService.requestFullAccess()
            #expect(granted == false)
        }
    }

    @Test("All exercises resolve exact timed phases including scaled minHold durations")
    func exercisePhasesResolution() {
        let all = ExerciseLibrary.exercises + [ExerciseLibrary.eyeReset]
        for exercise in all {
            #expect(!exercise.phases.isEmpty)
            let defaultPhases = exercise.resolvedPhases(forTotalSeconds: exercise.durationSeconds)
            let defaultSum = defaultPhases.reduce(0) { $0 + $1.durationSeconds }
            #expect(defaultSum == exercise.durationSeconds)

            let scaled45 = exercise.resolvedPhases(forTotalSeconds: 45)
            #expect(scaled45.reduce(0) { $0 + $1.durationSeconds } == 45)

            let scaled15 = exercise.resolvedPhases(forTotalSeconds: 15)
            #expect(scaled15.reduce(0) { $0 + $1.durationSeconds } == 15)
        }
    }

    @Test("BreathCadence samples inhale, top-off, hold, and exhale smoothly")
    func breathCadenceSampling() {
        let calmStart = BreathCadence.resonance446.sample(at: 0.0)
        let calmHold = BreathCadence.resonance446.sample(at: 6.0)
        let calmExhale = BreathCadence.resonance446.sample(at: 11.0)
        #expect(calmStart.stage == .inhale)
        #expect(calmStart.openness == 0.0)
        #expect(calmHold.stage == .hold)
        #expect(calmHold.openness == 1.0)
        #expect(calmExhale.stage == .exhale)
        #expect(calmExhale.openness > 0.0 && calmExhale.openness < 1.0)

        let sighIn = BreathCadence.physiologicalSigh.sample(at: 1.5)
        let sighTop = BreathCadence.physiologicalSigh.sample(at: 3.0)
        let sighOut = BreathCadence.physiologicalSigh.sample(at: 6.0)
        #expect(sighIn.stage == .inhale)
        #expect(sighTop.stage == .topOffInhale)
        #expect(sighOut.stage == .exhale)
    }

    @Test("ErgonomicPreferences decodes legacy JSON safely with calm defaults and ignores removed Google fields")
    func ergonomicPreferencesBackwardCompatibility() throws {
        let legacyJSON = """
        {
            "isEnabled": true,
            "microBreakIntervalMinutes": 25,
            "useGoogleCalendar": true,
            "googleClientId": "old-client-id"
        }
        """.data(using: .utf8)!
        let decoded = try JSONDecoder().decode(ErgonomicPreferences.self, from: legacyJSON)
        #expect(decoded.microBreakIntervalMinutes == 25)
        #expect(decoded.voiceCoachEnabled == false)
        #expect(decoded.breathCadence == .resonance446)
        #expect(decoded.calmTimerMode == false)
        #expect(decoded.autoEscalateToFullScreen == false)
        #expect(decoded.hasCompletedOnboarding == true)

        let fresh = ErgonomicPreferences()
        #expect(fresh.autoEscalateToFullScreen == false)
        #expect(fresh.hasCompletedOnboarding == false)
    }
}
