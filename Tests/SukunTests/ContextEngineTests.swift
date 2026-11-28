import Foundation
import SukunCore
import Testing

@MainActor
@Suite("ContextEngine State Machine")
struct ContextEngineTests {
    private let fixedCalendar: Calendar = {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        return cal
    }()

    private func makeWorkdayDate(hour: Int, minute: Int = 0, second: Int = 0) -> Date {
        // 2026-11-25 is a Wednesday
        var comps = DateComponents()
        comps.year = 2026
        comps.month = 11
        comps.day = 25
        comps.hour = hour
        comps.minute = minute
        comps.second = second
        return fixedCalendar.date(from: comps)!
    }

    @Test("Detects work start only when user becomes active")
    func workStartDetection() {
        var prefs = ErgonomicPreferences()
        prefs.startHour = 8
        prefs.endHour = 18

        let engine = ContextEngine(preferences: prefs, calendar: fixedCalendar)
        let t0 = makeWorkdayDate(hour: 9, minute: 0)

        // Idle for 5 minutes -> waiting for work start
        _ = engine.tick(snapshot: SignalSnapshot(now: t0, hidIdleSeconds: 300))
        #expect(engine.hasDetectedWorkStart == false)
        #expect(engine.mode == .offDuty(.waitingForFirstActivity))

        // User touches keyboard/mouse -> work starts!
        let t1 = t0.addingTimeInterval(5)
        _ = engine.tick(snapshot: SignalSnapshot(now: t1, hidIdleSeconds: 1))
        #expect(engine.hasDetectedWorkStart == true)
        #expect(engine.workSessionStart == t1)
        #expect(engine.mode == .working)
    }

    @Test("Credits natural break after stepping away, records sitting bout bucket, and resets posture/eye timers")
    func naturalAwayBreakCredit() {
        var prefs = ErgonomicPreferences()
        prefs.awayCreditSeconds = 150
        prefs.microBreakIntervalMinutes = 30
        prefs.eyeResetEnabled = false

        let engine = ContextEngine(preferences: prefs, calendar: fixedCalendar)
        var t = makeWorkdayDate(hour: 9, minute: 0)

        // Work actively for 10 minutes
        _ = engine.tick(snapshot: SignalSnapshot(now: t, hidIdleSeconds: 0))
        for _ in 0..<120 {
            t = t.addingTimeInterval(5)
            _ = engine.tick(snapshot: SignalSnapshot(now: t, hidIdleSeconds: 2))
        }
        #expect(engine.activePostureSeconds >= 590)

        // Step away (idle >= 90s)
        t = t.addingTimeInterval(5)
        _ = engine.tick(snapshot: SignalSnapshot(now: t, hidIdleSeconds: 95))
        if case .away(_, let credited) = engine.mode {
            #expect(credited == false)
        } else {
            Issue.record("Expected away mode, got \(engine.mode)")
        }

        // Stay away past 150s -> natural break credited & sitting bout (<30m) recorded
        for _ in 0..<15 {
            t = t.addingTimeInterval(5)
            _ = engine.tick(snapshot: SignalSnapshot(now: t, hidIdleSeconds: 160))
        }

        #expect(engine.stats.naturalBreaksCredited == 1)
        #expect(engine.stats.boutCount(for: .under30m) == 1)
        #expect(engine.activePostureSeconds == 0)
        #expect(engine.stats.continuousSittingSeconds == 0)
    }

    @Test("Defers break during Teams/Mic call and prompts after meeting ends")
    func meetingDeferralAndPostMeetingRecovery() {
        var prefs = ErgonomicPreferences()
        prefs.microBreakIntervalMinutes = 30
        prefs.eyeResetEnabled = false
        prefs.nudgeBeforeFullScreen = true
        prefs.waitForInputLullSeconds = 5

        let engine = ContextEngine(preferences: prefs, calendar: fixedCalendar)
        var t = makeWorkdayDate(hour: 10, minute: 0)

        _ = engine.tick(snapshot: SignalSnapshot(now: t, hidIdleSeconds: 0))

        // Sit in a 25-minute Teams call with mic active and no keyboard input
        for _ in 0..<300 {
            t = t.addingTimeInterval(5)
            let action = engine.tick(snapshot: SignalSnapshot(
                now: t,
                hidIdleSeconds: 200,
                isMicrophoneActive: true,
                isTeamsRunning: true
            ))
            #expect(action == .none)
        }

        if case .deferredInMeeting(let reasons) = engine.mode {
            #expect(reasons.contains(.teamsCallRunning))
        } else {
            Issue.record("Expected deferredInMeeting, got \(engine.mode)")
        }

        // Meeting ends and user pauses input briefly -> post-meeting nudge fires
        t = t.addingTimeInterval(5)
        let action = engine.tick(snapshot: SignalSnapshot(
            now: t,
            hidIdleSeconds: 6,
            isMicrophoneActive: false,
            isTeamsRunning: true
        ))

        #expect(action == .showNudge(kind: .microStretch, reason: "Great moment to stretch after your meeting"))
    }

