import Foundation

/// A contiguous window of clock hours (e.g. `09:00–11:00`, where `endHourExclusive` is `11`).
public struct HourWindow: Equatable, Sendable {
    public let startHour: Int
    public let endHourExclusive: Int

    public init(startHour: Int, endHourExclusive: Int) {
        self.startHour = max(0, min(23, startHour))
        self.endHourExclusive = max(self.startHour + 1, min(24, endHourExclusive))
    }

    public func contains(hour: Int) -> Bool {
        hour >= startHour && hour < endHourExclusive
    }

    public var formattedRange: String {
        let endDisplay = endHourExclusive == 24 ? 0 : endHourExclusive
        return String(format: "%02d:00–%02d:00", startHour, endDisplay)
    }
}

/// Aggregated per-hour desk rhythm point used by Insights charts and the adaptive stretch engine.
public struct HourlyRhythmPoint: Equatable, Identifiable, Sendable {
    public var id: Int { hour }
    public let hour: Int
    public let avgActiveMinutes: Double
    public let avgDeepFocusMinutes: Double
    public let avgMeetingMinutes: Double
    public let acceptanceRate: Double?
    public let breakSamples: Int

    public var avgGeneralDeskMinutes: Double {
        max(0, avgActiveMinutes - avgDeepFocusMinutes)
    }

    public var totalAvgMinutes: Double {
        avgActiveMinutes + avgMeetingMinutes
    }

    public init(
        hour: Int,
        avgActiveMinutes: Double,
        avgDeepFocusMinutes: Double,
        avgMeetingMinutes: Double,
        acceptanceRate: Double? = nil,
        breakSamples: Int = 0
    ) {
        self.hour = hour
        self.avgActiveMinutes = avgActiveMinutes
        self.avgDeepFocusMinutes = avgDeepFocusMinutes
        self.avgMeetingMinutes = avgMeetingMinutes
        self.acceptanceRate = acceptanceRate
        self.breakSamples = breakSamples
    }
}

/// Pure, local-only summary of meeting patterns, hourly desk activity, peak focus hours, and break receptivity.
public struct WorkRhythmSummary: Equatable, Sendable {
    public let windowDays: Int
    public let trackedWorkDays: Int
    public let totalMeetings: Int
    public let averageMeetingsPerWorkDay: Double
    public let totalMeetingMinutes: Int
    public let averageMeetingMinutesPerWorkDay: Int
    public let totalBackToBackChains: Int
    public let meetingsByPeriod: [TimeOfDayBucket: Int]
    public let heaviestMeetingPeriod: TimeOfDayBucket?
    public let hourlyPoints: [HourlyRhythmPoint]
    public let peakFocusWindow: HourWindow?
    public let mostReceptiveBreakWindow: HourWindow?
    public let activeWorkHoursRange: ClosedRange<Int>
    public let focusSharePercent: Int

    public init(
        windowDays: Int,
        trackedWorkDays: Int,
        totalMeetings: Int,
        averageMeetingsPerWorkDay: Double,
        totalMeetingMinutes: Int,
        averageMeetingMinutesPerWorkDay: Int,
        totalBackToBackChains: Int,
        meetingsByPeriod: [TimeOfDayBucket: Int],
        heaviestMeetingPeriod: TimeOfDayBucket?,
        hourlyPoints: [HourlyRhythmPoint],
        peakFocusWindow: HourWindow?,
        mostReceptiveBreakWindow: HourWindow?,
        activeWorkHoursRange: ClosedRange<Int>,
        focusSharePercent: Int
    ) {
        self.windowDays = windowDays
        self.trackedWorkDays = trackedWorkDays
        self.totalMeetings = totalMeetings
        self.averageMeetingsPerWorkDay = averageMeetingsPerWorkDay
        self.totalMeetingMinutes = totalMeetingMinutes
        self.averageMeetingMinutesPerWorkDay = averageMeetingMinutesPerWorkDay
        self.totalBackToBackChains = totalBackToBackChains
        self.meetingsByPeriod = meetingsByPeriod
        self.heaviestMeetingPeriod = heaviestMeetingPeriod
        self.hourlyPoints = hourlyPoints
        self.peakFocusWindow = peakFocusWindow
        self.mostReceptiveBreakWindow = mostReceptiveBreakWindow
        self.activeWorkHoursRange = activeWorkHoursRange
        self.focusSharePercent = focusSharePercent
    }

    public var hasMeetingData: Bool {
        totalMeetings > 0 || totalMeetingMinutes > 0
    }

