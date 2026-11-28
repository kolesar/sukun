import Foundation

public struct ScheduleInsight: Equatable, Sendable {
    public let nextMeetingTitle: String?
    public let minutesUntilNextMeeting: Int?
    public let upcomingMarathonMinutes: Int
    public let isMeetingMarathonImminent: Bool
    public let availableGapMinutes: Int?
    public let meetingsAheadCount: Int
    public let summaryBanner: String?
    public let activeMeetingLoad: EventLoad?
    public let upcomingMaxLoad: EventLoad

    public static let empty = ScheduleInsight(
        nextMeetingTitle: nil,
        minutesUntilNextMeeting: nil,
        upcomingMarathonMinutes: 0,
        isMeetingMarathonImminent: false,
        availableGapMinutes: nil,
        meetingsAheadCount: 0,
        summaryBanner: nil,
        activeMeetingLoad: nil,
        upcomingMaxLoad: .standard
    )

    public init(
        nextMeetingTitle: String?,
        minutesUntilNextMeeting: Int?,
        upcomingMarathonMinutes: Int,
        isMeetingMarathonImminent: Bool,
        availableGapMinutes: Int?,
        meetingsAheadCount: Int,
        summaryBanner: String?,
        activeMeetingLoad: EventLoad? = nil,
        upcomingMaxLoad: EventLoad = .standard
    ) {
        self.nextMeetingTitle = nextMeetingTitle
        self.minutesUntilNextMeeting = minutesUntilNextMeeting
        self.upcomingMarathonMinutes = upcomingMarathonMinutes
        self.isMeetingMarathonImminent = isMeetingMarathonImminent
        self.availableGapMinutes = availableGapMinutes
        self.meetingsAheadCount = meetingsAheadCount
        self.summaryBanner = summaryBanner
        self.activeMeetingLoad = activeMeetingLoad
        self.upcomingMaxLoad = upcomingMaxLoad
    }

    /// True when a meeting starts soon enough (2..6 min) that only a quick seated stretch makes sense.
    public var shouldPreferShortSeatedBreak: Bool {
        guard let gap = availableGapMinutes else { return false }
        return gap >= 2 && gap <= 6
    }

    /// True when either an active or upcoming block is classified as high cognitive focus.
    public var isHighCognitiveLoadContext: Bool {
        activeMeetingLoad == .highFocus || upcomingMaxLoad == .highFocus
    }
}

public enum ScheduleAnalyzer {
    /// Analyzes active & upcoming meetings within the next 4 hours to detect gaps, load, and back-to-back marathons.
    public static func analyze(
        activeEvents: [CalendarEventSummary],
        upcomingEvents: [CalendarEventSummary],
        now: Date
    ) -> ScheduleInsight {
        let upcomingMeetings = upcomingEvents
            .filter { !$0.isAllDay && $0.isBusy && $0.classification == .meeting && $0.startDate > now }
            .sorted { $0.startDate < $1.startDate }

        let activeMeetings = activeEvents
            .filter { !$0.isAllDay && $0.isBusy && $0.classification == .meeting && $0.isActive(at: now) }
            .sorted { $0.startDate < $1.startDate }

        let activeFocusBlocks = activeEvents
            .filter { !$0.isAllDay && $0.isBusy && $0.classification == .focusBlock && $0.isActive(at: now) }

        let activeLoad: EventLoad? = highestLoad(in: activeMeetings + activeFocusBlocks)
        let upcomingLoad: EventLoad = highestLoad(in: upcomingMeetings) ?? .standard

        guard let next = upcomingMeetings.first else {
            if let current = activeMeetings.first {
                let remaining = max(1, Int(ceil(current.endDate.timeIntervalSince(now) / 60)))
                return ScheduleInsight(
                    nextMeetingTitle: nil,
                    minutesUntilNextMeeting: nil,
                    upcomingMarathonMinutes: remaining,
                    isMeetingMarathonImminent: false,
                    availableGapMinutes: nil,
                    meetingsAheadCount: 0,
                    summaryBanner: "In meeting: \(current.title) (~\(remaining)m left)",
                    activeMeetingLoad: activeLoad,
                    upcomingMaxLoad: upcomingLoad
                )
            }
            if activeLoad != nil {
                return ScheduleInsight(
                    nextMeetingTitle: nil,
                    minutesUntilNextMeeting: nil,
                    upcomingMarathonMinutes: 0,
                    isMeetingMarathonImminent: false,
                    availableGapMinutes: nil,
                    meetingsAheadCount: 0,
                    summaryBanner: nil,
                    activeMeetingLoad: activeLoad,
                    upcomingMaxLoad: upcomingLoad
                )
            }
            return .empty
        }

        let minutesUntil = max(0, Int(floor(next.startDate.timeIntervalSince(now) / 60)))

        // Merge back-to-back upcoming meetings separated by <= 5 minutes
        var chainEnd = next.endDate
        for event in upcomingMeetings.dropFirst() {
            let gapSeconds = event.startDate.timeIntervalSince(chainEnd)
            if gapSeconds <= 300 {
                if event.endDate > chainEnd {
                    chainEnd = event.endDate
                }
            } else {
                break
            }
        }
        let marathonMinutes = max(0, Int(round(chainEnd.timeIntervalSince(next.startDate) / 60)))

        // Pre-meeting marathon window: >= 75 min contiguous block starting in 3..12 minutes
        let isMarathonImminent = activeMeetings.isEmpty
            && marathonMinutes >= 75
            && minutesUntil >= 3
            && minutesUntil <= 12

        let gapMinutes: Int? = (activeMeetings.isEmpty && minutesUntil <= 15) ? minutesUntil : nil

        let banner: String
        if let current = activeMeetings.first {
            let remaining = max(1, Int(ceil(current.endDate.timeIntervalSince(now) / 60)))
            banner = "In meeting: \(current.title) (~\(remaining)m left) · next: \(next.title)"
        } else if isMarathonImminent {
            banner = "\(marathonMinutes)m meeting block in \(minutesUntil)m · great window to stretch first"
        } else if minutesUntil <= 60 {
            banner = "Next: \(next.title) in \(minutesUntil)m"
        } else {
            let hours = minutesUntil / 60
            let mins = minutesUntil % 60
            let timeStr = mins > 0 ? "\(hours)h \(mins)m" : "\(hours)h"
            banner = "Clear for \(timeStr) · next: \(next.title)"
        }

        return ScheduleInsight(
            nextMeetingTitle: next.title,
            minutesUntilNextMeeting: minutesUntil,
            upcomingMarathonMinutes: marathonMinutes,
            isMeetingMarathonImminent: isMarathonImminent,
            availableGapMinutes: gapMinutes,
            meetingsAheadCount: upcomingMeetings.count,
            summaryBanner: banner,
            activeMeetingLoad: activeLoad,
            upcomingMaxLoad: upcomingLoad
        )
    }

    private static func highestLoad(in events: [CalendarEventSummary]) -> EventLoad? {
        guard !events.isEmpty else { return nil }
        if events.contains(where: { $0.load == .highFocus }) { return .highFocus }
        if events.contains(where: { $0.load == .standard }) { return .standard }
        return .light
    }
}
