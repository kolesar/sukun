import Foundation

@MainActor
public final class ContextEngine {
    public var preferences: ErgonomicPreferences
    public var adaptationProfile: AdaptationProfile
    public private(set) var mode: ActivityMode = .offDuty(.waitingForFirstActivity)
    public private(set) var stats: DailyErgonomicStats
    public private(set) var lastScheduleInsight: ScheduleInsight = .empty
    public private(set) var lastWorkCategory: WorkAppCategory = .other
    public private(set) var lastEventLoad: EventLoad = .standard

    public private(set) var hasDetectedWorkStart: Bool = false
    public private(set) var workSessionStart: Date?
    public private(set) var activePostureSeconds: TimeInterval = 0
    public private(set) var activeEyeSeconds: TimeInterval = 0
    public private(set) var snoozedUntil: Date?

    /// Invoked right before a new calendar day resets `stats`, allowing persistence of the finalized previous day.
    public var onDayRollover: ((DailyErgonomicStats) -> Void)?

    private var lastTickDate: Date?
    private var awayStartedAt: Date?
    private var awayAccumulatedSeconds: TimeInterval = 0
    private var naturalBreakCreditedThisAway: Bool = false
    private var wasDeferredInMeeting: Bool = false
    private var currentMeetingSeconds: TimeInterval = 0
    private var lastCompletedMeetingMinutes: Int = 0
    private var lastMeetingEndedAt: Date?
    private var flowDeferralStartedAt: Date?
    private var pendingNudge: (kind: BreakKind, startedAt: Date, reason: String)?
    private var lastAdaptiveMultiplier: Double = 1.0
    private var lastPreMarathonKey: String?
    private let calendar: Calendar

    public init(
        preferences: ErgonomicPreferences = ErgonomicPreferences(),
        stats: DailyErgonomicStats = DailyErgonomicStats(),
        adaptationProfile: AdaptationProfile = AdaptationProfile(),
        calendar: Calendar = .current
    ) {
        self.preferences = preferences
        self.stats = stats
        self.adaptationProfile = adaptationProfile
        self.calendar = calendar
    }

    public var effectivePostureIntervalSeconds: TimeInterval {
        let base = TimeInterval(preferences.microBreakIntervalMinutes * 60)
        guard preferences.adaptToBehavior else { return base }
        let scaled = base * lastAdaptiveMultiplier
        let minAllowed: TimeInterval = 10 * 60
        let maxAllowed = max(minAllowed, TimeInterval(preferences.maxContinuousSittingMinutes * 60) * 0.85)
        return min(max(scaled, minAllowed), maxAllowed)
    }

    public var secondsUntilNextBreak: TimeInterval {
        let postureRemaining = max(0, effectivePostureIntervalSeconds - activePostureSeconds)
        if preferences.eyeResetEnabled {
            let eyeRemaining = max(0, TimeInterval(preferences.eyeResetIntervalMinutes * 60) - activeEyeSeconds)
            return min(postureRemaining, eyeRemaining)
        }
        return postureRemaining
    }

    public var secondsUntilNextStretch: TimeInterval {
        max(0, effectivePostureIntervalSeconds - activePostureSeconds)
    }

    public var currentPendingNudgeKind: BreakKind? {
        pendingNudge?.kind
    }