    public var hasHourlyActivityData: Bool {
        hourlyPoints.contains { $0.totalAvgMinutes >= 2.0 }
    }

    public static let empty = WorkRhythmSummary(
        windowDays: 7,
        trackedWorkDays: 0,
        totalMeetings: 0,
        averageMeetingsPerWorkDay: 0,
        totalMeetingMinutes: 0,
        averageMeetingMinutesPerWorkDay: 0,
        totalBackToBackChains: 0,
        meetingsByPeriod: [.morning: 0, .midday: 0, .afternoon: 0, .evening: 0],
        heaviestMeetingPeriod: nil,
        hourlyPoints: (0..<24).map { HourlyRhythmPoint(hour: $0, avgActiveMinutes: 0, avgDeepFocusMinutes: 0, avgMeetingMinutes: 0) },
        peakFocusWindow: nil,
        mostReceptiveBreakWindow: nil,
        activeWorkHoursRange: 8...18,
        focusSharePercent: 0
    )
}

/// Pure SRP analytics engine turning local calendar events and 7/30-day `ErgonomicHistory`
/// into actionable meeting and productivity rhythm insights.
public enum WorkRhythmAnalyzer {
    /// Summarizes one calendar day's busy meetings into a `DailyMeetingDigest`.
    /// Deduplicates overlapping/duplicate source events by ID and merges overlapping durations
    /// so double-booked slots don't inflate total meeting minutes.
    public static func makeDailyMeetingDigest(
        events: [CalendarEventSummary],
        on day: Date,
        calendar: Calendar = .current
    ) -> DailyMeetingDigest {
        let startOfDay = calendar.startOfDay(for: day)
        guard let endOfDay = calendar.date(byAdding: .day, value: 1, to: startOfDay) else {
            return .empty
        }

        // Deduplicate by event ID or identical (start, end, normalized title) across Apple/Outlook calendars
        var seenIDs: Set<String> = []
        var seenSignatures: Set<String> = []
        let filtered: [CalendarEventSummary] = events.compactMap { event in
            guard !event.isAllDay,
                  event.isBusy,
                  event.classification == .meeting,
                  event.endDate > startOfDay,
                  event.startDate < endOfDay,
                  event.endDate > event.startDate else {
                return nil
            }
            if !seenIDs.insert(event.id).inserted { return nil }
            let sig = "\(Int(event.startDate.timeIntervalSince1970))|\(Int(event.endDate.timeIntervalSince1970))|\(event.title.lowercased().trimmingCharacters(in: .whitespaces))"
            if !seenSignatures.insert(sig).inserted { return nil }
            return event
        }
        .sorted { $0.startDate < $1.startDate }

        guard !filtered.isEmpty else { return .empty }

        // Period distribution (by clamped start hour) & back-to-back chain transitions (gap <= 5 min)
        var byPeriod: [String: Int] = [:]
        var backToBackChains = 0
        var previousEnd: Date?

        var clippedIntervals: [(start: Date, end: Date)] = []
        for event in filtered {
            let clampedStart = max(startOfDay, event.startDate)
            let clampedEnd = min(endOfDay, event.endDate)
            guard clampedEnd > clampedStart else { continue }

            let startHour = calendar.component(.hour, from: clampedStart)
            let bucket = TimeOfDayBucket.from(hour: startHour)
            byPeriod[bucket.rawValue, default: 0] += 1

            if let prevEnd = previousEnd {
                let gap = clampedStart.timeIntervalSince(prevEnd)
                if gap >= 0 && gap <= 300 {
                    backToBackChains += 1
                }
            }
            previousEnd = max(previousEnd ?? clampedEnd, clampedEnd)
            clippedIntervals.append((clampedStart, clampedEnd))
        }

        // Merge overlapping intervals for accurate total meeting minutes and per-hour distribution
        let merged = mergeIntervals(clippedIntervals)
        var totalSeconds: TimeInterval = 0
        var minutesByHour: [Int: Int] = [:]

        for interval in merged {
            totalSeconds += interval.end.timeIntervalSince(interval.start)
            var cursor = interval.start
            while cursor < interval.end {
                let hour = calendar.component(.hour, from: cursor)
                guard let hourFloor = calendar.date(bySettingHour: hour, minute: 0, second: 0, of: cursor),
                      let nextHourStart = calendar.date(byAdding: .hour, value: 1, to: hourFloor) else {
                    break
                }
                let sliceEnd = min(interval.end, nextHourStart)
                let sliceMins = Int((sliceEnd.timeIntervalSince(cursor) / 60.0).rounded())
                if sliceMins > 0 {
                    minutesByHour[hour, default: 0] = min(60, (minutesByHour[hour] ?? 0) + sliceMins)
                }
                if sliceEnd <= cursor { break }
                cursor = sliceEnd
            }
        }

        return DailyMeetingDigest(
            meetingCount: filtered.count,
            meetingMinutes: Int((totalSeconds / 60.0).rounded()),
            backToBackChains: backToBackChains,
            meetingsByPeriod: byPeriod,
            meetingMinutesByHour: minutesByHour
        )
    }

