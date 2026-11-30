import Foundation

public enum OffDutyReason: String, Codable, Equatable, Sendable {
    case pausedByUser
    case outsideWorkHours
    case weekend
    case waitingForFirstActivity
}

public enum MeetingBlockReason: Equatable, Hashable, Sendable {
    case microphoneActive
    case cameraActive
    case fullScreenPresentation
    case focusModeActive
    case teamsCallRunning
    case teamsPresenceBusy(String)
    case appleCalendarMeeting(String)
    case outlookCalendarMeeting(String)
    case googleCalendarMeeting(String)
    case manualPause

    public var displayLabel: String {
        switch self {
        case .microphoneActive: return "Microphone active"
        case .cameraActive: return "Camera active"
        case .fullScreenPresentation: return "Full-screen / presentation"
        case .focusModeActive: return "Focus / Do Not Disturb"
        case .teamsCallRunning: return "MS Teams call"
        case .teamsPresenceBusy(let activity): return "Teams: \(activity)"
        case .appleCalendarMeeting(let title): return "Calendar: \(title)"
        case .outlookCalendarMeeting(let title): return "Outlook: \(title)"
        case .googleCalendarMeeting(let title): return "Google: \(title)"
        case .manualPause: return "Temporarily paused"
        }
    }
}

public enum ActivityMode: Equatable, Sendable {
    case offDuty(OffDutyReason)
    case working
    case away(since: Date, naturalBreakCredited: Bool)
    case deferredInMeeting(reasons: [MeetingBlockReason])
    case waitingForTypingLull
    case nudgePending(kind: BreakKind, startedAt: Date)
    case inBreak(kind: BreakKind)

    public var statusTitle: String {
        switch self {
        case .offDuty(let reason):
            switch reason {
            case .pausedByUser: return "Reminders paused"
            case .outsideWorkHours: return "Outside work hours"
            case .weekend: return "Weekend mode"
            case .waitingForFirstActivity: return "Waiting for work start"
            }
        case .working:
            return "Active at desk"
        case .away(_, let credited):
            return credited ? "Away · break credited" : "Stepped away"
        case .deferredInMeeting(let reasons):
            if let first = reasons.first {
                return "Paused · \(first.displayLabel)"
            }
            return "Paused · in meeting"
        case .waitingForTypingLull:
            return "Break due · waiting for pause"
        case .nudgePending(let kind, _):
            return "\(kind.title) ready"
        case .inBreak(let kind):
            return "In \(kind.title)"
        }
    }
}

public enum CalendarSource: String, Codable, Sendable {
    case appleEventKit
    case microsoftOutlook
    case googleCalendar
}

public enum EventClassification: String, Codable, Sendable {
    case meeting
    case focusBlock
    case personalOrAway
}

public enum EventLoad: String, Codable, Sendable {
    case light
    case standard
    case highFocus
}

public struct CalendarEventSummary: Identifiable, Codable, Equatable, Sendable {
    public let id: String
    public let title: String
    public let startDate: Date
    public let endDate: Date
    public let isAllDay: Bool
    public let isBusy: Bool
    public let source: CalendarSource
    public var classification: EventClassification
    public var load: EventLoad

    public init(
        id: String,
        title: String,
        startDate: Date,
        endDate: Date,
        isAllDay: Bool,
        isBusy: Bool,
        source: CalendarSource,
        classification: EventClassification = .meeting,
        load: EventLoad = .standard
    ) {
        self.id = id
        self.title = title
        self.startDate = startDate
        self.endDate = endDate
        self.isAllDay = isAllDay
        self.isBusy = isBusy
        self.source = source
        self.classification = classification
        self.load = load
    }

    public func isActive(at date: Date) -> Bool {
        !isAllDay && isBusy && startDate <= date && endDate > date
    }

    public func startsSoon(within seconds: TimeInterval, of date: Date) -> Bool {
        !isAllDay && isBusy && startDate > date && startDate.timeIntervalSince(date) <= seconds
    }
}

public struct TeamsPresenceSnapshot: Codable, Equatable, Sendable {
    public let availability: String
    public let activity: String
    public let fetchedAt: Date