    public func tick(snapshot: SignalSnapshot) -> ContextAction {
        let now = snapshot.now
        rolloverDayIfNeeded(now: now)
        lastScheduleInsight = snapshot.scheduleInsight
        lastWorkCategory = snapshot.frontmostAppCategory
        lastEventLoad = snapshot.scheduleInsight.activeMeetingLoad ?? snapshot.scheduleInsight.upcomingMaxLoad

        if preferences.adaptToBehavior {
            let hour = calendar.component(.hour, from: now)
            let profileMult = adaptationProfile.contextualIntervalMultiplier(
                forHour: hour,
                workCategory: lastWorkCategory,
                eventLoad: lastEventLoad
            )
            let candidate = snapshot.adaptiveIntervalMultiplier != 1.0 ? snapshot.adaptiveIntervalMultiplier : profileMult
            lastAdaptiveMultiplier = min(max(candidate, 0.85), 1.45)
        } else {
            lastAdaptiveMultiplier = 1.0
        }

        let rawDelta = lastTickDate.map { now.timeIntervalSince($0) } ?? 0
        // Clamp dt to avoid giant jumps if laptop slept; sleep/wake is handled via away/lock logic.
        let dt = min(max(0, rawDelta), 10)
        lastTickDate = now

        if snapshot.isBreakOverlayVisible {
            mode = .inBreak(kind: pendingNudge?.kind ?? .microStretch)
            return .none
        }

        // 1. Schedule & enablement guards
        if !preferences.isEnabled {
            return transitionOffDuty(.pausedByUser)
        }
        if preferences.weekdaysOnly {
            let weekday = calendar.component(.weekday, from: now)
            if weekday == 1 || weekday == 7 {
                return transitionOffDuty(.weekend)
            }
        }
        if preferences.respectWorkHours {
            let hour = calendar.component(.hour, from: now)
            if hour < preferences.startHour || hour >= preferences.endHour {
                return transitionOffDuty(.outsideWorkHours)
            }
        }

        // 2. Detect start of workday on first active input
        if !hasDetectedWorkStart {
            if !snapshot.isScreenLockedOrAsleep && snapshot.hidIdleSeconds < 30 {
                hasDetectedWorkStart = true
                workSessionStart = now
            } else {
                mode = .offDuty(.waitingForFirstActivity)
                return .none
            }
        }

        // 3. Evaluate meeting / call / presentation / Focus guards
        let blockReasons = activeBlockReasons(from: snapshot)
        let hasActiveCallOrMeeting = !blockReasons.isEmpty

        // 4. Away detection (screen locked/asleep, or HID idle >= 90s while not in a passive meeting)
        let awayIdleThreshold: TimeInterval = 90
        let isAway = snapshot.isScreenLockedOrAsleep || (!hasActiveCallOrMeeting && snapshot.hidIdleSeconds >= awayIdleThreshold)

        if isAway {
            if awayStartedAt == nil {
                awayStartedAt = now
                awayAccumulatedSeconds = snapshot.isScreenLockedOrAsleep ? 0 : snapshot.hidIdleSeconds
                naturalBreakCreditedThisAway = false
            } else {
                awayAccumulatedSeconds += dt
            }

            if !naturalBreakCreditedThisAway && awayAccumulatedSeconds >= TimeInterval(preferences.awayCreditSeconds) {
                naturalBreakCreditedThisAway = true
                stats.naturalBreaksCredited += 1
                finishCurrentSittingBout()
                activePostureSeconds = 0
                activeEyeSeconds = 0
                flowDeferralStartedAt = nil
                snoozedUntil = nil
            }

            if awayAccumulatedSeconds >= TimeInterval(preferences.sessionResetAwaySeconds) {
                hasDetectedWorkStart = false
                workSessionStart = nil
            }

            let hadPending = pendingNudge != nil
            pendingNudge = nil
            mode = .away(since: awayStartedAt ?? now, naturalBreakCredited: naturalBreakCreditedThisAway)
            return hadPending ? .dismissPrompts(reason: "Stepped away from desk") : .none
        } else {
            awayStartedAt = nil
            awayAccumulatedSeconds = 0
            naturalBreakCreditedThisAway = false
        }

        // 5. While in meeting/call/Focus, accumulate sitting time silently without interrupting
        let currentHour = calendar.component(.hour, from: now)
        if hasActiveCallOrMeeting {
            let isRealMeetingOrCall = blockReasons.contains { reason in
                switch reason {
                case .manualPause, .focusModeActive:
                    return false
                default:
                    return true
                }
            }
            stats.activeDeskSecondsToday += dt
            stats.continuousSittingSeconds += dt
            stats.longestSittingStreakSeconds = max(stats.longestSittingStreakSeconds, stats.continuousSittingSeconds)
            activePostureSeconds += dt
            activeEyeSeconds += dt
            if isRealMeetingOrCall {
                currentMeetingSeconds += dt
                stats.recordHourlyTick(hour: currentHour, seconds: dt, isDeepFocus: false, isMeeting: true)
            } else if !blockReasons.contains(.manualPause) {
                let isDeep = snapshot.frontmostAppCategory == .codingAndWriting
                    || snapshot.frontmostAppCategory == .designOrCreative
                stats.recordHourlyTick(hour: currentHour, seconds: dt, isDeepFocus: isDeep, isMeeting: false)
            }
            wasDeferredInMeeting = blockReasons.contains { $0 != .manualPause }
            flowDeferralStartedAt = nil

            let hadPending = pendingNudge != nil
            pendingNudge = nil
            mode = .deferredInMeeting(reasons: blockReasons)
            return hadPending ? .dismissPrompts(reason: "Meeting or Focus started") : .none
        } else if currentMeetingSeconds > 0 {
            finalizeCompletedMeetingSession(endedAt: now)
        }

        // 6. Active desk time
        stats.activeDeskSecondsToday += dt
        stats.continuousSittingSeconds += dt
        stats.longestSittingStreakSeconds = max(stats.longestSittingStreakSeconds, stats.continuousSittingSeconds)
        activePostureSeconds += dt
        activeEyeSeconds += dt
        let isDeepFocusCategory = preferences.useFrontmostAppContext && (
            snapshot.frontmostAppCategory == .codingAndWriting
                || snapshot.frontmostAppCategory == .designOrCreative
        )
        stats.recordHourlyTick(
            hour: currentHour,
            seconds: dt,
            isDeepFocus: isDeepFocusCategory,
            isMeeting: false
        )
        if preferences.useFrontmostAppContext {
            adaptationProfile.recordActiveWork(
                category: snapshot.frontmostAppCategory,
                seconds: dt,
                dateKey: stats.dateKey
            )
        }

        // 7. Handle existing pending Tier-1 nudge
        if let current = pendingNudge {
            mode = .nudgePending(kind: current.kind, startedAt: current.startedAt)
            if current.kind == .eyeReset2020 {
                // Soft eye prompt dismisses gracefully after 25s without locking the screen
                if now.timeIntervalSince(current.startedAt) >= 25 {
                    pendingNudge = nil
                    activeEyeSeconds = 0
                    mode = .working
                    return .dismissPrompts(reason: "Eye reset window ended")
                }
                return .none
            }
            if preferences.autoEscalateToFullScreen,
               now.timeIntervalSince(current.startedAt) >= TimeInterval(preferences.nudgeAutoEscalateSeconds) {
                pendingNudge = nil
                mode = .inBreak(kind: current.kind)
                return .escalateToFullScreen(kind: current.kind, reason: current.reason)
            }
            return .none
        }

        // 8. Check snooze or imminent meeting courtesy (within 2 minutes)
        if let snoozedUntil, now < snoozedUntil {
            mode = .working
            return .none
        }
        let meetingStartsVerySoon = snapshot.upcomingCalendarEvents.contains {
            $0.classification == .meeting && $0.startsSoon(within: 120, of: now)
        }
        if meetingStartsVerySoon {
            mode = .working
            return .none
        }

        // 9. Determine if a break is due
        let postureInterval = effectivePostureIntervalSeconds
        let sittingCap = TimeInterval(preferences.maxContinuousSittingMinutes * 60)
        let eyeInterval = TimeInterval(preferences.eyeResetIntervalMinutes * 60)

        var dueBreak: (kind: BreakKind, reason: String)?

        let marathonKey = snapshot.scheduleInsight.nextMeetingTitle.map {
            "\($0):\(snapshot.scheduleInsight.upcomingMarathonMinutes)"
        }

        if stats.continuousSittingSeconds >= sittingCap {
            dueBreak = (.walkingBreak, "2-hour continuous sitting limit reached")
        } else if wasDeferredInMeeting && activePostureSeconds >= postureInterval * 0.7 {
            dueBreak = (.microStretch, "Great moment to stretch after your meeting")
        } else if preferences.proactivePreMeetingBreaks,
                  snapshot.scheduleInsight.isMeetingMarathonImminent,
                  activePostureSeconds >= postureInterval * 0.6,
                  marathonKey != lastPreMarathonKey {
            lastPreMarathonKey = marathonKey
            dueBreak = (.microStretch, "Quick reset before your \(snapshot.scheduleInsight.upcomingMarathonMinutes)m meeting block")
        } else if activePostureSeconds >= postureInterval {
            let mins = Int(activePostureSeconds / 60)
            dueBreak = (.microStretch, "\(mins) min of continuous desk work")
        } else if preferences.eyeResetEnabled && activeEyeSeconds >= eyeInterval {
            dueBreak = (.eyeReset2020, "20-20-20 visual tear-film & focus reset")
        }

        wasDeferredInMeeting = false

        guard let due = dueBreak else {
            flowDeferralStartedAt = nil
            mode = .working
            return .none
        }

        // 10. Flow / breakpoint protection (Iqbal & Bailey: task switches & input lulls minimize resumption lag)
        let isNaturalAppSwitchBreakpoint: Bool = {
            guard let sinceSwitch = snapshot.secondsSinceAppSwitch else { return false }
            return sinceSwitch <= 4.0 && snapshot.hidIdleSeconds >= 1.5
        }()

        let effectiveMaxDeferral: TimeInterval = {
            if snapshot.scheduleInsight.isHighCognitiveLoadContext {
                return min(300, TimeInterval(preferences.maxFlowDeferralSeconds) * 1.5)
            }
            if snapshot.isInPeakFocusWindow {
                return min(270, TimeInterval(preferences.maxFlowDeferralSeconds) * 1.35)
            }
            return TimeInterval(preferences.maxFlowDeferralSeconds)
        }()

        if !isNaturalAppSwitchBreakpoint && snapshot.hidIdleSeconds < TimeInterval(preferences.waitForInputLullSeconds) {
            if flowDeferralStartedAt == nil {
                flowDeferralStartedAt = now
            }
            let deferredFor = now.timeIntervalSince(flowDeferralStartedAt ?? now)
            if deferredFor < effectiveMaxDeferral {
                mode = .waitingForTypingLull
                return .none
            }
        }

        flowDeferralStartedAt = nil

        if due.kind == .eyeReset2020 {
            pendingNudge = (.eyeReset2020, now, due.reason)
            mode = .nudgePending(kind: .eyeReset2020, startedAt: now)
            return .showEyeResetNudge(reason: due.reason)
        }

        if preferences.nudgeBeforeFullScreen {
            pendingNudge = (due.kind, now, due.reason)
            mode = .nudgePending(kind: due.kind, startedAt: now)
            return .showNudge(kind: due.kind, reason: due.reason)
        } else {
            mode = .inBreak(kind: due.kind)
            return .escalateToFullScreen(kind: due.kind, reason: due.reason)
        }
    }

