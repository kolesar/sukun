import Foundation
import SukunCore
import Testing

@Suite("Work Rhythm Analytics & Adaptive Break Policy")
struct WorkRhythmAndAdaptivePolicyTests {
    private let utcCalendar: Calendar = {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        return cal
    }()

    private func makeDate(day: Int = 25, hour: Int, minute: Int = 0) -> Date {
        var comps = DateComponents()
        comps.year = 2026
        comps.month = 11
        comps.day = day
        comps.hour = hour
        comps.minute = minute
        return utcCalendar.date(from: comps)!
    }

    // MARK: - Backward Compatibility

    @Test("Legacy DailyErgonomicStats JSON decodes cleanly with zeroed rhythm & meeting defaults")
    func legacyStatsDecodingBackwardCompatibility() throws {
        let legacyJSON = """
        {
            "dateKey": "2026-11-25",
            "stretchesCompleted": 4,
            "eyeResetsCompleted": 6,
            "walkingBreaksCompleted": 1,
            "naturalBreaksCredited": 2,
            "breaksSkipped": 1,
            "activeDeskSecondsToday": 7200,
            "continuousSittingSeconds": 600,
            "longestSittingStreakSeconds": 2400,
            "recentExerciseIDs": ["chin-tucks"],
            "recentRegions": ["neck"],
            "sittingBoutCounts": {"under30m": 2},
            "regionCounts": {"neck": 2}
        }
        """
        let data = try #require(legacyJSON.data(using: .utf8))
        let decoded = try JSONDecoder().decode(DailyErgonomicStats.self, from: data)

        #expect(decoded.dateKey == "2026-11-25")
        #expect(decoded.stretchesCompleted == 4)
        #expect(decoded.hourlyBuckets.isEmpty)
        #expect(decoded.calendarMeetingCount == 0)
        #expect(decoded.calendarMeetingMinutes == 0)
        #expect(decoded.backToBackMeetingChains == 0)
        #expect(decoded.meetingsByPeriod.isEmpty)
        #expect(decoded.liveCallSessionsCount == 0)
    }

    // MARK: - Daily Meeting Digest

    @Test("makeDailyMeetingDigest deduplicates, merges overlaps, counts back-to-back chains, and buckets periods")
    func dailyMeetingDigestComputation() {
        let day = makeDate(hour: 12)
        let events: [CalendarEventSummary] = [
            // Morning standup 09:00–09:30
            CalendarEventSummary(
                id: "m1", title: "Standup",
                startDate: makeDate(hour: 9, minute: 0),
                endDate: makeDate(hour: 9, minute: 30),
                isAllDay: false, isBusy: true, source: .appleEventKit, classification: .meeting
            ),
            // Duplicate of same meeting synced from Outlook (should deduplicate by signature)
            CalendarEventSummary(
                id: "m1-outlook", title: "Standup",
                startDate: makeDate(hour: 9, minute: 0),
                endDate: makeDate(hour: 9, minute: 30),
                isAllDay: false, isBusy: true, source: .microsoftOutlook, classification: .meeting
            ),
            // Back-to-back morning design review 09:30–10:30 (0m gap -> chain #1)
            CalendarEventSummary(
                id: "m2", title: "Design Review",
                startDate: makeDate(hour: 9, minute: 30),
                endDate: makeDate(hour: 10, minute: 30),
                isAllDay: false, isBusy: true, source: .appleEventKit, classification: .meeting
            ),
            // Midday overlapping double-book 13:00–13:45 and 13:15–14:00 (merged = 60m, not 90m)
            CalendarEventSummary(
                id: "m3", title: "Sync A",
                startDate: makeDate(hour: 13, minute: 0),
                endDate: makeDate(hour: 13, minute: 45),
                isAllDay: false, isBusy: true, source: .appleEventKit, classification: .meeting
            ),
            CalendarEventSummary(
                id: "m4", title: "Sync B",
                startDate: makeDate(hour: 13, minute: 15),
                endDate: makeDate(hour: 14, minute: 0),
                isAllDay: false, isBusy: true, source: .appleEventKit, classification: .meeting
            ),
            // Focus block & all-day events must be excluded from meeting counts
            CalendarEventSummary(
                id: "f1", title: "Deep Work",
                startDate: makeDate(hour: 15, minute: 0),
                endDate: makeDate(hour: 17, minute: 0),
                isAllDay: false, isBusy: true, source: .appleEventKit, classification: .focusBlock
            ),
            CalendarEventSummary(
                id: "a1", title: "Company Holiday",
                startDate: makeDate(hour: 0, minute: 0),
                endDate: makeDate(hour: 23, minute: 59),
                isAllDay: true, isBusy: true, source: .appleEventKit, classification: .meeting
            )
        ]

        let digest = WorkRhythmAnalyzer.makeDailyMeetingDigest(events: events, on: day, calendar: utcCalendar)

        #expect(digest.meetingCount == 4)
        // 09:00–10:30 (90m) + merged 13:00–14:00 (60m) = 150m
        #expect(digest.meetingMinutes == 150)
        #expect(digest.backToBackChains == 1)
        #expect(digest.meetingsByPeriod[TimeOfDayBucket.morning.rawValue] == 2)
        #expect(digest.meetingsByPeriod[TimeOfDayBucket.midday.rawValue] == 2)
        #expect(digest.meetingMinutesByHour[9] == 60)
        #expect(digest.meetingMinutesByHour[10] == 30)
        #expect(digest.meetingMinutesByHour[13] == 60)
    }