    @Test("Flow protection waits for typing lull or natural app-switch breakpoint before showing nudge")
    func flowLullAndAppSwitchBreakpoint() {
        var prefs = ErgonomicPreferences()
        prefs.microBreakIntervalMinutes = 10
        prefs.eyeResetEnabled = false
        prefs.waitForInputLullSeconds = 5
        prefs.maxFlowDeferralSeconds = 60

        let engine = ContextEngine(preferences: prefs, calendar: fixedCalendar)
        var t = makeWorkdayDate(hour: 11, minute: 0)

        _ = engine.tick(snapshot: SignalSnapshot(now: t, hidIdleSeconds: 0))

        // 10 minutes of continuous typing (hidIdleSeconds = 1)
        for _ in 0..<120 {
            t = t.addingTimeInterval(5)
            _ = engine.tick(snapshot: SignalSnapshot(now: t, hidIdleSeconds: 1))
        }

        // Break is due, still typing -> waits for lull
        t = t.addingTimeInterval(5)
        let waitingAction = engine.tick(snapshot: SignalSnapshot(now: t, hidIdleSeconds: 1))
        #expect(waitingAction == .none)
        #expect(engine.mode == .waitingForTypingLull)

        // User switches apps and pauses briefly (2s < 5s full lull) -> breakpoint fires nudge immediately
        t = t.addingTimeInterval(2)
        let breakpointAction = engine.tick(snapshot: SignalSnapshot(
            now: t,
            hidIdleSeconds: 2.0,
            secondsSinceAppSwitch: 2.0
        ))
        if case .showNudge(let kind, _) = breakpointAction {
            #expect(kind == .microStretch)
        } else {
            Issue.record("Expected showNudge on app-switch breakpoint, got \(breakpointAction)")
        }
    }

    @Test("2-hour continuous sitting cap escalates to walking break")
    func continuousSittingCapTriggersWalk() {
        var prefs = ErgonomicPreferences()
        prefs.microBreakIntervalMinutes = 45
        prefs.maxContinuousSittingMinutes = 120
        prefs.eyeResetEnabled = false
        prefs.waitForInputLullSeconds = 0

        let engine = ContextEngine(preferences: prefs, calendar: fixedCalendar)
        var t = makeWorkdayDate(hour: 9, minute: 0)
        _ = engine.tick(snapshot: SignalSnapshot(now: t, hidIdleSeconds: 0))

        // Simulate 120 minutes with seated stretches completed in between (so sitting never reset)
        let seatedExercise = ExerciseLibrary.exercises.first { !$0.requiresStanding }!
        for step in 0..<1440 {
            t = t.addingTimeInterval(5)
            let action = engine.tick(snapshot: SignalSnapshot(now: t, hidIdleSeconds: 10))
            if case .showNudge(let kind, _) = action {
                if step < 1400 && kind == .microStretch {
                    engine.markBreakCompleted(exercise: seatedExercise, at: t)
                } else if kind == .walkingBreak {
                    #expect(engine.stats.continuousSittingSeconds >= 7200)
                    return
                }
            }
        }
        Issue.record("Expected walkingBreak at 2-hour continuous sitting cap")
    }

    @Test("Proactive pre-meeting marathon nudge fires before a 90-minute block")
    func proactivePreMeetingMarathonNudge() {
        var prefs = ErgonomicPreferences()
        prefs.microBreakIntervalMinutes = 30
        prefs.eyeResetEnabled = false
        prefs.waitForInputLullSeconds = 5
        prefs.proactivePreMeetingBreaks = true

        let engine = ContextEngine(preferences: prefs, calendar: fixedCalendar)
        var t = makeWorkdayDate(hour: 13, minute: 0)
        _ = engine.tick(snapshot: SignalSnapshot(now: t, hidIdleSeconds: 0))

        // Work for 19 minutes (> 60% of 30 min interval)
        for _ in 0..<228 {
            t = t.addingTimeInterval(5)
            _ = engine.tick(snapshot: SignalSnapshot(now: t, hidIdleSeconds: 2))
        }

        // Now a 90-minute back-to-back block starts in 6 minutes
        let m1 = CalendarEventSummary(
            id: "m1",
            title: "Design Review",
            startDate: t.addingTimeInterval(6 * 60),
            endDate: t.addingTimeInterval(51 * 60),
            isAllDay: false,
            isBusy: true,
            source: .appleEventKit
        )
        let m2 = CalendarEventSummary(
            id: "m2",
            title: "Architecture Sync",
            startDate: t.addingTimeInterval(55 * 60),
            endDate: t.addingTimeInterval(96 * 60),
            isAllDay: false,
            isBusy: true,
            source: .appleEventKit
        )
        let insight = ScheduleAnalyzer.analyze(activeEvents: [], upcomingEvents: [m1, m2], now: t)
        #expect(insight.isMeetingMarathonImminent == true)
        #expect(insight.upcomingMarathonMinutes == 90)
        #expect(insight.shouldPreferShortSeatedBreak == true)

        t = t.addingTimeInterval(6)
        let action = engine.tick(snapshot: SignalSnapshot(
            now: t,
            hidIdleSeconds: 6,
            upcomingCalendarEvents: [m1, m2],
            scheduleInsight: insight
        ))
        if case .showNudge(let kind, let reason) = action {
            #expect(kind == .microStretch)
            #expect(reason.contains("90m"))
        } else {
            Issue.record("Expected proactive pre-meeting nudge, got \(action)")
        }
    }

