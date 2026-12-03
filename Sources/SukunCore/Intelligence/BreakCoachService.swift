import Foundation
import FoundationModels

public struct BreakRecommendation: Sendable {
    public let exercise: Exercise
    public let fact: HealthFact
    public let coachingNote: String
    public let focusCue: String
    public let generatedByAI: Bool

    public init(
        exercise: Exercise,
        fact: HealthFact,
        coachingNote: String,
        focusCue: String,
        generatedByAI: Bool
    ) {
        self.exercise = exercise
        self.fact = fact
        self.coachingNote = coachingNote
        self.focusCue = focusCue
        self.generatedByAI = generatedByAI
    }
}

public struct CoachChatMessage: Identifiable, Equatable, Sendable {
    public enum Role: String, Codable, Sendable {
        case user
        case coach
    }

    public let id: UUID
    public let role: Role
    public var text: String
    public let timestamp: Date

    public init(id: UUID = UUID(), role: Role, text: String, timestamp: Date = Date()) {
        self.id = id
        self.role = role
        self.text = text
        self.timestamp = timestamp
    }
}

public struct BreakCoachContext: Sendable {
    public let kind: BreakKind
    public let reason: String
    public let stats: DailyErgonomicStats
    public let userNote: String
    public let workCategory: WorkAppCategory
    public let frontmostAppName: String?
    public let scheduleInsight: ScheduleInsight
    public let adaptationProfile: AdaptationProfile
    public let recentMeetingMinutes: Int
    public let rhythmSummary: WorkRhythmSummary?
    public let now: Date

    public init(
        kind: BreakKind,
        reason: String,
        stats: DailyErgonomicStats,
        userNote: String = "",
        workCategory: WorkAppCategory = .other,
        frontmostAppName: String? = nil,
        scheduleInsight: ScheduleInsight = .empty,
        adaptationProfile: AdaptationProfile = AdaptationProfile(),
        recentMeetingMinutes: Int = 0,
        rhythmSummary: WorkRhythmSummary? = nil,
        now: Date = Date()
    ) {
        self.kind = kind
        self.reason = reason
        self.stats = stats
        self.userNote = userNote
        self.workCategory = workCategory
        self.frontmostAppName = frontmostAppName
        self.scheduleInsight = scheduleInsight
        self.adaptationProfile = adaptationProfile
        self.recentMeetingMinutes = recentMeetingMinutes
        self.rhythmSummary = rhythmSummary
        self.now = now
    }
}

public struct CoachActionHandlers: Sendable {
    public let scheduleSummary: @Sendable () async -> String
    public let statsSummary: @Sendable () async -> String
    public let updateFocusNote: @Sendable (String) async -> String
    public let pauseMinutes: @Sendable (Int) async -> String
    public let prayerSummary: @Sendable () async -> String
    public let startStretchForRegion: @Sendable (BodyRegion) async -> String

    public init(
        scheduleSummary: @escaping @Sendable () async -> String,
        statsSummary: @escaping @Sendable () async -> String,
        updateFocusNote: @escaping @Sendable (String) async -> String,
        pauseMinutes: @escaping @Sendable (Int) async -> String,
        prayerSummary: @escaping @Sendable () async -> String = { "Prayer First reminders are not configured." },
        startStretchForRegion: @escaping @Sendable (BodyRegion) async -> String = { region in
            "Ready to stretch your \(region.displayName.lowercased())."
        }
    ) {
        self.scheduleSummary = scheduleSummary
        self.statsSummary = statsSummary
        self.updateFocusNote = updateFocusNote
        self.pauseMinutes = pauseMinutes
        self.prayerSummary = prayerSummary
        self.startStretchForRegion = startStretchForRegion
    }
}

public enum CoachAvailabilityState: Equatable, Sendable {
    case available
    case localOpenAI(provider: String, model: String)
    case unavailable(String)

    public var isAIReady: Bool {
        switch self {
        case .available, .localOpenAI: return true
        case .unavailable: return false
        }
    }

    public var label: String {
        switch self {
        case .available:
            return Loc.t("coach.statusAppleReady", fallback: "Apple Intelligence Ready")
        case .localOpenAI(let provider, let model):
            return Loc.f("coach.statusLocalReady", "\(provider) · \(model)", fallback: "Local AI Ready (\(provider) · \(model))")
        case .unavailable(let reason):
            let guided = Loc.t("coach.statusGuidedFallback", fallback: "Guided Coach (deterministic fallback)")
            return reason.isEmpty ? guided : "\(guided) — \(reason)"
        }
    }
}

// MARK: - Constrained @Generable Output Types

@Generable(description: "A safe desk-worker stretch prescription selected strictly from the verified catalog")
struct GeneratedBreakPrescription {
    @Guide(
        description: "Must be one of the verified exercise IDs matching the user's current ergonomic need and time window.",
        .anyOf([
            "chin-tucks",
            "lateral-neck-tilt",
            "scapular-retractions",
            "thoracic-chest-opener",
            "wrist-median-glide",
            "seated-thoracic-twist",
            "standing-lumbar-extension",
            "hip-flexor-lunge",
            "seated-figure-four",
            "calf-raise-ankle-pump",
            "standing-quad-stretch",
            "circulation-walk"
        ])
    )
    var exerciseId: String

    @Guide(description: "One calm, evidence-grounded sentence under 20 words tailored to their recent work, cognitive load, or meeting schedule.")
    var coachingNote: String

    @Guide(description: "One brief breath or posture cue under 12 words.")
    var focusCue: String
}