    public init(availability: String, activity: String, fetchedAt: Date) {
        self.availability = availability
        self.activity = activity
        self.fetchedAt = fetchedAt
    }

    public var isInCallOrBusy: Bool {
        let busyActivities: Set<String> = ["InACall", "InAMeeting", "InAConferenceCall", "Presenting", "UrgentInterruptionsOnly"]
        let busyAvailability: Set<String> = ["Busy", "DoNotDisturb"]
        return busyActivities.contains(activity) || (busyAvailability.contains(availability) && activity != "Available")
    }
}

public struct SignalSnapshot: Equatable, Sendable {
    public let now: Date
    public let hidIdleSeconds: TimeInterval
    public let isScreenLockedOrAsleep: Bool
    public let isMicrophoneActive: Bool
    public let isCameraActive: Bool
    public let isFullScreenPresentation: Bool
    public let isFocusModeActive: Bool
    public let isTeamsRunning: Bool
    public let activeCalendarEvents: [CalendarEventSummary]
    public let upcomingCalendarEvents: [CalendarEventSummary]
    public let teamsPresence: TeamsPresenceSnapshot?
    public let manualPauseUntil: Date?
    public let isBreakOverlayVisible: Bool
    public let frontmostAppCategory: WorkAppCategory
    public let frontmostAppName: String?
    public let scheduleInsight: ScheduleInsight
    public let adaptiveIntervalMultiplier: Double
    /// Seconds elapsed since the user last switched frontmost applications (natural task-transition breakpoint).
    public let secondsSinceAppSwitch: TimeInterval?
    /// True when the current hour falls inside the user's learned peak focus window (Mark et al., CHI 2014).
    public let isInPeakFocusWindow: Bool

    public init(
        now: Date = Date(),
        hidIdleSeconds: TimeInterval = 0,
        isScreenLockedOrAsleep: Bool = false,
        isMicrophoneActive: Bool = false,
        isCameraActive: Bool = false,
        isFullScreenPresentation: Bool = false,
        isFocusModeActive: Bool = false,
        isTeamsRunning: Bool = false,
        activeCalendarEvents: [CalendarEventSummary] = [],
        upcomingCalendarEvents: [CalendarEventSummary] = [],
        teamsPresence: TeamsPresenceSnapshot? = nil,
        manualPauseUntil: Date? = nil,
        isBreakOverlayVisible: Bool = false,
        frontmostAppCategory: WorkAppCategory = .other,
        frontmostAppName: String? = nil,
        scheduleInsight: ScheduleInsight = .empty,
        adaptiveIntervalMultiplier: Double = 1.0,
        secondsSinceAppSwitch: TimeInterval? = nil,
        isInPeakFocusWindow: Bool = false
    ) {
        self.now = now
        self.hidIdleSeconds = hidIdleSeconds
        self.isScreenLockedOrAsleep = isScreenLockedOrAsleep
        self.isMicrophoneActive = isMicrophoneActive
        self.isCameraActive = isCameraActive
        self.isFullScreenPresentation = isFullScreenPresentation
        self.isFocusModeActive = isFocusModeActive
        self.isTeamsRunning = isTeamsRunning
        self.activeCalendarEvents = activeCalendarEvents
        self.upcomingCalendarEvents = upcomingCalendarEvents
        self.teamsPresence = teamsPresence
        self.manualPauseUntil = manualPauseUntil
        self.isBreakOverlayVisible = isBreakOverlayVisible
        self.frontmostAppCategory = frontmostAppCategory
        self.frontmostAppName = frontmostAppName
        self.scheduleInsight = scheduleInsight
        self.adaptiveIntervalMultiplier = adaptiveIntervalMultiplier
        self.secondsSinceAppSwitch = secondsSinceAppSwitch
        self.isInPeakFocusWindow = isInPeakFocusWindow
    }
}

/// Per-hour local-only activity telemetry (no window titles, keystrokes, or cloud storage).
public struct HourlyActivityBucket: Codable, Equatable, Sendable {
    /// Active non-meeting desk work seconds during this clock hour.
    public var activeSeconds: TimeInterval = 0
    /// Subset of `activeSeconds` spent in deep cognitive work (coding, writing, design).
    public var deepFocusSeconds: TimeInterval = 0
    /// Seconds spent in calls, calendar meetings, or presentations during this clock hour.
    public var meetingSeconds: TimeInterval = 0

