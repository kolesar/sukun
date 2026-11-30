import Foundation

/// Single Source of Truth (SSOT) for science-backed adaptive stretch pacing & movement guidance.
///
/// Grounded in peer-reviewed ergonomics, occupational psychology, and JITAI literature:
/// - **Duran & Diaz et al. (2023, MSSE; 2026, BJSM):** Standing/walking breaks during the post-lunch
///   cardiometabolic window (12:30–15:00) markedly blunt post-prandial glucose & BP spikes.
/// - **Riedl et al. (2023, Scientific Reports) & Microsoft Human Factors Lab (2021):** Video-call chains
///   elevate neural/cervical fatigue; calming upper-body decompression after >=20m meetings restores recovery.
/// - **Mark et al. (2014, CHI) & Albulescu et al. (2022, PLOS ONE):** Protect learned peak focus hours
///   with slightly calmer pacing & breakpoint timing, then deliver higher-recovery resets when due.
/// - **Valdez (2019, Yale J Biol Med):** Afternoon circadian dip (13:00–15:59) benefits from crisp energizing movement.
/// - **Nahum-Shani et al. (2018, Ann Behav Med):** Separate sitting vulnerability from contextual receptivity.
public struct AdaptiveBreakGuidance: Equatable, Sendable {
    /// Contextual pacing multiplier applied to the base micro-stretch interval (clamped 0.85...1.45).
    public let pacingMultiplier: Double
    /// True when currently inside the user's learned peak focus window while doing deep cognitive work.
    public let isPeakFocusProtectionActive: Bool
    /// True during the post-lunch cardiometabolic window (12:30–15:00) or after >=50m sitting without seated constraints.
    public let preferStanding: Bool
    /// True right after a >=20m meeting/call or during high cognitive event load.
    public let preferDecompression: Bool
    /// True during the post-lunch cardiometabolic window specifically (for tailored messaging).
    public let isPostLunchMetabolicWindow: Bool
    /// Ordered science-backed body region priorities for this exact moment (empty = use bandit/work defaults).
    public let priorityRegions: [BodyRegion]
    /// Short, transparent explanation for UI & BreakCoach prompts (nil when standard baseline applies).
    public let headlineReason: String?
    /// Concise tags surfaced in Insights so the user always understands *why* Sukun adapts.
    public let activePlanBadges: [String]

    public init(
        pacingMultiplier: Double = 1.0,
        isPeakFocusProtectionActive: Bool = false,
        preferStanding: Bool = false,
        preferDecompression: Bool = false,
        isPostLunchMetabolicWindow: Bool = false,
        priorityRegions: [BodyRegion] = [],
        headlineReason: String? = nil,
        activePlanBadges: [String] = []
    ) {
        self.pacingMultiplier = pacingMultiplier
        self.isPeakFocusProtectionActive = isPeakFocusProtectionActive
        self.preferStanding = preferStanding
        self.preferDecompression = preferDecompression
        self.isPostLunchMetabolicWindow = isPostLunchMetabolicWindow
        self.priorityRegions = priorityRegions
        self.headlineReason = headlineReason
        self.activePlanBadges = activePlanBadges
    }
}

