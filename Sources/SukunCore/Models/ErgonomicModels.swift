import Foundation

public enum BodyRegion: String, CaseIterable, Codable, Sendable {
    case neck
    case shoulders
    case chest
    case wrists
    case spine
    case hips
    case legs
    case calves
    case eyes
    case cardio

    public var displayName: String {
        switch self {
        case .neck: return "Neck"
        case .shoulders: return "Shoulders"
        case .chest: return "Chest & Upper Back"
        case .wrists: return "Wrists & Forearms"
        case .spine: return "Spine & Lower Back"
        case .hips: return "Hips"
        case .legs: return "Legs"
        case .calves: return "Calves & Ankles"
        case .eyes: return "Eyes & Blink"
        case .cardio: return "Circulation Walk"
        }
    }

    public var sfSymbol: String {
        switch self {
        case .neck: return "figure.mind.and.body"
        case .shoulders: return "figure.arms.open"
        case .chest: return "lungs.fill"
        case .wrists: return "hand.raised.fingers.spread.fill"
        case .spine: return "figure.flexibility"
        case .hips: return "figure.strengthtraining.functional"
        case .legs: return "figure.stand"
        case .calves: return "shoeprints.fill"
        case .eyes: return "eye.fill"
        case .cardio: return "figure.walk"
        }
    }
}

public enum BreakKind: String, Codable, Sendable {
    case eyeReset2020
    case microStretch
    case walkingBreak

    public var title: String {
        switch self {
        case .eyeReset2020: return "20-20-20 Eye Reset"
        case .microStretch: return "Micro-Stretch Break"
        case .walkingBreak: return "Standing & Movement Reset"
        }
    }
}

public enum ExerciseSide: String, Codable, Hashable, Sendable {
    case neutral
    case right
    case left
    case transition

    public var badgeLabel: String? {
        switch self {
        case .neutral: return nil
        case .right: return "RIGHT SIDE"
        case .left: return "LEFT SIDE"
        case .transition: return "SWITCH"
        }
    }
}

public struct ExercisePhase: Identifiable, Codable, Hashable, Sendable {
    public let id: String
    public let headline: String
    public let cue: String
    public let durationSeconds: Int
    public let side: ExerciseSide
    public let speechCue: String?

    public init(
        id: String,
        headline: String,
        cue: String,
        durationSeconds: Int,
        side: ExerciseSide = .neutral,
        speechCue: String? = nil
    ) {
        self.id = id
        self.headline = headline
        self.cue = cue
        self.durationSeconds = max(1, durationSeconds)
        self.side = side
        self.speechCue = speechCue
    }
}

public struct Exercise: Identifiable, Codable, Hashable, Sendable {
    public let id: String
    public let name: String
    public let bodyRegion: BodyRegion
    public let breakKind: BreakKind
    public let durationSeconds: Int
    public let instructions: String
    public let safetyCue: String
    public let evidenceTag: String
    public let emoji: String
    public let requiresStanding: Bool
    public let phases: [ExercisePhase]

    enum CodingKeys: String, CodingKey {
        case id, name, bodyRegion, breakKind, durationSeconds, instructions, safetyCue, evidenceTag, emoji, requiresStanding, phases
    }

    public init(
        id: String,
        name: String,
        bodyRegion: BodyRegion,
        breakKind: BreakKind,
        durationSeconds: Int,
        instructions: String,
        safetyCue: String,
        evidenceTag: String,
        emoji: String,
        requiresStanding: Bool,
        phases: [ExercisePhase] = []
    ) {
        self.id = id
        self.name = name
        self.bodyRegion = bodyRegion
        self.breakKind = breakKind
        self.durationSeconds = durationSeconds
        self.instructions = instructions
        self.safetyCue = safetyCue
        self.evidenceTag = evidenceTag
        self.emoji = emoji
        self.requiresStanding = requiresStanding
        self.phases = phases
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        name = try container.decode(String.self, forKey: .name)
        bodyRegion = try container.decode(BodyRegion.self, forKey: .bodyRegion)
        breakKind = try container.decode(BreakKind.self, forKey: .breakKind)
        durationSeconds = try container.decode(Int.self, forKey: .durationSeconds)
        instructions = try container.decode(String.self, forKey: .instructions)
        safetyCue = try container.decode(String.self, forKey: .safetyCue)
        evidenceTag = try container.decode(String.self, forKey: .evidenceTag)
        emoji = try container.decode(String.self, forKey: .emoji)
        requiresStanding = try container.decode(Bool.self, forKey: .requiresStanding)
        phases = try container.decodeIfPresent([ExercisePhase].self, forKey: .phases) ?? []
    }