    public init(
        activeSeconds: TimeInterval = 0,
        deepFocusSeconds: TimeInterval = 0,
        meetingSeconds: TimeInterval = 0
    ) {
        self.activeSeconds = activeSeconds
        self.deepFocusSeconds = deepFocusSeconds
        self.meetingSeconds = meetingSeconds
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        activeSeconds = try container.decodeIfPresent(TimeInterval.self, forKey: .activeSeconds) ?? 0
        deepFocusSeconds = try container.decodeIfPresent(TimeInterval.self, forKey: .deepFocusSeconds) ?? 0
        meetingSeconds = try container.decodeIfPresent(TimeInterval.self, forKey: .meetingSeconds) ?? 0
    }

    public var totalSeconds: TimeInterval {
        activeSeconds + meetingSeconds
    }
}

/// Summary of one calendar day's busy meetings computed locally from EventKit / Microsoft Graph events.
public struct DailyMeetingDigest: Codable, Equatable, Sendable {
    public var meetingCount: Int
    public var meetingMinutes: Int
    public var backToBackChains: Int
    /// Meeting counts keyed by `TimeOfDayBucket.rawValue` ("morning", "midday", "afternoon", "evening").
    public var meetingsByPeriod: [String: Int]
    /// Scheduled meeting minutes per clock hour (0...23).
    public var meetingMinutesByHour: [Int: Int]

    public static let empty = DailyMeetingDigest(
        meetingCount: 0,
        meetingMinutes: 0,
        backToBackChains: 0,
        meetingsByPeriod: [:],
        meetingMinutesByHour: [:]
    )

    public init(
        meetingCount: Int = 0,
        meetingMinutes: Int = 0,
        backToBackChains: Int = 0,
        meetingsByPeriod: [String: Int] = [:],
        meetingMinutesByHour: [Int: Int] = [:]
    ) {
        self.meetingCount = meetingCount
        self.meetingMinutes = meetingMinutes
        self.backToBackChains = backToBackChains
        self.meetingsByPeriod = meetingsByPeriod
        self.meetingMinutesByHour = meetingMinutesByHour
    }
}

/// Sedentary bout duration buckets grounded in Diaz et al. (Annals of Internal Medicine 2017):
/// bouts <30m carry meaningfully lower cardiometabolic risk than unbroken >=60m sitting blocks.
public enum SittingBoutBucket: String, CaseIterable, Codable, Sendable {
    case under30m
    case between30And60m
    case over60m

    public var displayName: String {
        switch self {
        case .under30m: return "Under 30m"
        case .between30And60m: return "30–60m"
        case .over60m: return "60m+"
        }
    }
}

public struct DailyErgonomicStats: Codable, Equatable, Sendable {
    public var dateKey: String
    public var stretchesCompleted: Int = 0
    public var eyeResetsCompleted: Int = 0
    public var walkingBreaksCompleted: Int = 0
    public var naturalBreaksCredited: Int = 0
    public var breaksSkipped: Int = 0
    public var activeDeskSecondsToday: TimeInterval = 0
    public var continuousSittingSeconds: TimeInterval = 0
    public var longestSittingStreakSeconds: TimeInterval = 0
    public var recentExerciseIDs: [String] = []
    public var recentRegions: [BodyRegion] = []
    /// Completed sedentary sitting bouts grouped by `SittingBoutBucket.rawValue`.
    public var sittingBoutCounts: [String: Int] = [:]
    /// Completed stretches grouped by `BodyRegion.rawValue`.
    public var regionCounts: [String: Int] = [:]
    /// Per-hour local desk/focus/meeting rhythm keyed by clock hour `0...23`.
    public var hourlyBuckets: [Int: HourlyActivityBucket] = [:]
    /// Today's busy meeting count derived from local calendars (EventKit / Outlook).
    public var calendarMeetingCount: Int = 0
    /// Total merged busy calendar meeting minutes today.
    public var calendarMeetingMinutes: Int = 0
    /// Number of back-to-back calendar meeting transitions (gap <= 5 min) today.
    public var backToBackMeetingChains: Int = 0
    /// Meeting counts grouped by `TimeOfDayBucket.rawValue`.
    public var meetingsByPeriod: [String: Int] = [:]
    /// Hardware/Teams live call sessions (>= 3 min) detected directly on this Mac (works even without Calendar).
    public var liveCallSessionsCount: Int = 0