    public func startBreak(kind: BreakKind) {
        pendingNudge = nil
        flowDeferralStartedAt = nil
        mode = .inBreak(kind: kind)
    }

    public func snooze(minutes: Int, at now: Date = Date()) {
        pendingNudge = nil
        flowDeferralStartedAt = nil
        snoozedUntil = now.addingTimeInterval(TimeInterval(minutes * 60))
        if preferences.adaptToBehavior {
            let hour = calendar.component(.hour, from: now)
            adaptationProfile.recordContextualOutcome(
                .snoozed,
                exerciseID: nil,
                bodyRegion: nil,
                hour: hour,
                workCategory: lastWorkCategory,
                eventLoad: lastEventLoad
            )
        }
        mode = .working
    }

    public func markBreakCompleted(exercise: Exercise, at now: Date = Date()) {
        rolloverDayIfNeeded(now: now)
        pendingNudge = nil
        flowDeferralStartedAt = nil
        snoozedUntil = nil
        stats.recordCompleted(exercise)

        if preferences.adaptToBehavior && exercise.breakKind != .eyeReset2020 {
            let hour = calendar.component(.hour, from: now)
            adaptationProfile.recordContextualOutcome(
                .completed,
                exerciseID: exercise.id,
                bodyRegion: exercise.bodyRegion,
                hour: hour,
                workCategory: lastWorkCategory,
                eventLoad: lastEventLoad
            )
        }

        switch exercise.breakKind {
        case .eyeReset2020:
            activeEyeSeconds = 0
        case .microStretch:
            activePostureSeconds = 0
            activeEyeSeconds = 0
            lastCompletedMeetingMinutes = 0
            lastMeetingEndedAt = nil
            if exercise.requiresStanding {
                finishCurrentSittingBout()
            }
        case .walkingBreak:
            activePostureSeconds = 0
            activeEyeSeconds = 0
            lastCompletedMeetingMinutes = 0
            lastMeetingEndedAt = nil
            finishCurrentSittingBout()
        }
        mode = .working
    }