    public func resolvedPhases(forTotalSeconds totalSeconds: Int) -> [ExercisePhase] {
        let safeTotal = max(1, totalSeconds)
        guard !phases.isEmpty else {
            return [
                ExercisePhase(
                    id: "\(id)-hold",
                    headline: name,
                    cue: instructions,
                    durationSeconds: safeTotal,
                    side: .neutral,
                    speechCue: "\(name). \(instructions)"
                )
            ]
        }

        let baseSum = max(1, phases.reduce(0) { $0 + $1.durationSeconds })
        if baseSum == safeTotal {
            return phases
        }

        let scale = Double(safeTotal) / Double(baseSum)
        var scaled = phases.map { phase in
            let minDuration = (phase.side == .transition && safeTotal >= 15) ? 2 : 1
            let raw = max(minDuration, Int((Double(phase.durationSeconds) * scale).rounded()))
            return ExercisePhase(
                id: phase.id,
                headline: phase.headline,
                cue: phase.cue,
                durationSeconds: raw,
                side: phase.side,
                speechCue: phase.speechCue
            )
        }

        var diff = safeTotal - scaled.reduce(0) { $0 + $1.durationSeconds }
        let nonTransitions = scaled.indices.filter { scaled[$0].side != .transition }
        let adjustPool = nonTransitions.isEmpty ? Array(scaled.indices) : nonTransitions
        var cursor = 0
        while diff != 0 && !adjustPool.isEmpty {
            if diff < 0 && adjustPool.allSatisfy({ scaled[$0].durationSeconds <= 1 }) {
                break
            }
            let idx = adjustPool[cursor % adjustPool.count]
            let current = scaled[idx]
            if diff > 0 {
                scaled[idx] = ExercisePhase(
                    id: current.id,
                    headline: current.headline,
                    cue: current.cue,
                    durationSeconds: current.durationSeconds + 1,
                    side: current.side,
                    speechCue: current.speechCue
                )
                diff -= 1
            } else if current.durationSeconds > 1 {
                scaled[idx] = ExercisePhase(
                    id: current.id,
                    headline: current.headline,
                    cue: current.cue,
                    durationSeconds: current.durationSeconds - 1,
                    side: current.side,
                    speechCue: current.speechCue
                )
                diff += 1
            }
            cursor += 1
            if cursor > adjustPool.count * 240 { break }
        }
        return scaled
    }
}

public enum BreathStage: String, Sendable {
    case inhale
    case topOffInhale
    case hold
    case exhale

    public var label: String {
        switch self {
        case .inhale: return "Breathe in gently"
        case .topOffInhale: return "Second sip in"
        case .hold: return "Soft hold"
        case .exhale: return "Long slow exhale"
        }
    }
}

public struct BreathSample: Equatable, Sendable {
    public let stage: BreathStage
    public let openness: Double
    public let stageProgress: Double

    public init(stage: BreathStage, openness: Double, stageProgress: Double) {
        self.stage = stage
        self.openness = openness
        self.stageProgress = stageProgress
    }
}

public enum BreathCadence: String, CaseIterable, Codable, Sendable {
    case resonance446
    case physiologicalSigh

    public var displayName: String {
        switch self {
        case .resonance446: return "Calm Resonance (4-4-6)"
        case .physiologicalSigh: return "Physiological Sigh"
        }
    }

    public var shortLabel: String {
        switch self {
        case .resonance446: return "4-4-6 Calm"
        case .physiologicalSigh: return "Physio Sigh"
        }
    }

    public var cycleDuration: TimeInterval {
        switch self {
        case .resonance446: return 14.0
        case .physiologicalSigh: return 9.0
        }
    }