    // MARK: - Peak Focus & Work Rhythm Summary

    @Test("WorkRhythmAnalyzer detects peak focus window, heaviest meeting period, and receptive break hours")
    func workRhythmPeakFocusAndMeetings() {
        var history = ErgonomicHistory()
        let refDay = makeDate(day: 25, hour: 17)

        for offset in 0..<3 {
            let dayDate = makeDate(day: 25 - offset, hour: 12)
            let key = DailyErgonomicStats.makeDateKey(for: dayDate, calendar: utcCalendar)
            var stats = DailyErgonomicStats(dateKey: key)
            stats.activeDeskSecondsToday = 6 * 3600
            // Strong deep focus at 09:00–11:00 (50m each hour)
            stats.recordHourlyTick(hour: 9, seconds: 3000, isDeepFocus: true, isMeeting: false)
            stats.recordHourlyTick(hour: 10, seconds: 3000, isDeepFocus: true, isMeeting: false)
            // Lighter general work at 11:00
            stats.recordHourlyTick(hour: 11, seconds: 1800, isDeepFocus: false, isMeeting: false)
            // Afternoon meetings at 15:00 & 16:00
            stats.applyCalendarMeetingDigest(
                DailyMeetingDigest(
                    meetingCount: 3,
                    meetingMinutes: 120,
                    backToBackChains: 1,
                    meetingsByPeriod: [
                        TimeOfDayBucket.morning.rawValue: 1,
                        TimeOfDayBucket.afternoon.rawValue: 2
                    ],
                    meetingMinutesByHour: [15: 60, 16: 60]
                )
            )
            history.upsert(stats: stats)
        }

        var profile = AdaptationProfile()
        // High break completion around 14:00–15:00
        for _ in 0..<4 {
            profile.recordOutcome(.completed, exerciseID: "chin-tucks", bodyRegion: .neck, hour: 14)
        }

        let summary = WorkRhythmAnalyzer.analyze(
            history: history,
            adaptationProfile: profile,
            windowDays: 7,
            endingAt: refDay,
            calendar: utcCalendar
        )

        #expect(summary.trackedWorkDays == 3)
        #expect(summary.totalMeetings == 9)
        #expect(summary.totalBackToBackChains == 3)
        #expect(summary.heaviestMeetingPeriod == .afternoon)
        #expect(summary.peakFocusWindow == HourWindow(startHour: 9, endHourExclusive: 11))
        #expect(summary.mostReceptiveBreakWindow?.contains(hour: 14) == true)
        #expect(summary.focusSharePercent > 70)
    }