    /// Aggregates local rhythm & meeting metrics across the last `windowDays` calendar days.
    public static func analyze(
        history: ErgonomicHistory,
        adaptationProfile: AdaptationProfile,
        windowDays: Int = 7,
        endingAt referenceDate: Date = Date(),
        calendar: Calendar = .current
    ) -> WorkRhythmSummary {
        let records = history.recentRecords(days: windowDays, endingAt: referenceDate, calendar: calendar)
        guard !records.isEmpty else { return .empty }

        var trackedWorkDays = 0
        var totalMeetings = 0
        var totalMeetingMinutes = 0
        var totalBackToBack = 0
        var periodTotals: [TimeOfDayBucket: Int] = [
            .morning: 0,
            .midday: 0,
            .afternoon: 0,
            .evening: 0
        ]

        var hourActiveSeconds = Array(repeating: 0.0, count: 24)
        var hourDeepFocusSeconds = Array(repeating: 0.0, count: 24)
        var hourMeetingSeconds = Array(repeating: 0.0, count: 24)
        var totalActiveSec = 0.0
        var totalDeepSec = 0.0

        for record in records {
            let stats = record.stats
            let dayTotalSec = max(
                stats.activeDeskSecondsToday,
                stats.hourlyBuckets.values.reduce(0.0) { $0 + $1.totalSeconds }
            )
            if dayTotalSec >= 900 || stats.effectiveMeetingCount > 0 || stats.totalCompletedBreaks > 0 {
                trackedWorkDays += 1
            }

            totalMeetings += stats.effectiveMeetingCount
            totalMeetingMinutes += stats.effectiveMeetingMinutes
            totalBackToBack += stats.backToBackMeetingChains

            if !stats.meetingsByPeriod.isEmpty {
                for bucket in TimeOfDayBucket.allCases {
                    periodTotals[bucket, default: 0] += stats.meetingsByPeriod[bucket.rawValue] ?? 0
                }
            } else if stats.effectiveMeetingCount > 0 {
                // Fallback when only live hardware calls were detected without calendar metadata:
                // attribute meeting presence to period buckets using hourly meeting seconds.
                for (hour, bucketStats) in stats.hourlyBuckets where bucketStats.meetingSeconds >= 180 {
                    let period = TimeOfDayBucket.from(hour: hour)
                    periodTotals[period, default: 0] += 1
                }
            }

            for (hour, bucket) in stats.hourlyBuckets where (0...23).contains(hour) {
                hourActiveSeconds[hour] += bucket.activeSeconds
                hourDeepFocusSeconds[hour] += bucket.deepFocusSeconds
                hourMeetingSeconds[hour] += bucket.meetingSeconds
                totalActiveSec += bucket.activeSeconds
                totalDeepSec += bucket.deepFocusSeconds
            }
        }

        let divisor = Double(max(1, trackedWorkDays))
        let hourlyPoints: [HourlyRhythmPoint] = (0..<24).map { hour in
            let adapt = adaptationProfile.hourlyStats[hour]
            return HourlyRhythmPoint(
                hour: hour,
                avgActiveMinutes: (hourActiveSeconds[hour] / 60.0) / divisor,
                avgDeepFocusMinutes: (hourDeepFocusSeconds[hour] / 60.0) / divisor,
                avgMeetingMinutes: (hourMeetingSeconds[hour] / 60.0) / divisor,
                acceptanceRate: (adapt?.totalSamples ?? 0) >= 2 ? adapt?.emaAcceptance : nil,
                breakSamples: adapt?.totalSamples ?? 0
            )
        }

        let heaviestPeriod = periodTotals
            .filter { $0.value > 0 }
            .max { lhs, rhs in
                if lhs.value != rhs.value { return lhs.value < rhs.value }
                return lhs.key.rawValue > rhs.key.rawValue
            }?
            .key

        let peakFocusWindow = detectPeakFocusWindow(from: hourlyPoints)
        let receptiveWindow = detectMostReceptiveBreakWindow(from: adaptationProfile)
        let hoursRange = computeDisplayHourRange(from: hourlyPoints)
        let focusShare = totalActiveSec >= 60
            ? Int(((totalDeepSec / totalActiveSec) * 100.0).rounded())
            : 0

        return WorkRhythmSummary(
            windowDays: windowDays,
            trackedWorkDays: trackedWorkDays,
            totalMeetings: totalMeetings,
            averageMeetingsPerWorkDay: Double(totalMeetings) / divisor,
            totalMeetingMinutes: totalMeetingMinutes,
            averageMeetingMinutesPerWorkDay: Int((Double(totalMeetingMinutes) / divisor).rounded()),
            totalBackToBackChains: totalBackToBack,
            meetingsByPeriod: periodTotals,
            heaviestMeetingPeriod: heaviestPeriod,
            hourlyPoints: hourlyPoints,
            peakFocusWindow: peakFocusWindow,
            mostReceptiveBreakWindow: receptiveWindow,
            activeWorkHoursRange: hoursRange,
            focusSharePercent: min(100, max(0, focusShare))
        )
    }