@Generable(description: "Classification and cognitive load for one indexed calendar title")
struct GeneratedIndexedEventInsight {
    @Guide(description: "Exact numeric index from the input list.")
    var index: Int

    @Guide(description: "meeting, focusBlock, or personalOrAway", .anyOf(["meeting", "focusBlock", "personalOrAway"]))
    var category: String

    @Guide(description: "Estimated focus intensity: light, standard, or highFocus", .anyOf(["light", "standard", "highFocus"]))
    var load: String
}

@Generable(description: "Batch classification of calendar titles for ergonomic break scheduling")
struct GeneratedEventBatch {
    @Guide(description: "Classification entry for each input event index.")
    var items: [GeneratedIndexedEventInsight]
}

// MARK: - Thread-safe Handler Relay for Persistent Coach Session

private actor CoachHandlersRelay {
    private var current: CoachActionHandlers?

    func update(_ handlers: CoachActionHandlers) {
        current = handlers
    }

    func scheduleSummary() async -> String {
        guard let current else { return "Schedule unavailable." }
        return await current.scheduleSummary()
    }

    func statsSummary() async -> String {
        guard let current else { return "Stats unavailable." }
        return await current.statsSummary()
    }

    func updateFocusNote(_ note: String) async -> String {
        guard let current else { return "Unable to save note." }
        return await current.updateFocusNote(note)
    }

    func pauseMinutes(_ minutes: Int) async -> String {
        guard let current else { return "Unable to pause reminders." }
        return await current.pauseMinutes(minutes)
    }

    func prayerSummary() async -> String {
        guard let current else { return "Prayer schedule unavailable." }
        return await current.prayerSummary()
    }

    func startStretch(for region: BodyRegion) async -> String {
        guard let current else { return "Unable to launch stretch." }
        return await current.startStretchForRegion(region)
    }
}

// MARK: - FoundationModels Tools

private struct InspectScheduleTool: Tool {
    let name = "inspectSchedule"
    let description = "Reads today's upcoming calendar meetings, focus blocks, and free gaps so you can plan breaks."
    let relay: CoachHandlersRelay

    @Generable
    struct Arguments {
        @Guide(description: "Reason for inspecting the schedule (brief phrase).")
        var purpose: String
    }

    func call(arguments: Arguments) async throws -> String {
        await relay.scheduleSummary()
    }
}

private struct InspectErgonomicStatsTool: Tool {
    let name = "inspectErgonomicStats"
    let description = "Reads today's active desk time, completed stretches, sitting bout, 7-day movement rhythm, and learned preferences."
    let relay: CoachHandlersRelay

    @Generable
    struct Arguments {
        @Guide(description: "What metric to check.")
        var detail: String
    }

    func call(arguments: Arguments) async throws -> String {
        await relay.statsSummary()
    }
}

private struct UpdateFocusNoteTool: Tool {
    let name = "updateFocusNote"
    let description = "Saves a short ergonomic focus or discomfort preference (for example 'sore lower back', 'wrist fatigue', or 'prefer seated stretches') so future recommendations adapt."
    let relay: CoachHandlersRelay

    @Generable
    struct Arguments {
        @Guide(description: "Concise note describing the area to focus on or constraint.")
        var note: String
    }

    func call(arguments: Arguments) async throws -> String {
        await relay.updateFocusNote(arguments.note)
    }
}

private struct PauseBreaksTool: Tool {
    let name = "pauseBreaks"
    let description = "Temporarily pauses stretch reminders for a specified number of minutes when the user says they are busy or in deep focus."
    let relay: CoachHandlersRelay

    @Generable
    struct Arguments {
        @Guide(description: "Duration to pause reminders in minutes.", .range(5...240))
        var minutes: Int
    }

    func call(arguments: Arguments) async throws -> String {
        await relay.pauseMinutes(arguments.minutes)
    }
}

private struct InspectPrayerScheduleTool: Tool {
    let name = "inspectPrayerSchedule"
    let description = "Reads today's Islamic prayer times (Fajr, Dhuhr, Asr, Maghrib, Isha), next prayer countdown, and completed prayers."
    let relay: CoachHandlersRelay

    @Generable
    struct Arguments {
        @Guide(description: "What prayer timing info to check.")
        var detail: String
    }

    func call(arguments: Arguments) async throws -> String {
        await relay.prayerSummary()
    }
}

private struct StartStretchForRegionTool: Tool {
    let name = "startStretchForRegion"
    let description = "Immediately launches a guided stretch or eye reset targeting a specific body region when the user asks to stretch right now."
    let relay: CoachHandlersRelay

    @Generable
    struct Arguments {
        @Guide(
            description: "Target body region to stretch immediately.",
            .anyOf(["neck", "shoulders", "chest", "wrists", "spine", "hips", "calves", "legs", "eyes"])
        )
        var region: String
    }

    func call(arguments: Arguments) async throws -> String {
        let parsed = BodyRegion(rawValue: arguments.region) ?? .neck
        return await relay.startStretch(for: parsed)
    }
}

// MARK: - BreakCoachService

@MainActor
public final class BreakCoachService {
    private static let recommendationInstructions = """
    You are a calm, concise workplace ergonomics coach. Pick one valid exerciseId from the Verified Catalog, obey seated-only constraints when active, keep coachingNote under 20 words, and never invent medical claims.
    """

    private static let recommendationCatalogPrefix: String = {
        let lines = ExerciseLibrary.exercises.map { ex in
            "- \(ex.id): \(ex.name) [region=\(ex.bodyRegion.rawValue), standing=\(ex.requiresStanding), \(ex.durationSeconds)s]"
        }.joined(separator: "\n")
        return "Verified Catalog:\n\(lines)"
    }()