    public init(dateKey: String = DailyErgonomicStats.makeDateKey(for: Date())) {
        self.dateKey = dateKey
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let defaults = DailyErgonomicStats()
        dateKey = try container.decodeIfPresent(String.self, forKey: .dateKey) ?? defaults.dateKey
        stretchesCompleted = try container.decodeIfPresent(Int.self, forKey: .stretchesCompleted) ?? 0
        eyeResetsCompleted = try container.decodeIfPresent(Int.self, forKey: .eyeResetsCompleted) ?? 0
        walkingBreaksCompleted = try container.decodeIfPresent(Int.self, forKey: .walkingBreaksCompleted) ?? 0
        naturalBreaksCredited = try container.decodeIfPresent(Int.self, forKey: .naturalBreaksCredited) ?? 0
        breaksSkipped = try container.decodeIfPresent(Int.self, forKey: .breaksSkipped) ?? 0
        activeDeskSecondsToday = try container.decodeIfPresent(TimeInterval.self, forKey: .activeDeskSecondsToday) ?? 0
        continuousSittingSeconds = try container.decodeIfPresent(TimeInterval.self, forKey: .continuousSittingSeconds) ?? 0
        longestSittingStreakSeconds = try container.decodeIfPresent(TimeInterval.self, forKey: .longestSittingStreakSeconds) ?? 0
        recentExerciseIDs = try container.decodeIfPresent([String].self, forKey: .recentExerciseIDs) ?? []
        recentRegions = try container.decodeIfPresent([BodyRegion].self, forKey: .recentRegions) ?? []
        sittingBoutCounts = try container.decodeIfPresent([String: Int].self, forKey: .sittingBoutCounts) ?? [:]
        regionCounts = try container.decodeIfPresent([String: Int].self, forKey: .regionCounts) ?? [:]
        hourlyBuckets = try container.decodeIfPresent([Int: HourlyActivityBucket].self, forKey: .hourlyBuckets) ?? [:]
        calendarMeetingCount = try container.decodeIfPresent(Int.self, forKey: .calendarMeetingCount) ?? 0
        calendarMeetingMinutes = try container.decodeIfPresent(Int.self, forKey: .calendarMeetingMinutes) ?? 0
        backToBackMeetingChains = try container.decodeIfPresent(Int.self, forKey: .backToBackMeetingChains) ?? 0
        meetingsByPeriod = try container.decodeIfPresent([String: Int].self, forKey: .meetingsByPeriod) ?? [:]
        liveCallSessionsCount = try container.decodeIfPresent(Int.self, forKey: .liveCallSessionsCount) ?? 0
    }

    public static func makeDateKey(for date: Date, calendar: Calendar = .current) -> String {
        let comps = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", comps.year ?? 0, comps.month ?? 0, comps.day ?? 0)
    }

    public mutating func recordCompleted(_ exercise: Exercise) {
        switch exercise.breakKind {
        case .eyeReset2020:
            eyeResetsCompleted += 1
        case .microStretch:
            stretchesCompleted += 1
        case .walkingBreak:
            walkingBreaksCompleted += 1
            stretchesCompleted += 1
        }
        regionCounts[exercise.bodyRegion.rawValue, default: 0] += 1
        if exercise.breakKind != .eyeReset2020 {
            recentExerciseIDs.append(exercise.id)
            if recentExerciseIDs.count > 12 { recentExerciseIDs.removeFirst() }
            recentRegions.append(exercise.bodyRegion)
            if recentRegions.count > 8 { recentRegions.removeFirst() }
        }
    }