    // MARK: - Helpers

    private static func mergeIntervals(_ intervals: [(start: Date, end: Date)]) -> [(start: Date, end: Date)] {
        let sorted = intervals.sorted { $0.start < $1.start }
        var merged: [(start: Date, end: Date)] = []
        for interval in sorted {
            if let last = merged.last, interval.start <= last.end {
                merged[merged.count - 1].end = max(last.end, interval.end)
            } else {
                merged.append(interval)
            }
        }
        return merged
    }

    /// Finds the strongest contiguous 2-hour focus block weighted by deep-focus minutes (2x) + general desk minutes (0.6x)
    /// while penalizing meeting-heavy hours so meetings aren't mislabeled as peak solo focus.
    private static func detectPeakFocusWindow(from points: [HourlyRhythmPoint]) -> HourWindow? {
        guard points.count == 24 else { return nil }
        var bestStart: Int?
        var bestScore = 0.0

        for start in 6...21 {
            let p1 = points[start]
            let p2 = points[start + 1]
            let combinedActive = p1.avgActiveMinutes + p2.avgActiveMinutes
            guard combinedActive >= 20.0 else { continue }

            let score = (p1.avgDeepFocusMinutes + p2.avgDeepFocusMinutes) * 2.0
                + (p1.avgGeneralDeskMinutes + p2.avgGeneralDeskMinutes) * 0.6
                - (p1.avgMeetingMinutes + p2.avgMeetingMinutes) * 0.5

            if score > bestScore {
                bestScore = score
                bestStart = start
            }
        }

        guard let start = bestStart, bestScore >= 12.0 else { return nil }
        return HourWindow(startHour: start, endHourExclusive: start + 2)
    }

    /// Finds the 2-hour window with highest empirical break acceptance (`>= 3` total samples).
    private static func detectMostReceptiveBreakWindow(from profile: AdaptationProfile) -> HourWindow? {
        var bestStart: Int?
        var bestScore = 0.0

        for start in 6...21 {
            let s1 = profile.hourlyStats[start]
            let s2 = profile.hourlyStats[start + 1]
            let samples = (s1?.totalSamples ?? 0) + (s2?.totalSamples ?? 0)
            guard samples >= 3 else { continue }

            let w1 = Double(s1?.totalSamples ?? 0)
            let w2 = Double(s2?.totalSamples ?? 0)
            let weightedAcceptance = ((s1?.emaAcceptance ?? 0) * w1 + (s2?.emaAcceptance ?? 0) * w2) / max(1.0, w1 + w2)

            if weightedAcceptance > bestScore {
                bestScore = weightedAcceptance
                bestStart = start
            }
        }

        guard let start = bestStart, bestScore >= 0.65 else { return nil }
        return HourWindow(startHour: start, endHourExclusive: start + 2)
    }

    private static func computeDisplayHourRange(from points: [HourlyRhythmPoint]) -> ClosedRange<Int> {
        let activeHours = points.filter { $0.totalAvgMinutes >= 2.0 }.map(\.hour)
        guard let first = activeHours.min(), let last = activeHours.max() else {
            return 8...18
        }
        let lower = max(6, min(8, first))
        let upper = min(22, max(18, last))
        return lower...max(lower + 6, upper)
    }
}