    public func sample(at elapsed: TimeInterval) -> BreathSample {
        let period = cycleDuration
        let rem = elapsed.truncatingRemainder(dividingBy: period)
        let t = rem < 0 ? rem + period : rem

        func smoothstep(_ x: Double) -> Double {
            let c = min(1.0, max(0.0, x))
            return c * c * (3.0 - 2.0 * c)
        }

        switch self {
        case .resonance446:
            if t < 4.0 {
                let p = t / 4.0
                return BreathSample(stage: .inhale, openness: smoothstep(p), stageProgress: p)
            } else if t < 8.0 {
                let p = (t - 4.0) / 4.0
                return BreathSample(stage: .hold, openness: 1.0, stageProgress: p)
            } else {
                let p = (t - 8.0) / 6.0
                return BreathSample(stage: .exhale, openness: 1.0 - smoothstep(p), stageProgress: p)
            }

        case .physiologicalSigh:
            if t < 2.5 {
                let p = t / 2.5
                return BreathSample(stage: .inhale, openness: 0.72 * smoothstep(p), stageProgress: p)
            } else if t < 3.5 {
                let p = (t - 2.5) / 1.0
                return BreathSample(stage: .topOffInhale, openness: 0.72 + 0.28 * smoothstep(p), stageProgress: p)
            } else {
                let p = (t - 3.5) / 5.5
                return BreathSample(stage: .exhale, openness: 1.0 - smoothstep(p), stageProgress: p)
            }
        }
    }
}

public struct HealthFact: Identifiable, Codable, Hashable, Sendable {
    public let id: String
    public let category: String
    public let text: String
    public let source: String

    public init(id: String, category: String, text: String, source: String) {
        self.id = id
        self.category = category
        self.text = text
        self.source = source
    }
}

public enum SoundTheme: String, CaseIterable, Codable, Sendable {
    case gentleChime
    case glassBell
    case subtleTap
    case systemGlass

    public var displayName: String {
        switch self {
        case .gentleChime: return "Gentle Chime"
        case .glassBell: return "Soft Bell"
        case .subtleTap: return "Minimal Tap"
        case .systemGlass: return "macOS Glass"
        }
    }
}

public struct ErgonomicPreferences: Codable, Equatable, Sendable {
    public var isEnabled: Bool = true
    public var weekdaysOnly: Bool = true
    public var respectWorkHours: Bool = true
    public var startHour: Int = 8
    public var endHour: Int = 18

    /// Evidence-based musculoskeletal & cardiometabolic default: 30 minutes active sitting.
    public var microBreakIntervalMinutes: Int = 30
    /// Minimum hold / break duration in seconds.
    public var minHoldSeconds: Int = 30
    /// 20-20-20 visual hygiene interval (minutes of active screen work).
    public var eyeResetEnabled: Bool = true
    public var eyeResetIntervalMinutes: Int = 20
    /// Hard continuous sitting cap (Stanford EHS / OSHA): 120 minutes.
    public var maxContinuousSittingMinutes: Int = 120

    /// Natural away credit: stepping away >= 150s resets the active micro-break timer.
    public var awayCreditSeconds: Int = 150
    /// Long away threshold (45 min) starts a fresh work session.
    public var sessionResetAwaySeconds: Int = 2700

    /// Tier-1 soft floating HUD before optional escalation to full-screen overlay.
    /// Calm autonomy default: gentle nudge only unless the user opts into strict full-screen escalation.
    public var nudgeBeforeFullScreen: Bool = true
    public var nudgeAutoEscalateSeconds: Int = 25
    public var autoEscalateToFullScreen: Bool = false

    /// Flow protection: wait for a short input pause (seconds) before showing nudge, up to max deferral.
    public var waitForInputLullSeconds: Int = 5
    public var maxFlowDeferralSeconds: Int = 180

    /// Audio feedback settings.
    public var soundEnabled: Bool = true
    public var soundVolume: Double = 0.55
    public var soundTheme: SoundTheme = .gentleChime
    public var muteSoundsInCallsOrFocus: Bool = true
    public var voiceCoachEnabled: Bool = false

    /// Big-screen guidance & autonomic pacing settings.
    public var breathCadence: BreathCadence = .resonance446
    public var calmTimerMode: Bool = false

    /// Optional context & calendar integrations (Apple Calendar reads iCloud, Exchange & Google with zero OAuth;
    /// Microsoft 365 adds live Teams Presence + Outlook Graph).
    public var detectHardwareCalls: Bool = true
    public var detectFocusMode: Bool = true
    public var useAppleCalendar: Bool = false
    public var useMicrosoft365: Bool = false
    public var msClientId: String = ""
    public var msTenantId: String = "common"