    // MARK: - Science-Backed Adaptive Break Policy

    @Test("Post-lunch window (12:30–15:00) biases standing breaks unless seated-constrained")
    func postLunchStandingBias() {
        let postLunch = makeDate(hour: 13, minute: 15)
        let openGuidance = AdaptiveBreakPolicy.evaluate(
            at: postLunch,
            workCategory: .readingOrBrowsing,
            scheduleInsight: .empty,
            adaptationProfile: AdaptationProfile(),
            rhythmSummary: nil,
            continuousSittingMinutes: 30,
            recentMeetingMinutes: 0,
            calendar: utcCalendar
        )

        #expect(openGuidance.preferStanding == true)
        #expect(openGuidance.isPostLunchMetabolicWindow == true)
        #expect(openGuidance.priorityRegions.contains(.legs) || openGuidance.priorityRegions.contains(.hips))

        // When a meeting starts in 5 minutes (short seated break constraint), standing must yield to seated
        let imminentMeeting = CalendarEventSummary(
            id: "soon",
            title: "Client Sync",
            startDate: postLunch.addingTimeInterval(5 * 60),
            endDate: postLunch.addingTimeInterval(35 * 60),
            isAllDay: false,
            isBusy: true,
            source: .appleEventKit,
            classification: .meeting
        )
        let seatedInsight = ScheduleAnalyzer.analyze(
            activeEvents: [],
            upcomingEvents: [imminentMeeting],
            now: postLunch
        )
        #expect(seatedInsight.shouldPreferShortSeatedBreak == true)

        let constrainedGuidance = AdaptiveBreakPolicy.evaluate(
            at: postLunch,
            workCategory: .readingOrBrowsing,
            scheduleInsight: seatedInsight,
            adaptationProfile: AdaptationProfile(),
            rhythmSummary: nil,
            continuousSittingMinutes: 30,
            recentMeetingMinutes: 0,
            calendar: utcCalendar
        )

        #expect(constrainedGuidance.preferStanding == false)
    }

    @Test("Post-meeting decompression prioritizes neck, shoulders, and chest after >=20m meetings")
    func postMeetingDecompressionGuidance() {
        let now = makeDate(hour: 11, minute: 5)
        let guidance = AdaptiveBreakPolicy.evaluate(
            at: now,
            workCategory: .videoOrComms,
            scheduleInsight: .empty,
            adaptationProfile: AdaptationProfile(),
            rhythmSummary: nil,
            continuousSittingMinutes: 35,
            recentMeetingMinutes: 30,
            calendar: utcCalendar
        )

        #expect(guidance.preferDecompression == true)
        #expect(guidance.priorityRegions == [.neck, .shoulders, .chest])
        #expect(guidance.headlineReason?.contains("30m meeting") == true)
    }

    @Test("Peak focus window gently protects deep coding/writing flow with calmer pacing")
    func peakFocusFlowProtection() {
        let summary = WorkRhythmSummary(
            windowDays: 7,
            trackedWorkDays: 5,
            totalMeetings: 5,
            averageMeetingsPerWorkDay: 1.0,
            totalMeetingMinutes: 150,
            averageMeetingMinutesPerWorkDay: 30,
            totalBackToBackChains: 0,
            meetingsByPeriod: [.morning: 1, .midday: 1, .afternoon: 3, .evening: 0],
            heaviestMeetingPeriod: .afternoon,
            hourlyPoints: WorkRhythmSummary.empty.hourlyPoints,
            peakFocusWindow: HourWindow(startHour: 9, endHourExclusive: 11),
            mostReceptiveBreakWindow: nil,
            activeWorkHoursRange: 8...18,
            focusSharePercent: 68
        )

        let inPeak = AdaptiveBreakPolicy.evaluate(
            at: makeDate(hour: 9, minute: 30),
            workCategory: .codingAndWriting,
            scheduleInsight: .empty,
            adaptationProfile: AdaptationProfile(),
            rhythmSummary: summary,
            continuousSittingMinutes: 25,
            calendar: utcCalendar
        )

        let outsidePeak = AdaptiveBreakPolicy.evaluate(
            at: makeDate(hour: 14, minute: 30),
            workCategory: .codingAndWriting,
            scheduleInsight: .empty,
            adaptationProfile: AdaptationProfile(),
            rhythmSummary: summary,
            continuousSittingMinutes: 25,
            calendar: utcCalendar
        )

        #expect(inPeak.isPeakFocusProtectionActive == true)
        #expect(inPeak.pacingMultiplier > outsidePeak.pacingMultiplier)
        #expect(inPeak.pacingMultiplier <= 1.45)
    }