    private var eventClassificationCache: [String: (EventClassification, EventLoad)] = [:]
    private var prewarmedRecommendationSession: LanguageModelSession?
    private var lastPrewarmedAt: Date?

    private let handlersRelay = CoachHandlersRelay()
    private let localAIClient: LocalAICoachClient
    private var coachChatSession: LanguageModelSession?
    private var coachTurnCount: Int = 0
    private let maxTurnsBeforeReset = 8

    public init(localAIClient: LocalAICoachClient = LocalAICoachClient()) {
        self.localAIClient = localAIClient
    }

    public func availabilityState() -> CoachAvailabilityState {
        let model = SystemLanguageModel.default
        switch model.availability {
        case .available:
            if !model.supportsLocale() {
                return .unavailable("On-device AI locale not supported")
            }
            return .available
        case .unavailable(.appleIntelligenceNotEnabled):
            return .unavailable("Apple Intelligence is turned off in System Settings")
        case .unavailable(.deviceNotEligible):
            return .unavailable("This Mac does not support Apple Intelligence")
        case .unavailable(.modelNotReady):
            return .unavailable("On-device model is downloading")
        case .unavailable:
            return .unavailable("On-device model currently unavailable")
        }
    }

    /// Resolves the active coach backend honoring `config.mode`:
    /// Apple Intelligence → Local OpenAI-compatible (127.0.0.1) → Guided Coach fallback.
    public func resolvedAvailability(
        config: LocalAICoachConfig,
        forceRefresh: Bool = false
    ) async -> CoachAvailabilityState {
        switch config.mode {
        case .guidedOnly:
            return .unavailable("")

        case .appleIntelligenceOnly:
            return availabilityState()

        case .localOpenAIOnly:
            if let server = await localAIClient.discover(config: config, forceRefresh: forceRefresh) {
                return .localOpenAI(provider: server.providerName, model: server.modelID)
            }
            return .unavailable(
                Loc.t("coach.localNotFound", fallback: "No local Ollama or LM Studio server detected on 127.0.0.1")
            )

        case .auto:
            let apple = availabilityState()
            if case .available = apple {
                return .available
            }
            if let server = await localAIClient.discover(config: config, forceRefresh: forceRefresh) {
                return .localOpenAI(provider: server.providerName, model: server.modelID)
            }
            return apple
        }
    }

    /// Explicitly probes loopback / custom OpenAI-compatible endpoints, bypassing the 30s cache.
    public func detectLocalAI(config: LocalAICoachConfig) async -> LocalAIDiscoveredServer? {
        await localAIClient.discover(config: config, forceRefresh: true)
    }

    /// Retains and prewarms a reusable single-turn recommendation session with the static exercise catalog prefix.
    public func prewarmSessionIfNeeded() {
        guard case .available = availabilityState() else { return }
        if prewarmedRecommendationSession != nil,
           let lastPrewarmedAt,
           Date().timeIntervalSince(lastPrewarmedAt) < 180 {
            return
        }
        lastPrewarmedAt = Date()
        let session = LanguageModelSession(
            model: .default,
            instructions: Self.recommendationInstructions
        )
        session.prewarm(promptPrefix: Prompt(Self.recommendationCatalogPrefix))
        prewarmedRecommendationSession = session
    }

    public func resetCoachConversation() {
        coachChatSession = nil
        coachTurnCount = 0
    }

    public func instantRecommendation(
        kind: BreakKind,
        reason: String,
        stats: DailyErgonomicStats,
        excludingExerciseID: String? = nil
    ) -> BreakRecommendation {
        let context = BreakCoachContext(kind: kind, reason: reason, stats: stats)
        return instantRecommendation(context: context, excludingExerciseID: excludingExerciseID)
    }

    public func instantRecommendation(
        context: BreakCoachContext,
        excludingExerciseID: String? = nil
    ) -> BreakRecommendation {
        let sittingMinutes = Int(context.stats.continuousSittingSeconds / 60)
        var excludedIDs = context.stats.recentExerciseIDs
        if let excludingExerciseID {
            excludedIDs.append(excludingExerciseID)
        }

        let guidance = AdaptiveBreakPolicy.evaluate(
            at: context.now,
            workCategory: context.workCategory,
            scheduleInsight: context.scheduleInsight,
            adaptationProfile: context.adaptationProfile,
            rhythmSummary: context.rhythmSummary,
            continuousSittingMinutes: sittingMinutes,
            recentMeetingMinutes: context.recentMeetingMinutes
        )

        let preferSeated = context.scheduleInsight.shouldPreferShortSeatedBreak
        let maxDuration = preferSeated ? 35 : nil
        let contextRegions = combinedPreferredRegions(for: context, guidance: guidance, useExploration: true)
        let avoided = context.adaptationProfile.avoidedExerciseIDs()

        let exercise = ExerciseLibrary.selectExercise(
            for: context.kind,
            recentIDs: excludedIDs,
            recentRegions: context.stats.recentRegions,
            continuousSittingMinutes: sittingMinutes,
            preferSeated: preferSeated,
            preferStanding: guidance.preferStanding,
            preferredRegions: contextRegions,
            avoidedIDs: avoided,
            maxDurationSeconds: maxDuration
        )
        let fact = HealthFactLibrary.fact(for: exercise.bodyRegion)
        return BreakRecommendation(
            exercise: exercise,
            fact: fact,
            coachingNote: smartFallbackNote(context: context, guidance: guidance, exercise: exercise),
            focusCue: exercise.safetyCue,
            generatedByAI: false
        )
    }