    /// Smart adaptive intelligence settings.
    public var proactivePreMeetingBreaks: Bool = true
    public var adaptToBehavior: Bool = true
    public var useFrontmostAppContext: Bool = true

    /// Optional on-device Apple Intelligence coaching (FoundationModels) and local OpenAI-compatible fallback.
    public var useOnDeviceCoach: Bool = true
    public var localAICoachMode: LocalAICoachMode = .auto
    public var localAIEndpointURL: String = ""
    public var localAIModelName: String = ""
    public var userErgonomicNote: String = ""

    public var localAICoachConfig: LocalAICoachConfig {
        LocalAICoachConfig(
            mode: useOnDeviceCoach ? localAICoachMode : .guidedOnly,
            customEndpointURL: localAIEndpointURL,
            preferredModel: localAIModelName
        )
    }

    /// Interface localization (`"system"` or one of `AppLanguages.supportedCodes`), appearance theme,
    /// and global keyboard shortcut (`Control+Option+B`).
    public var appLanguage: String = AppLanguages.systemCode
    public var appTheme: AppTheme = .system
    public var globalShortcutEnabled: Bool = true

    /// Optional Prayer First (Salah-centered) schedule, adaptive alerts, and Dhikr overlay settings.
    public var prayer: PrayerPreferences = PrayerPreferences()

    /// Tracks whether the gentle first-run welcome sheet has been completed.
    public var hasCompletedOnboarding: Bool = false

    /// GitHub Releases software update preferences (opt-outable for strict offline privacy).
    public var autoCheckForUpdates: Bool = true
    public var skippedUpdateVersion: String = ""
    public var lastUpdateCheckTimestamp: Double = 0