    /// Accumulates local hourly activity telemetry (`0...23`), capped at 3600s per bucket to guard against anomalies.
    public mutating func recordHourlyTick(
        hour: Int,
        seconds: TimeInterval,
        isDeepFocus: Bool,
        isMeeting: Bool
    ) {
        guard seconds > 0 else { return }
        let clampedHour = max(0, min(23, hour))
        var bucket = hourlyBuckets[clampedHour] ?? HourlyActivityBucket()
        if isMeeting {
            bucket.meetingSeconds = min(3600, bucket.meetingSeconds + seconds)
        } else {
            bucket.activeSeconds = min(3600, bucket.activeSeconds + seconds)
            if isDeepFocus {
                bucket.deepFocusSeconds = min(bucket.activeSeconds, bucket.deepFocusSeconds + seconds)
            }
        }
        hourlyBuckets[clampedHour] = bucket
    }

    /// Idempotently merges today's full-day calendar digest so morning meetings are captured even if Sukun launched mid-day.
    public mutating func applyCalendarMeetingDigest(_ digest: DailyMeetingDigest) {
        calendarMeetingCount = digest.meetingCount
        calendarMeetingMinutes = digest.meetingMinutes
        backToBackMeetingChains = digest.backToBackChains
        if !digest.meetingsByPeriod.isEmpty || digest.meetingCount == 0 {
            meetingsByPeriod = digest.meetingsByPeriod
        }
        for (hour, mins) in digest.meetingMinutesByHour where mins > 0 {
            let clampedHour = max(0, min(23, hour))
            var bucket = hourlyBuckets[clampedHour] ?? HourlyActivityBucket()
            bucket.meetingSeconds = min(3600, max(bucket.meetingSeconds, TimeInterval(mins * 60)))
            hourlyBuckets[clampedHour] = bucket
        }
    }

    /// Records a finished sitting bout (>= 5 min) into `<30m`, `30–60m`, or `>60m` buckets.
    public mutating func recordSittingBout(durationSeconds: TimeInterval) {
        guard durationSeconds >= 300 else { return }
        let minutes = durationSeconds / 60.0
        let bucket: SittingBoutBucket
        if minutes < 30.0 {
            bucket = .under30m
        } else if minutes < 60.0 {
            bucket = .between30And60m
        } else {
            bucket = .over60m
        }
        sittingBoutCounts[bucket.rawValue, default: 0] += 1
    }

    public func boutCount(for bucket: SittingBoutBucket) -> Int {
        sittingBoutCounts[bucket.rawValue] ?? 0
    }

    public var totalCompletedBreaks: Int {
        stretchesCompleted + naturalBreaksCredited
    }

    public var totalHourlyMeetingSeconds: TimeInterval {
        hourlyBuckets.values.reduce(0) { $0 + $1.meetingSeconds }
    }

    public var totalHourlyDeepFocusSeconds: TimeInterval {
        hourlyBuckets.values.reduce(0) { $0 + $1.deepFocusSeconds }
    }

    public var effectiveMeetingCount: Int {
        max(calendarMeetingCount, liveCallSessionsCount)
    }

    public var effectiveMeetingMinutes: Int {
        max(calendarMeetingMinutes, Int((totalHourlyMeetingSeconds / 60.0).rounded()))
    }
}

/// Persisted snapshot of one calendar day's ergonomic rhythm and private prayer completions.
public struct DailyHistoryRecord: Codable, Equatable, Identifiable, Sendable {
    public var id: String { dateKey }
    public var dateKey: String
    public var stats: DailyErgonomicStats
    public var completedPrayers: [PrayerName]

    public init(
        dateKey: String,
        stats: DailyErgonomicStats,
        completedPrayers: [PrayerName] = []
    ) {
        self.dateKey = dateKey
        self.stats = stats
        self.completedPrayers = completedPrayers
    }

    public var completedPrayerSet: Set<PrayerName> {
        Set(completedPrayers)
    }
}

/// Rolling 30-day local-only wellness and private prayer history for anti-guilt trend insights.
public struct ErgonomicHistory: Codable, Equatable, Sendable {
    public var recordsByDateKey: [String: DailyHistoryRecord] = [:]

    public init(recordsByDateKey: [String: DailyHistoryRecord] = [:]) {
        self.recordsByDateKey = recordsByDateKey
    }