    /// Merges today's full-day calendar meeting digest into `stats` without disturbing live timers.
    public func applyCalendarMeetingDigest(_ digest: DailyMeetingDigest, now: Date = Date()) {
        rolloverDayIfNeeded(now: now)
        stats.applyCalendarMeetingDigest(digest)
    }

    /// Returns the duration (in minutes) of a recently finished meeting/call if it ended within the last 10 minutes
    /// and hasn't already been followed by a completed movement break (Riedl et al., 2023).
    public func recentCompletedMeetingMinutes(at now: Date = Date()) -> Int {
        guard let endedAt = lastMeetingEndedAt,
              now.timeIntervalSince(endedAt) <= 600 else {
            return 0
        }
        return lastCompletedMeetingMinutes
    }

    private func finalizeCompletedMeetingSession(endedAt now: Date) {
        let durationSeconds = currentMeetingSeconds
        currentMeetingSeconds = 0
        if durationSeconds >= 180 {
            stats.liveCallSessionsCount += 1
        }
        let mins = Int((durationSeconds / 60.0).rounded())
        if mins >= 15 {
            lastCompletedMeetingMinutes = mins
            lastMeetingEndedAt = now
        }
    }

    public func markBreakSkipped(kind: BreakKind, exercise: Exercise? = nil, at now: Date = Date()) {
        pendingNudge = nil
        flowDeferralStartedAt = nil
        snoozedUntil = nil
        stats.breaksSkipped += 1
        if preferences.adaptToBehavior && kind != .eyeReset2020 {
            let hour = calendar.component(.hour, from: now)
            adaptationProfile.recordContextualOutcome(
                .skipped,
                exerciseID: exercise?.id,
                bodyRegion: exercise?.bodyRegion,
                hour: hour,
                workCategory: lastWorkCategory,
                eventLoad: lastEventLoad
            )
        }
        if kind == .eyeReset2020 {
            activeEyeSeconds = 0
        } else {
            activePostureSeconds = 0
            activeEyeSeconds = 0
        }
        mode = .working
    }