public enum AdaptiveBreakPolicy {
    public static func evaluate(
        at now: Date,
        workCategory: WorkAppCategory,
        scheduleInsight: ScheduleInsight,
        adaptationProfile: AdaptationProfile,
        rhythmSummary: WorkRhythmSummary?,
        continuousSittingMinutes: Int,
        recentMeetingMinutes: Int = 0,
        calendar: Calendar = .current
    ) -> AdaptiveBreakGuidance {
        let comps = calendar.dateComponents([.hour, .minute], from: now)
        let hour = comps.hour ?? 12
        let minute = comps.minute ?? 0
        let minuteOfDay = hour * 60 + minute

        let activeLoad = scheduleInsight.activeMeetingLoad ?? scheduleInsight.upcomingMaxLoad
        var multiplier = adaptationProfile.contextualIntervalMultiplier(
            forHour: hour,
            workCategory: workCategory,
            eventLoad: activeLoad
        )

        let isDeepWork = (workCategory == .codingAndWriting || workCategory == .designOrCreative)
        let inPeakWindow = rhythmSummary?.peakFocusWindow?.contains(hour: hour) ?? false
        let isPeakFocusProtection = inPeakWindow && isDeepWork

        // Post-lunch cardiometabolic window: 12:30 (750) to 15:00 (900)
        let isPostLunchWindow = minuteOfDay >= 750 && minuteOfDay < 900
        let isAfternoonDip = (13...15).contains(hour) && !inPeakWindow

        // 1. Pacing adjustments (Mark et al. 2014; Albulescu et al. 2022; Valdez 2019)
        if isPeakFocusProtection {
            multiplier = min(1.45, multiplier + 0.10)
        } else if isAfternoonDip && multiplier > 1.0 && multiplier <= 1.12 {
            // Avoid sluggish drift during circadian afternoon dip unless strong contextual friction was learned
            multiplier = 1.0
        }
        multiplier = min(max(multiplier, 0.85), 1.45)

        // 2. Post-meeting decompression (Riedl et al. 2023; Microsoft HFL 2021)
        let preferDecompression = recentMeetingMinutes >= 20 || scheduleInsight.isHighCognitiveLoadContext

        // 3. Standing / lower-body circulation bias (Duran & Diaz 2023, MSSE)
        let seatedConstrained = scheduleInsight.shouldPreferShortSeatedBreak
        let preferStanding = !seatedConstrained && (
            (isPostLunchWindow && continuousSittingMinutes >= 25) || continuousSittingMinutes >= 50
        )

        // 4. Priority regions & transparent explanation
        var priorityRegions: [BodyRegion] = []
        var headlineReason: String?
        var badges: [String] = []

        if preferDecompression {
            priorityRegions = [.neck, .shoulders, .chest]
            if recentMeetingMinutes >= 20 {
                headlineReason = "Decompress after your \(recentMeetingMinutes)m meeting — open your chest, neck, and shoulders."
                badges.append("Post-meeting decompression")
            } else {
                headlineReason = "Calm upper-body release to decompress from high-focus work."
                badges.append("Calm high-focus decompression")
            }
        } else if isPostLunchWindow && preferStanding {
            priorityRegions = [.legs, .hips, .calves, .spine]
            headlineReason = "Post-lunch standing reset to support circulation and steady afternoon energy."
            badges.append("Post-lunch standing bias")
        } else if isPeakFocusProtection {
            priorityRegions = [.wrists, .neck, .spine, .shoulders]
            if let peak = rhythmSummary?.peakFocusWindow {
                badges.append("Peak focus flow guard (\(peak.formattedRange))")
            }
        } else if isAfternoonDip {
            priorityRegions = [.spine, .hips, .legs, .shoulders]
            badges.append("Afternoon energy cadence")
        }

        if let peak = rhythmSummary?.peakFocusWindow, !badges.contains(where: { $0.contains("Peak focus") }) {
            badges.append("Peak focus: \(peak.formattedRange)")
        }
        if let heaviest = rhythmSummary?.heaviestMeetingPeriod {
            badges.append("Heaviest calls: \(heaviest.displayName)")
        }
        if preferStanding && !badges.contains("Post-lunch standing bias") {
            badges.append("Standing circulation bias")
        }

        return AdaptiveBreakGuidance(
            pacingMultiplier: multiplier,
            isPeakFocusProtectionActive: isPeakFocusProtection,
            preferStanding: preferStanding,
            preferDecompression: preferDecompression,
            isPostLunchMetabolicWindow: isPostLunchWindow && preferStanding,
            priorityRegions: priorityRegions,
            headlineReason: headlineReason,
            activePlanBadges: badges
        )
    }
}