    @Test("ScheduleAnalyzer preserves active-meeting banner when another meeting follows and tracks EventLoad")
    func scheduleAnalyzerBannerAndEventLoad() {
        let now = makeWorkdayDate(hour: 14, minute: 10)
        let active = CalendarEventSummary(
            id: "active-1",
            title: "Sprint Demo",
            startDate: now.addingTimeInterval(-10 * 60),
            endDate: now.addingTimeInterval(20 * 60),
            isAllDay: false,
            isBusy: true,
            source: .appleEventKit,
            classification: .meeting,
            load: .highFocus
        )
        let upcoming = CalendarEventSummary(
            id: "up-1",
            title: "1:1 Check-in",
            startDate: now.addingTimeInterval(25 * 60),
            endDate: now.addingTimeInterval(55 * 60),
            isAllDay: false,
            isBusy: true,
            source: .appleEventKit,
            classification: .meeting,
            load: .standard
        )

        let insight = ScheduleAnalyzer.analyze(activeEvents: [active], upcomingEvents: [upcoming], now: now)
        #expect(insight.summaryBanner?.hasPrefix("In meeting: Sprint Demo") == true)
        #expect(insight.activeMeetingLoad == EventLoad.highFocus)
        #expect(insight.isHighCognitiveLoadContext == true)
    }

    @Test("ErgonomicHistory retains 30-day window, aggregates sitting bouts, and computes rolling movement days")
    func ergonomicHistoryRetentionAndAggregation() throws {
        var history = ErgonomicHistory()
        let endDate = makeWorkdayDate(hour: 18, minute: 0)
        for offset in stride(from: 34, through: 0, by: -1) {
            let day = fixedCalendar.date(byAdding: .day, value: -offset, to: endDate)!
            let key = DailyErgonomicStats.makeDateKey(for: day, calendar: fixedCalendar)
            var stats = DailyErgonomicStats(dateKey: key)
            stats.stretchesCompleted = offset % 2 == 0 ? 3 : 0
            stats.recordSittingBout(durationSeconds: 1500) // <30m
            stats.recordSittingBout(durationSeconds: 2400) // 30-60m
            stats.recordSittingBout(durationSeconds: 4200) // >60m
            stats.regionCounts[BodyRegion.neck.rawValue] = 2
            history.upsert(stats: stats, completedPrayers: [.fajr, .dhuhr])
        }

        #expect(history.recordsByDateKey.count == 30)

        let bouts = history.sittingBoutTotals(inLast: 7, endingAt: endDate, calendar: fixedCalendar)
        #expect(bouts[.under30m] == 7)
        #expect(bouts[.between30And60m] == 7)
        #expect(bouts[.over60m] == 7)
        #expect(history.activeMovementDays(inLast: 7, endingAt: endDate, calendar: fixedCalendar) == 4)

        let encoded = try JSONEncoder().encode(history)
        let decoded = try JSONDecoder().decode(ErgonomicHistory.self, from: encoded)
        #expect(decoded == history)
    }

    @Test("Adaptive interval scales smoothly when user frequently snoozes during a focus hour")
    func adaptiveIntervalFromRepeatedSnoozes() {
        var prefs = ErgonomicPreferences()
        prefs.microBreakIntervalMinutes = 30
        prefs.adaptToBehavior = true

        var profile = AdaptationProfile()
        // Record 4 snoozes around 10:00
        for _ in 0..<4 {
            profile.recordOutcome(.snoozed, exerciseID: nil, bodyRegion: nil, hour: 10)
        }
        let mult = profile.intervalMultiplier(forHour: 10)
        #expect(mult > 1.15)
        #expect(mult <= 1.40)

        let engine = ContextEngine(preferences: prefs, adaptationProfile: profile, calendar: fixedCalendar)
        let t = makeWorkdayDate(hour: 10, minute: 0)
        _ = engine.tick(snapshot: SignalSnapshot(now: t, hidIdleSeconds: 0))
        #expect(engine.effectivePostureIntervalSeconds > 30 * 60)
    }
}