    @MainActor
    @Test("ContextEngine accumulates hourly deep focus & meeting buckets and tracks recent meeting duration")
    func contextEngineHourlyTelemetryAndMeetingCompletion() {
        var prefs = ErgonomicPreferences()
        prefs.startHour = 8
        prefs.endHour = 18
        prefs.microBreakIntervalMinutes = 45
        prefs.eyeResetEnabled = false

        let engine = ContextEngine(preferences: prefs, calendar: utcCalendar)
        var t = makeDate(hour: 10, minute: 0)

        // 5 minutes of deep coding at 10:00
        _ = engine.tick(snapshot: SignalSnapshot(now: t, hidIdleSeconds: 0, frontmostAppCategory: .codingAndWriting))
        for _ in 0..<60 {
            t = t.addingTimeInterval(5)
            _ = engine.tick(snapshot: SignalSnapshot(now: t, hidIdleSeconds: 1, frontmostAppCategory: .codingAndWriting))
        }

        let bucket10 = engine.stats.hourlyBuckets[10]
        #expect((bucket10?.activeSeconds ?? 0) >= 295)
        #expect((bucket10?.deepFocusSeconds ?? 0) >= 295)

        // 20 minutes in a Teams/mic call at 10:05–10:25
        for _ in 0..<240 {
            t = t.addingTimeInterval(5)
            _ = engine.tick(snapshot: SignalSnapshot(
                now: t,
                hidIdleSeconds: 120,
                isMicrophoneActive: true,
                isTeamsRunning: true
            ))
        }

        // End call at 10:25:05
        t = t.addingTimeInterval(5)
        _ = engine.tick(snapshot: SignalSnapshot(now: t, hidIdleSeconds: 0, frontmostAppCategory: .codingAndWriting))

        #expect(engine.stats.liveCallSessionsCount == 1)
        #expect((engine.stats.hourlyBuckets[10]?.meetingSeconds ?? 0) >= 1190)
        #expect(engine.recentCompletedMeetingMinutes(at: t) == 20)

        // Completing a stretch clears the recent-meeting decompression flag
        engine.markBreakCompleted(exercise: ExerciseLibrary.exercises[0], at: t.addingTimeInterval(10))
        #expect(engine.recentCompletedMeetingMinutes(at: t.addingTimeInterval(15)) == 0)
    }

    @MainActor
    @Test("BreakCoachService selects standing stretch in post-lunch window when sitting >= 25m")
    func breakCoachPostLunchStandingSelection() {
        let coach = BreakCoachService()
        var stats = DailyErgonomicStats()
        stats.continuousSittingSeconds = 30 * 60

        var localComps = DateComponents()
        localComps.year = 2026
        localComps.month = 11
        localComps.day = 25
        localComps.hour = 13
        localComps.minute = 30
        let localPostLunch = Calendar.current.date(from: localComps) ?? makeDate(hour: 13, minute: 30)

        let context = BreakCoachContext(
            kind: .microStretch,
            reason: "30 min of continuous desk work",
            stats: stats,
            workCategory: .readingOrBrowsing,
            now: localPostLunch
        )

        let rec = coach.instantRecommendation(context: context)
        #expect(rec.exercise.requiresStanding == true)
    }
}