    public func alternativeRecommendation(
        after currentExerciseID: String,
        excludingIDs: Set<String>,
        reason: String = "Alternative movement"
    ) -> BreakRecommendation {
        let exercise = ExerciseLibrary.selectAlternativeExercise(
            after: currentExerciseID,
            excludingIDs: excludingIDs
        )
        let fact = HealthFactLibrary.fact(for: exercise.bodyRegion)
        return BreakRecommendation(
            exercise: exercise,
            fact: fact,
            coachingNote: reason,
            focusCue: exercise.safetyCue,
            generatedByAI: false
        )
    }

    public func recommendBreak(
        kind: BreakKind,
        reason: String,
        stats: DailyErgonomicStats,
        userNote: String,
        useAI: Bool
    ) async -> BreakRecommendation {
        let context = BreakCoachContext(
            kind: kind,
            reason: reason,
            stats: stats,
            userNote: userNote
        )
        return await recommendBreak(context: context, useAI: useAI)
    }

    public func recommendBreak(
        context: BreakCoachContext,
        useAI: Bool,
        localAIConfig: LocalAICoachConfig = LocalAICoachConfig()
    ) async -> BreakRecommendation {
        let sittingMinutes = Int(context.stats.continuousSittingSeconds / 60)
        let fallback = instantRecommendation(context: context)

        guard useAI, context.kind != .eyeReset2020, localAIConfig.mode != .guidedOnly else {
            return fallback
        }

        let appleAllowed = localAIConfig.mode == .auto || localAIConfig.mode == .appleIntelligenceOnly
        let appleReady = appleAllowed && availabilityState() == .available
        let localAllowed = localAIConfig.mode == .auto || localAIConfig.mode == .localOpenAIOnly
        var discoveredLocalServer: LocalAIDiscoveredServer?
        if !appleReady && localAllowed {
            discoveredLocalServer = await localAIClient.discover(config: localAIConfig)
        }
        guard appleReady || discoveredLocalServer != nil else {
            return fallback
        }

        let guidance = AdaptiveBreakPolicy.evaluate(
            at: context.now,
            workCategory: context.workCategory,
            scheduleInsight: context.scheduleInsight,
            adaptationProfile: context.adaptationProfile,
            rhythmSummary: context.rhythmSummary,
            continuousSittingMinutes: sittingMinutes,
            recentMeetingMinutes: context.recentMeetingMinutes
        )

        let preferSeated = context.scheduleInsight.shouldPreferShortSeatedBreak
        let candidateExercises = ExerciseLibrary.exercises.filter { ex in
            if preferSeated && (ex.requiresStanding || ex.durationSeconds > 35) {
                return false
            }
            if context.kind == .microStretch && ex.breakKind == .walkingBreak && sittingMinutes < 90 {
                return false
            }
            return true
        }
        let activeCandidates = candidateExercises.isEmpty ? ExerciseLibrary.exercises : candidateExercises
        let candidateIDs = Set(activeCandidates.map(\.id))

        let recentIDs = context.stats.recentExerciseIDs.suffix(4).joined(separator: ", ")
        let recentRegions = context.stats.recentRegions.suffix(4).map(\.rawValue).joined(separator: ", ")
        let favoredRegions = combinedPreferredRegions(for: context, guidance: guidance, useExploration: true).map(\.rawValue).joined(separator: ", ")
        let avoided = context.adaptationProfile.avoidedExerciseIDs().sorted().joined(separator: ", ")
        let noteText = context.userNote.trimmingCharacters(in: .whitespacesAndNewlines)
        let activeLoad = context.scheduleInsight.activeMeetingLoad ?? context.scheduleInsight.upcomingMaxLoad

        let calendarLine: String
        if let mins = context.scheduleInsight.minutesUntilNextMeeting,
           let title = context.scheduleInsight.nextMeetingTitle {
            if context.scheduleInsight.isMeetingMarathonImminent {
                calendarLine = "Next meeting '\(title)' in \(mins)m starts a \(context.scheduleInsight.upcomingMarathonMinutes)m block."
            } else {
                calendarLine = "Next meeting '\(title)' in \(mins)m."
            }
        } else if let banner = context.scheduleInsight.summaryBanner {
            calendarLine = banner
        } else {
            calendarLine = "No imminent meetings in the next hour."
        }

        let timePeriod = timeOfDayLabel(for: context.now)
        let appLabel = context.frontmostAppName.map { "\($0) (\(context.workCategory.displayName))" } ?? context.workCategory.displayName
        let constraintNote: String
        if preferSeated {
            constraintNote = "MUST be seated (standing=false) and <= 35s."
        } else if sittingMinutes >= 90 {
            constraintNote = "Standing or circulation-walk strongly encouraged after \(sittingMinutes)m sitting."
        } else if guidance.preferStanding {
            constraintNote = "Prefer standing exercise (standing=true) for post-lunch/circulation support."
        } else {
            constraintNote = "Seated or standing allowed."
        }

        let adaptiveCueLine = guidance.headlineReason ?? (guidance.activePlanBadges.isEmpty ? "Standard balanced cadence" : guidance.activePlanBadges.joined(separator: " · "))

        // Prefix matches `Self.recommendationCatalogPrefix` verbatim so the prewarmed KV cache hits.
        let fullPrompt = """
        \(Self.recommendationCatalogPrefix)

        Pick the best exerciseId for this moment.
        Trigger: \(context.reason) (\(context.kind.rawValue))
        Constraints: \(constraintNote)
        Adaptive plan: \(adaptiveCueLine)
        Time of day: \(timePeriod)
        Cognitive load: \(activeLoad.rawValue)\(guidance.preferDecompression ? " (prefer calming breath & upper-body tension release)" : "")
        Sitting streak: \(sittingMinutes)m · Completed today: \(context.stats.stretchesCompleted)
        Current work mode: \(appLabel)
        Schedule context: \(calendarLine)
        Preferred body focus: \(favoredRegions.isEmpty ? "balanced" : favoredRegions)
        Recently used (avoid repeating): \(recentIDs.isEmpty ? "none" : recentIDs)
        Recently stretched regions: \(recentRegions.isEmpty ? "none" : recentRegions)
        Disliked/swapped exercises (avoid): \(avoided.isEmpty ? "none" : avoided)
        User focus note: \(noteText.isEmpty ? "none" : noteText)
        """

        if appleReady {
            // Consume retained prewarmed session if ready, then immediately spin up a fresh prewarmed one for next time.
            let session: LanguageModelSession
            if let prewarmed = prewarmedRecommendationSession {
                session = prewarmed
                prewarmedRecommendationSession = nil
            } else {
                session = LanguageModelSession(
                    model: .default,
                    instructions: Self.recommendationInstructions
                )
            }
            defer {
                lastPrewarmedAt = nil
                prewarmSessionIfNeeded()
            }

            do {
                let response = try await session.respond(
                    to: Prompt(fullPrompt),
                    generating: GeneratedBreakPrescription.self,
                    options: GenerationOptions(temperature: 0.4)
                )
                let picked: Exercise
                if candidateIDs.contains(response.content.exerciseId),
                   let valid = ExerciseLibrary.exercise(withID: response.content.exerciseId) {
                    picked = valid
                } else {
                    picked = fallback.exercise
                }
                let matchedFact = HealthFactLibrary.fact(for: picked.bodyRegion)
                return BreakRecommendation(
                    exercise: picked,
                    fact: matchedFact,
                    coachingNote: response.content.coachingNote,
                    focusCue: response.content.focusCue,
                    generatedByAI: true
                )
            } catch {
                // Fall through to local OpenAI-compatible fallback if permitted.
            }
        }

        if localAllowed {
            let server: LocalAIDiscoveredServer?
            if let existing = discoveredLocalServer {
                server = existing
            } else {
                server = await localAIClient.discover(config: localAIConfig)
            }
            if let server {
                let jsonPrompt = """
                \(fullPrompt)

                Respond ONLY with a single JSON object (no extra text):
                {"exerciseId":"<id from Verified Catalog>","coachingNote":"<under 20 words>","focusCue":"<under 12 words>"}
                """
                if let rawReply = await localAIClient.chatCompletion(
                    server: server,
                    systemPrompt: Self.recommendationInstructions,
                    userPrompt: jsonPrompt,
                    temperature: 0.35,
                    maxTokens: 160
                ),
                   let parsed = LocalAICoachClient.parseBreakPrescriptionJSON(rawReply) {
                    let picked: Exercise
                    if candidateIDs.contains(parsed.exerciseId),
                       let valid = ExerciseLibrary.exercise(withID: parsed.exerciseId) {
                        picked = valid
                    } else {
                        picked = fallback.exercise
                    }
                    let matchedFact = HealthFactLibrary.fact(for: picked.bodyRegion)
                    return BreakRecommendation(
                        exercise: picked,
                        fact: matchedFact,
                        coachingNote: parsed.coachingNote,
                        focusCue: parsed.focusCue,
                        generatedByAI: true
                    )
                }
            }
        }

        return fallback
    }