    public mutating func upsert(
        stats: DailyErgonomicStats,
        completedPrayers: Set<PrayerName>? = nil,
        maxDays: Int = 30
    ) {
        let existingPrayers = recordsByDateKey[stats.dateKey]?.completedPrayers ?? []
        let resolvedPrayers: [PrayerName]
        if let completedPrayers {
            resolvedPrayers = PrayerName.obligatoryPrayers.filter { completedPrayers.contains($0) }
        } else {
            resolvedPrayers = existingPrayers
        }
        recordsByDateKey[stats.dateKey] = DailyHistoryRecord(
            dateKey: stats.dateKey,
            stats: stats,
            completedPrayers: resolvedPrayers
        )
        prune(keepingLatest: maxDays)
    }

    public mutating func updateCompletedPrayers(_ prayers: Set<PrayerName>, forDateKey dateKey: String, maxDays: Int = 30) {
        let ordered = PrayerName.obligatoryPrayers.filter { prayers.contains($0) }
        if var existing = recordsByDateKey[dateKey] {
            existing.completedPrayers = ordered
            recordsByDateKey[dateKey] = existing
        } else {
            recordsByDateKey[dateKey] = DailyHistoryRecord(
                dateKey: dateKey,
                stats: DailyErgonomicStats(dateKey: dateKey),
                completedPrayers: ordered
            )
        }
        prune(keepingLatest: maxDays)
    }

    public func completedPrayers(forDateKey dateKey: String) -> Set<PrayerName> {
        recordsByDateKey[dateKey]?.completedPrayerSet ?? []
    }

    /// Returns records ordered chronologically (oldest -> newest) for the last `days` calendar days ending at `referenceDate`.
    public func recentRecords(
        days: Int = 7,
        endingAt referenceDate: Date = Date(),
        calendar: Calendar = .current
    ) -> [DailyHistoryRecord] {
        guard days > 0 else { return [] }
        return (0..<days).reversed().compactMap { offset in
            guard let day = calendar.date(byAdding: .day, value: -offset, to: referenceDate) else { return nil }
            let key = DailyErgonomicStats.makeDateKey(for: day, calendar: calendar)
            return recordsByDateKey[key] ?? DailyHistoryRecord(dateKey: key, stats: DailyErgonomicStats(dateKey: key))
        }
    }

    /// Anti-guilt rolling consistency: count of days in the window where the user took at least one movement or natural break.
    public func activeMovementDays(
        inLast days: Int = 7,
        endingAt referenceDate: Date = Date(),
        calendar: Calendar = .current
    ) -> Int {
        recentRecords(days: days, endingAt: referenceDate, calendar: calendar)
            .filter { $0.stats.totalCompletedBreaks > 0 }
            .count
    }

    public func sittingBoutTotals(
        inLast days: Int = 7,
        endingAt referenceDate: Date = Date(),
        calendar: Calendar = .current
    ) -> [SittingBoutBucket: Int] {
        var totals: [SittingBoutBucket: Int] = [.under30m: 0, .between30And60m: 0, .over60m: 0]
        for record in recentRecords(days: days, endingAt: referenceDate, calendar: calendar) {
            for bucket in SittingBoutBucket.allCases {
                totals[bucket, default: 0] += record.stats.boutCount(for: bucket)
            }
        }
        return totals
    }

    public func regionBreakdown(
        inLast days: Int = 7,
        endingAt referenceDate: Date = Date(),
        calendar: Calendar = .current
    ) -> [BodyRegion: Int] {
        var totals: [BodyRegion: Int] = [:]
        for record in recentRecords(days: days, endingAt: referenceDate, calendar: calendar) {
            for (raw, count) in record.stats.regionCounts {
                if let region = BodyRegion(rawValue: raw) {
                    totals[region, default: 0] += count
                }
            }
        }
        return totals
    }

    private mutating func prune(keepingLatest maxDays: Int) {
        guard recordsByDateKey.count > maxDays else { return }
        let sortedKeys = recordsByDateKey.keys.sorted()
        let overflow = sortedKeys.count - maxDays
        for key in sortedKeys.prefix(overflow) {
            recordsByDateKey.removeValue(forKey: key)
        }
    }
}

public enum ContextAction: Equatable, Sendable {
    case none
    case showNudge(kind: BreakKind, reason: String)
    case showEyeResetNudge(reason: String)
    case escalateToFullScreen(kind: BreakKind, reason: String)
    case dismissPrompts(reason: String)
}