    public init() {}

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let defaults = ErgonomicPreferences()
        isEnabled = try container.decodeIfPresent(Bool.self, forKey: .isEnabled) ?? defaults.isEnabled
        weekdaysOnly = try container.decodeIfPresent(Bool.self, forKey: .weekdaysOnly) ?? defaults.weekdaysOnly
        respectWorkHours = try container.decodeIfPresent(Bool.self, forKey: .respectWorkHours) ?? defaults.respectWorkHours
        startHour = try container.decodeIfPresent(Int.self, forKey: .startHour) ?? defaults.startHour
        endHour = try container.decodeIfPresent(Int.self, forKey: .endHour) ?? defaults.endHour
        microBreakIntervalMinutes = try container.decodeIfPresent(Int.self, forKey: .microBreakIntervalMinutes) ?? defaults.microBreakIntervalMinutes
        minHoldSeconds = try container.decodeIfPresent(Int.self, forKey: .minHoldSeconds) ?? defaults.minHoldSeconds
        eyeResetEnabled = try container.decodeIfPresent(Bool.self, forKey: .eyeResetEnabled) ?? defaults.eyeResetEnabled
        eyeResetIntervalMinutes = try container.decodeIfPresent(Int.self, forKey: .eyeResetIntervalMinutes) ?? defaults.eyeResetIntervalMinutes
        maxContinuousSittingMinutes = try container.decodeIfPresent(Int.self, forKey: .maxContinuousSittingMinutes) ?? defaults.maxContinuousSittingMinutes
        awayCreditSeconds = try container.decodeIfPresent(Int.self, forKey: .awayCreditSeconds) ?? defaults.awayCreditSeconds
        sessionResetAwaySeconds = try container.decodeIfPresent(Int.self, forKey: .sessionResetAwaySeconds) ?? defaults.sessionResetAwaySeconds
        nudgeBeforeFullScreen = try container.decodeIfPresent(Bool.self, forKey: .nudgeBeforeFullScreen) ?? defaults.nudgeBeforeFullScreen
        nudgeAutoEscalateSeconds = try container.decodeIfPresent(Int.self, forKey: .nudgeAutoEscalateSeconds) ?? defaults.nudgeAutoEscalateSeconds
        autoEscalateToFullScreen = try container.decodeIfPresent(Bool.self, forKey: .autoEscalateToFullScreen) ?? defaults.autoEscalateToFullScreen
        waitForInputLullSeconds = try container.decodeIfPresent(Int.self, forKey: .waitForInputLullSeconds) ?? defaults.waitForInputLullSeconds
        maxFlowDeferralSeconds = try container.decodeIfPresent(Int.self, forKey: .maxFlowDeferralSeconds) ?? defaults.maxFlowDeferralSeconds
        soundEnabled = try container.decodeIfPresent(Bool.self, forKey: .soundEnabled) ?? defaults.soundEnabled
        soundVolume = try container.decodeIfPresent(Double.self, forKey: .soundVolume) ?? defaults.soundVolume
        soundTheme = try container.decodeIfPresent(SoundTheme.self, forKey: .soundTheme) ?? defaults.soundTheme
        muteSoundsInCallsOrFocus = try container.decodeIfPresent(Bool.self, forKey: .muteSoundsInCallsOrFocus) ?? defaults.muteSoundsInCallsOrFocus
        voiceCoachEnabled = try container.decodeIfPresent(Bool.self, forKey: .voiceCoachEnabled) ?? defaults.voiceCoachEnabled
        breathCadence = try container.decodeIfPresent(BreathCadence.self, forKey: .breathCadence) ?? defaults.breathCadence
        calmTimerMode = try container.decodeIfPresent(Bool.self, forKey: .calmTimerMode) ?? defaults.calmTimerMode
        detectHardwareCalls = try container.decodeIfPresent(Bool.self, forKey: .detectHardwareCalls) ?? defaults.detectHardwareCalls
        detectFocusMode = try container.decodeIfPresent(Bool.self, forKey: .detectFocusMode) ?? defaults.detectFocusMode
        useAppleCalendar = try container.decodeIfPresent(Bool.self, forKey: .useAppleCalendar) ?? defaults.useAppleCalendar
        useMicrosoft365 = try container.decodeIfPresent(Bool.self, forKey: .useMicrosoft365) ?? defaults.useMicrosoft365
        msClientId = try container.decodeIfPresent(String.self, forKey: .msClientId) ?? defaults.msClientId
        msTenantId = try container.decodeIfPresent(String.self, forKey: .msTenantId) ?? defaults.msTenantId
        proactivePreMeetingBreaks = try container.decodeIfPresent(Bool.self, forKey: .proactivePreMeetingBreaks) ?? defaults.proactivePreMeetingBreaks
        adaptToBehavior = try container.decodeIfPresent(Bool.self, forKey: .adaptToBehavior) ?? defaults.adaptToBehavior
        useFrontmostAppContext = try container.decodeIfPresent(Bool.self, forKey: .useFrontmostAppContext) ?? defaults.useFrontmostAppContext
        useOnDeviceCoach = try container.decodeIfPresent(Bool.self, forKey: .useOnDeviceCoach) ?? defaults.useOnDeviceCoach
        localAICoachMode = try container.decodeIfPresent(LocalAICoachMode.self, forKey: .localAICoachMode) ?? defaults.localAICoachMode
        localAIEndpointURL = try container.decodeIfPresent(String.self, forKey: .localAIEndpointURL) ?? defaults.localAIEndpointURL
        localAIModelName = try container.decodeIfPresent(String.self, forKey: .localAIModelName) ?? defaults.localAIModelName
        userErgonomicNote = try container.decodeIfPresent(String.self, forKey: .userErgonomicNote) ?? defaults.userErgonomicNote
        appLanguage = try container.decodeIfPresent(String.self, forKey: .appLanguage) ?? defaults.appLanguage
        appTheme = try container.decodeIfPresent(AppTheme.self, forKey: .appTheme) ?? defaults.appTheme
        globalShortcutEnabled = try container.decodeIfPresent(Bool.self, forKey: .globalShortcutEnabled) ?? defaults.globalShortcutEnabled
        prayer = try container.decodeIfPresent(PrayerPreferences.self, forKey: .prayer) ?? defaults.prayer
        // Existing migrated payloads without this key are treated as already onboarded.
        hasCompletedOnboarding = try container.decodeIfPresent(Bool.self, forKey: .hasCompletedOnboarding) ?? true
        autoCheckForUpdates = try container.decodeIfPresent(Bool.self, forKey: .autoCheckForUpdates) ?? defaults.autoCheckForUpdates
        skippedUpdateVersion = try container.decodeIfPresent(String.self, forKey: .skippedUpdateVersion) ?? defaults.skippedUpdateVersion
        lastUpdateCheckTimestamp = try container.decodeIfPresent(Double.self, forKey: .lastUpdateCheckTimestamp) ?? defaults.lastUpdateCheckTimestamp
    }
}