    /// Classifies up to 12 uncached calendar events in a SINGLE batched on-device structured inference call.
    public func classifyEvents(_ events: [CalendarEventSummary], useAI: Bool) async -> [CalendarEventSummary] {
        guard !events.isEmpty else { return events }
        var updated = events
        let aiReady = useAI && availabilityState() == .available

        var uncachedIndices: [Int] = []
        for index in updated.indices {
            let cacheKey = "\(updated[index].id)|\(updated[index].title)"
            if let cached = eventClassificationCache[cacheKey] {
                updated[index].classification = cached.0
                updated[index].load = cached.1
            } else if !updated[index].title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                uncachedIndices.append(index)
            }
        }

        guard aiReady, !uncachedIndices.isEmpty else {
            return updated
        }

        let batchIndices = Array(uncachedIndices.prefix(12))
        let numberedTitles = batchIndices.enumerated().map { offset, eventIdx in
            let title = updated[eventIdx].title.trimmingCharacters(in: .whitespacesAndNewlines)
            return "\(offset): \"\(title)\""
        }.joined(separator: "\n")

        let taggingModel = SystemLanguageModel(useCase: .contentTagging)
        let session = LanguageModelSession(
            model: taggingModel,
            instructions: "Classify each numbered calendar title into category (meeting, focusBlock, personalOrAway) and load (light, standard, highFocus). Return one item per index."
        )