    public func recordExerciseSwapped(exercise: Exercise, at now: Date = Date()) {
        guard preferences.adaptToBehavior else { return }
        let hour = calendar.component(.hour, from: now)
        adaptationProfile.recordContextualOutcome(
            .swappedAnother,
            exerciseID: exercise.id,
            bodyRegion: exercise.bodyRegion,
            hour: hour,
            workCategory: lastWorkCategory,
            eventLoad: lastEventLoad
        )
    }

    public func resetTimers() {
        pendingNudge = nil
        flowDeferralStartedAt = nil
        snoozedUntil = nil
        activePostureSeconds = 0
        activeEyeSeconds = 0
        mode = hasDetectedWorkStart ? .working : .offDuty(.waitingForFirstActivity)
    }

    public func resetTodayStats(now: Date = Date()) {
        stats = DailyErgonomicStats(dateKey: DailyErgonomicStats.makeDateKey(for: now))
        resetTimers()
    }

    private func finishCurrentSittingBout() {
        stats.recordSittingBout(durationSeconds: stats.continuousSittingSeconds)
        stats.continuousSittingSeconds = 0
    }

    private func transitionOffDuty(_ reason: OffDutyReason) -> ContextAction {
        let hadPending = pendingNudge != nil
        pendingNudge = nil
        flowDeferralStartedAt = nil
        mode = .offDuty(reason)
        return hadPending ? .dismissPrompts(reason: mode.statusTitle) : .none
    }

    private func activeBlockReasons(from snapshot: SignalSnapshot) -> [MeetingBlockReason] {
        var reasons: [MeetingBlockReason] = []
        if let pauseUntil = snapshot.manualPauseUntil, snapshot.now < pauseUntil {
            reasons.append(.manualPause)
        }
        if preferences.detectHardwareCalls {
            if snapshot.isMicrophoneActive {
                reasons.append(snapshot.isTeamsRunning ? .teamsCallRunning : .microphoneActive)
            }
            if snapshot.isCameraActive {
                reasons.append(.cameraActive)
            }
        }
        if snapshot.isFullScreenPresentation {
            reasons.append(.fullScreenPresentation)
        }
        if preferences.detectFocusMode && snapshot.isFocusModeActive {
            reasons.append(.focusModeActive)
        }
        if let presence = snapshot.teamsPresence, presence.isInCallOrBusy {
            reasons.append(.teamsPresenceBusy(presence.activity))
        }
        for event in snapshot.activeCalendarEvents where event.isActive(at: snapshot.now) && event.classification != .personalOrAway {
            switch event.source {
            case .appleEventKit:
                reasons.append(.appleCalendarMeeting(event.title))
            case .microsoftOutlook:
                reasons.append(.outlookCalendarMeeting(event.title))
            case .googleCalendar:
                reasons.append(.googleCalendarMeeting(event.title))
            }
        }
        return reasons
    }

    private func rolloverDayIfNeeded(now: Date) {
        let todayKey = DailyErgonomicStats.makeDateKey(for: now, calendar: calendar)
        if stats.dateKey != todayKey {
            if stats.continuousSittingSeconds > 0 {
                finishCurrentSittingBout()
            }
            let finalizedPreviousDay = stats
            onDayRollover?(finalizedPreviousDay)

            stats = DailyErgonomicStats(dateKey: todayKey)
            adaptationProfile.rolloverDayIfNeeded(dateKey: todayKey)
            hasDetectedWorkStart = false
            workSessionStart = nil
            activePostureSeconds = 0
            activeEyeSeconds = 0
            awayStartedAt = nil
            awayAccumulatedSeconds = 0
            pendingNudge = nil
            flowDeferralStartedAt = nil
            snoozedUntil = nil
            lastPreMarathonKey = nil
            currentMeetingSeconds = 0
            lastCompletedMeetingMinutes = 0
            lastMeetingEndedAt = nil
        }
    }
}