        do {
            let result = try await session.respond(
                to: "Classify these calendar entries:\n\(numberedTitles)",
                generating: GeneratedEventBatch.self,
                options: GenerationOptions(temperature: 0.2)
            )
            for item in result.content.items {
                guard item.index >= 0, item.index < batchIndices.count else { continue }
                let targetIndex = batchIndices[item.index]
                if let parsedCategory = EventClassification(rawValue: item.category) {
                    updated[targetIndex].classification = parsedCategory
                }
                if let parsedLoad = EventLoad(rawValue: item.load) {
                    updated[targetIndex].load = parsedLoad
                }
                let cacheKey = "\(updated[targetIndex].id)|\(updated[targetIndex].title)"
                eventClassificationCache[cacheKey] = (updated[targetIndex].classification, updated[targetIndex].load)
            }
        } catch {
            // Preserve deterministic heuristic classification on failure
        }

        if eventClassificationCache.count > 200 {
            eventClassificationCache.removeAll(keepingCapacity: true)
        }
        return updated
    }

    /// Generates an anti-guilt daily & 7-day movement reflection grounded strictly in local ergonomic history.
    public func summarizeDay(
        stats: DailyErgonomicStats,
        adaptation: AdaptationProfile = AdaptationProfile(),
        history: ErgonomicHistory? = nil,
        useAI: Bool,
        localAIConfig: LocalAICoachConfig = LocalAICoachConfig()
    ) async -> String {
        let activeHours = String(format: "%.1f", stats.activeDeskSecondsToday / 3600.0)
        let activeDays7 = history?.activeMovementDays(inLast: 7)
        let boutTotals7 = history?.sittingBoutTotals(inLast: 7)
        let under60Bouts = (boutTotals7?[.under30m] ?? 0) + (boutTotals7?[.between30And60m] ?? 0)
        let over60Bouts = boutTotals7?[.over60m] ?? 0

        let fallback: String
        if let activeDays7, activeDays7 > 0 {
            let boutNote = (under60Bouts + over60Bouts) > 0
                ? " (\(under60Bouts) shorter bouts vs \(over60Bouts) 60m+ bouts)"
                : ""
            fallback = "Today: \(stats.stretchesCompleted) stretches, \(stats.eyeResetsCompleted) eye resets, and \(stats.naturalBreaksCredited) away breaks across \(activeHours)h. You moved on \(activeDays7) of the last 7 days\(boutNote)."
        } else {
            fallback = "\(stats.stretchesCompleted) stretches, \(stats.eyeResetsCompleted) eye resets, and \(stats.naturalBreaksCredited) natural away breaks across \(activeHours)h of active desk time."
        }

        guard useAI, localAIConfig.mode != .guidedOnly else {
            return fallback
        }

        let dominantWork = adaptation.dominantWorkCategoryToday()?.displayName ?? "General Desk Work"
        let weeklyContext: String
        if let activeDays7 {
            weeklyContext = "Last 7 days: moved on \(activeDays7)/7 days, sitting bouts <60m: \(under60Bouts), sitting bouts 60m+: \(over60Bouts)."
        } else {
            weeklyContext = "Weekly history: just starting."
        }

        let prompt = """
        Write 1 warm, guilt-free sentence (under 26 words) reflecting on desk movement rhythm using only these facts:
        Today: \(activeHours)h active, \(stats.stretchesCompleted) stretches, \(stats.eyeResetsCompleted) eye resets, \(stats.naturalBreaksCredited) away breaks, longest sit \(Int(stats.longestSittingStreakSeconds / 60))m, work mode \(dominantWork).
        \(weeklyContext)
        Never mention streaks or guilt. Celebrate steady rhythm.
        """
        let systemPrompt = "You are a warm, calm, anti-guilt wellness coach. Keep responses brief and grounded strictly in the provided numbers."

        let appleAllowed = localAIConfig.mode == .auto || localAIConfig.mode == .appleIntelligenceOnly
        if appleAllowed, case .available = availabilityState() {
            do {
                let session = LanguageModelSession(
                    model: .default,
                    instructions: systemPrompt
                )
                let response = try await session.respond(to: prompt)
                let text = response.content.trimmingCharacters(in: .whitespacesAndNewlines)
                if !text.isEmpty {
                    return text
                }
            } catch {
                // Fall through to local OpenAI or Guided fallback.
            }
        }

        let localAllowed = localAIConfig.mode == .auto || localAIConfig.mode == .localOpenAIOnly
        if localAllowed, let server = await localAIClient.discover(config: localAIConfig) {
            if let text = await localAIClient.chatCompletion(
                server: server,
                systemPrompt: systemPrompt,
                userPrompt: prompt,
                temperature: 0.35,
                maxTokens: 90
            ), !text.isEmpty {
                return text
            }
        }

        return fallback
    }

    /// Non-streaming convenience wrapper around `askCoachStreaming`.
    public func askCoach(
        question: String,
        useAI: Bool,
        localAIConfig: LocalAICoachConfig = LocalAICoachConfig(),
        handlers: CoachActionHandlers
    ) async -> String {
        await askCoachStreaming(
            question: question,
            useAI: useAI,
            localAIConfig: localAIConfig,
            handlers: handlers,
            onPartialReply: { _ in }
        )
    }

    /// Multi-turn conversational Coach with retained `LanguageModelSession` transcript,
    /// live `streamResponse` token updates, tool calling (schedule, stats, prayer, focus note, pause, start stretch),
    /// optional local OpenAI-compatible fallback, and deterministic offline Guided Coach fallback.
    public func askCoachStreaming(
        question: String,
        useAI: Bool,
        localAIConfig: LocalAICoachConfig = LocalAICoachConfig(),
        handlers: CoachActionHandlers,
        onPartialReply: @MainActor (String) -> Void
    ) async -> String {
        let trimmed = question.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            let msg = "Ask about your schedule gaps, prayer times, sore areas, or tell me to pause reminders."
            onPartialReply(msg)
            return msg
        }

        await handlersRelay.update(handlers)

        let appleAllowed = localAIConfig.mode == .auto || localAIConfig.mode == .appleIntelligenceOnly
        if useAI, appleAllowed, case .available = availabilityState() {
            if coachChatSession == nil || coachTurnCount >= maxTurnsBeforeReset {
                coachChatSession = makeCoachChatSession()
                coachTurnCount = 0
            }

            if let session = coachChatSession {
                do {
                    let stream = session.streamResponse(
                        to: trimmed,
                        options: GenerationOptions(temperature: 0.3)
                    )
                    var latestText = ""
                    for try await snapshot in stream {
                        let partial = snapshot.content.trimmingCharacters(in: .whitespacesAndNewlines)
                        if !partial.isEmpty {
                            latestText = partial
                            onPartialReply(partial)
                        }
                    }
                    coachTurnCount += 1
                    if !latestText.isEmpty {
                        return latestText
                    }
                } catch {
                    // Reset session on context-window or transient failure so the next turn starts cleanly.
                    coachChatSession = nil
                    coachTurnCount = 0
                }
            }
        }

        let localAllowed = localAIConfig.mode == .auto || localAIConfig.mode == .localOpenAIOnly
        if useAI, localAllowed, let server = await localAIClient.discover(config: localAIConfig) {
            // Execute deterministic action commands (pause/focus note/start stretch) immediately if requested,
            // otherwise ground the local LLM reply in live schedule, stats, and prayer context.
            if let directActionReply = await tryDirectActionFallback(question: trimmed, handlers: handlers) {
                onPartialReply(directActionReply)
                return directActionReply
            }

            let schedule = await handlers.scheduleSummary()
            let stats = await handlers.statsSummary()
            let prayer = await handlers.prayerSummary()
            let groundedPrompt = """
            Live local context:
            - Schedule: \(schedule)
            - Ergonomic stats: \(stats)
            - Prayer times: \(prayer)

            User question: \(trimmed)
            """
            let systemPrompt = "You are Sukun's calm, anti-guilt macOS ergonomics and Prayer First coach. Answer in 1–2 concise sentences under 45 words grounded strictly in the provided local context."
            if let reply = await localAIClient.chatCompletion(
                server: server,
                systemPrompt: systemPrompt,
                userPrompt: groundedPrompt,
                temperature: 0.3,
                maxTokens: 120
            ) {
                onPartialReply(reply)
                return reply
            }
        }

        let fallback = await deterministicCoachFallback(question: trimmed, handlers: handlers)
        onPartialReply(fallback)
        return fallback
    }

    private func tryDirectActionFallback(
        question: String,
        handlers: CoachActionHandlers
    ) async -> String? {
        let lower = question.lowercased()
        if lower.contains("pause") || lower.contains("busy") || lower.contains("deep focus") || lower.contains("mute") {
            let mins = extractMinutes(from: lower) ?? 60
            return await handlers.pauseMinutes(mins)
        }
        let wantsActionNow = lower.contains("stretch") || lower.contains("relief") || lower.contains("start") || lower.contains("reset") || lower.contains("now")
        if wantsActionNow, let region = detectBodyRegion(in: lower) {
            return await handlers.startStretchForRegion(region)
        }
        return nil
    }

    private func makeCoachChatSession() -> LanguageModelSession {
        let scheduleTool = InspectScheduleTool(relay: handlersRelay)
        let statsTool = InspectErgonomicStatsTool(relay: handlersRelay)
        let noteTool = UpdateFocusNoteTool(relay: handlersRelay)
        let pauseTool = PauseBreaksTool(relay: handlersRelay)
        let prayerTool = InspectPrayerScheduleTool(relay: handlersRelay)
        let stretchTool = StartStretchForRegionTool(relay: handlersRelay)

        return LanguageModelSession(
            model: .default,
            tools: [scheduleTool, statsTool, noteTool, pauseTool, prayerTool, stretchTool],
            instructions: """
            You are Sukun's built-in macOS wellness, ergonomics, and Prayer First coach.
            Use tools whenever the user asks about their calendar (inspectSchedule), today's stats or rhythm (inspectErgonomicStats), prayer times (inspectPrayerSchedule), mentions physical discomfort/preferences (updateFocusNote), asks to pause reminders (pauseBreaks), or asks to start a stretch/eye reset right now (startStretchForRegion).
            Reply in 1–2 calm, helpful, anti-guilt sentences under 45 words.
            """
        )
    }

    private func deterministicCoachFallback(
        question: String,
        handlers: CoachActionHandlers
    ) async -> String {
        let lower = question.lowercased()

        // 1. Prayer First queries
        let prayerKeywords = ["prayer", "namaz", "vakat", "fajr", "dhuhr", "asr", "maghrib", "isha", "dhikr"]
        if prayerKeywords.contains(where: { lower.contains($0) }) {
            return await handlers.prayerSummary()
        }

        // 2. Pause / busy commands
        if lower.contains("pause") || lower.contains("busy") || lower.contains("deep focus") || lower.contains("mute") {
            let mins = extractMinutes(from: lower) ?? 60
            return await handlers.pauseMinutes(mins)
        }

        // 3. Direct stretch / eye relief launch
        let wantsActionNow = lower.contains("stretch") || lower.contains("relief") || lower.contains("start") || lower.contains("reset") || lower.contains("now")
        if wantsActionNow, let region = detectBodyRegion(in: lower) {
            return await handlers.startStretchForRegion(region)
        }

        // 4. Calendar / schedule queries
        if lower.contains("schedule") || lower.contains("calendar") || lower.contains("meeting") || lower.contains("afternoon") || lower.contains("gap") {
            return await handlers.scheduleSummary()
        }

        // 5. Stats / rhythm queries
        if lower.contains("stat") || lower.contains("today") || lower.contains("progress") || lower.contains("habit") || lower.contains("rhythm") {
            return await handlers.statsSummary()
        }

        // 6. Focus / discomfort note update
        let bodyKeywords = ["neck", "back", "wrist", "shoulder", "hip", "leg", "calf", "eye", "seated", "standing", "sore", "stiff", "tight", "pain"]
        if bodyKeywords.contains(where: { lower.contains($0) }) {
            return await handlers.updateFocusNote(question)
        }

        return await handlers.scheduleSummary()
    }

    private func detectBodyRegion(in lowerText: String) -> BodyRegion? {
        if lowerText.contains("eye") { return .eyes }
        if lowerText.contains("neck") { return .neck }
        if lowerText.contains("wrist") || lowerText.contains("hand") { return .wrists }
        if lowerText.contains("shoulder") { return .shoulders }
        if lowerText.contains("chest") { return .chest }
        if lowerText.contains("back") || lowerText.contains("spine") || lowerText.contains("lumbar") { return .spine }
        if lowerText.contains("hip") || lowerText.contains("glute") { return .hips }
        if lowerText.contains("calf") || lowerText.contains("calves") || lowerText.contains("ankle") { return .calves }
        if lowerText.contains("leg") || lowerText.contains("quad") { return .legs }
        return nil
    }

    private func extractMinutes(from text: String) -> Int? {
        let tokens = text.split(whereSeparator: { !$0.isNumber && !$0.isLetter })
        for (idx, rawToken) in tokens.enumerated() {
            let token = String(rawToken)
            let digits = token.prefix(while: { $0.isNumber })
            guard !digits.isEmpty, let value = Int(digits) else { continue }
            let attachedSuffix = String(token.dropFirst(digits.count))
            let unitToken = attachedSuffix.isEmpty
                ? (idx + 1 < tokens.count ? String(tokens[idx + 1]) : "")
                : attachedSuffix
            if unitToken.hasPrefix("h") {
                return min(240, max(15, value * 60))
            }
            return min(240, max(5, value))
        }
        return nil
    }

    private func combinedPreferredRegions(
        for context: BreakCoachContext,
        guidance: AdaptiveBreakGuidance,
        useExploration: Bool
    ) -> [BodyRegion] {
        var regions: [BodyRegion] = []
        let noteLower = context.userNote.lowercased()
        if noteLower.contains("neck") { regions.append(.neck) }
        if noteLower.contains("wrist") || noteLower.contains("hand") { regions.append(.wrists) }
        if noteLower.contains("back") || noteLower.contains("spine") || noteLower.contains("lumbar") { regions.append(.spine) }
        if noteLower.contains("shoulder") { regions.append(.shoulders) }
        if noteLower.contains("chest") { regions.append(.chest) }
        if noteLower.contains("hip") { regions.append(.hips) }
        if noteLower.contains("calf") || noteLower.contains("calves") { regions.append(.calves) }
        if noteLower.contains("leg") { regions.append(.legs) }

        // Science-backed adaptive priorities (post-meeting decompression, post-lunch circulation, peak-focus recovery)
        for r in guidance.priorityRegions where !regions.contains(r) {
            regions.append(r)
        }

        let hour = Calendar.current.component(.hour, from: context.now)
        let activeLoad = context.scheduleInsight.activeMeetingLoad ?? context.scheduleInsight.upcomingMaxLoad
        let banditRegions = context.adaptationProfile.contextualPreferredRegions(
            forHour: hour,
            workCategory: context.workCategory,
            eventLoad: activeLoad,
            limit: 3,
            useExploration: useExploration
        )
        for r in banditRegions where !regions.contains(r) {
            regions.append(r)
        }

        for r in context.workCategory.preferredRegions where !regions.contains(r) {
            regions.append(r)
        }
        for r in context.adaptationProfile.topPreferredRegions(limit: 2) where !regions.contains(r) {
            regions.append(r)
        }
        return regions
    }

    private func smartFallbackNote(
        context: BreakCoachContext,
        guidance: AdaptiveBreakGuidance,
        exercise: Exercise
    ) -> String {
        if context.scheduleInsight.isMeetingMarathonImminent {
            return "Prep before your \(context.scheduleInsight.upcomingMarathonMinutes)m meeting block with \(exercise.name)."
        }
        if context.scheduleInsight.shouldPreferShortSeatedBreak, let mins = context.scheduleInsight.minutesUntilNextMeeting {
            return "Quick \(exercise.durationSeconds)s seated reset — \(mins)m before your next call."
        }
        if let headline = guidance.headlineReason {
            return headline
        }
        switch context.workCategory {
        case .codingAndWriting:
            return "Counter \(context.workCategory.displayName.lowercased()) posture with a quick \(exercise.bodyRegion.displayName.lowercased()) release."
        case .videoOrComms:
            return "Unwind from calls and open your posture with \(exercise.name)."
        default:
            return context.reason
        }
    }

    private func timeOfDayLabel(for date: Date) -> String {
        let hour = Calendar.current.component(.hour, from: date)
        switch hour {
        case 5..<12: return "Morning"
        case 12..<17: return "Afternoon"
        case 17..<22: return "Evening"
        default: return "Night"
        }
    }
}
