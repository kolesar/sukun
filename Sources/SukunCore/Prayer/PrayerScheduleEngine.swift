import Foundation

/// Deterministic engine that resolves custom prayer rules (e.g., seasonal Dhuhr or sunrise-relative Fajr),
/// tracks prayer windows, and delivers smart, context-aware prayer notifications.
@MainActor
public final class PrayerScheduleEngine {
    public private(set) var completedPrayersToday: Set<PrayerName> = []
    public private(set) var completedDateKey: String = ""
    private var firedAlertKeys: Set<String> = []
    private var typingDeferralStartedAt: [String: Date] = [:]
    private var snoozedPrayerUntil: [PrayerName: Date] = [:]
    private let calendar: Calendar

    public init(calendar: Calendar = .current) {
        self.calendar = calendar
    }

    // MARK: - Persistence Hooks

    public func restoreCompletedPrayers(_ prayers: Set<PrayerName>, forDateKey dateKey: String) {
        guard !dateKey.isEmpty else { return }
        completedDateKey = dateKey
        completedPrayersToday = prayers
    }

    // MARK: - Schedule Resolution

    /// Applies user-configured custom rules onto raw astronomical/Takvim times while honoring valid prayer window bounds.
    public func resolveDailySchedule(
        raw: RawDailyPrayerTimes,
        tomorrowRaw: RawDailyPrayerTimes? = nil,
        preferences: PrayerPreferences
    ) -> DailyPrayerSchedule {
        let tz = resolvedTimeZone(for: preferences)
        var cal = calendar
        cal.timeZone = tz

        let isDST = tz.isDaylightSavingTime(for: raw.dhuhr)
        let dayStart = cal.startOfDay(for: raw.dhuhr)
        let nextDayFajr = tomorrowRaw?.fajr ?? raw.fajr.addingTimeInterval(24 * 3600)

        let windowEnds: [PrayerName: Date] = [
            .fajr: raw.sunrise,
            .sunrise: raw.dhuhr,
            .dhuhr: raw.asr,
            .asr: raw.maghrib,
            .maghrib: raw.isha,
            .isha: nextDayFajr
        ]

        let entries: [ResolvedPrayerEntry] = PrayerName.allCases.map { prayer in
            let official = raw.time(for: prayer)
            let windowEnd = windowEnds[prayer] ?? official.addingTimeInterval(3600)
            let rule = preferences.customRule(for: prayer)

            var effective = official
            var wasClamped = false

            switch rule.mode {
            case .standard:
                effective = official

            case .seasonalFixed:
                let hour = isDST ? rule.summerHour : rule.winterHour
                let minute = isDST ? rule.summerMinute : rule.winterMinute
                if let candidate = cal.date(bySettingHour: hour, minute: minute, second: 0, of: dayStart) {
                    if rule.clampToEarliestValid && candidate < official {
                        // Never trigger a prayer reminder before its valid astronomical start
                        effective = official
                        wasClamped = true
                    } else if candidate >= windowEnd {
                        effective = windowEnd.addingTimeInterval(-60)
                        wasClamped = true
                    } else {
                        effective = candidate
                    }
                }

            case .beforeSunrise:
                if prayer == .fajr {
                    let candidate = raw.sunrise.addingTimeInterval(-Double(rule.minutesBeforeSunrise * 60))
                    if rule.clampToEarliestValid && candidate < official {
                        effective = official
                        wasClamped = true
                    } else if candidate >= raw.sunrise {
                        effective = raw.sunrise.addingTimeInterval(-60)
                        wasClamped = true
                    } else {
                        effective = candidate
                    }
                } else {
                    effective = official
                }

            case .offsetMinutes:
                let candidate = official.addingTimeInterval(Double(rule.offsetMinutes * 60))
                if rule.offsetMinutes >= 0 && candidate >= windowEnd {
                    effective = windowEnd.addingTimeInterval(-60)
                    wasClamped = true
                } else if rule.offsetMinutes < 0 {
                    // Explicit negative offsets allow earlier personal reminders without silent clamping back to official.
                    let minBound = dayStart
                    if candidate < minBound {
                        effective = minBound
                        wasClamped = true
                    } else {
                        effective = candidate
                    }
                } else {
                    effective = candidate
                }
            }

            return ResolvedPrayerEntry(
                prayer: prayer,
                officialStart: official,
                effectiveTime: effective,
                windowEnd: windowEnd,
                ruleApplied: rule,
                wasClampedToValidWindow: wasClamped,
                isDaylightSavingTime: isDST
            )
        }

        return DailyPrayerSchedule(
            dateKey: raw.dateKey,
            locationLabel: raw.locationLabel,
            source: raw.source,
            entries: entries
        )
    }

    // MARK: - Live Status Snapshot

    public func statusSnapshot(
        at now: Date,
        today: DailyPrayerSchedule?,
        tomorrow: DailyPrayerSchedule?,
        yesterday: DailyPrayerSchedule? = nil
    ) -> PrayerStatusSnapshot {
        rolloverDayIfNeeded(now: now, dateKey: today?.dateKey)
        guard let today else { return .empty }

        let obligatory = today.obligatoryEntries

        // Determine active prayer window (using official start to windowEnd so jurisprudence windows remain accurate).
        // Between midnight and today's Fajr, carry over the overnight Isha window cleanly.
        var currentWindow = obligatory.first { entry in
            now >= entry.officialStart && now < entry.windowEnd
        }
        if currentWindow == nil, let overnightIsha = overnightIshaEntry(at: now, today: today, yesterday: yesterday) {
            currentWindow = overnightIsha
        }

        var windowProgress = 0.0
        var timeRemaining: TimeInterval?
        if let current = currentWindow {
            let total = max(1, current.windowEnd.timeIntervalSince(current.officialStart))
            let elapsed = max(0, now.timeIntervalSince(current.officialStart))
            windowProgress = min(1.0, elapsed / total)
            timeRemaining = max(0, current.windowEnd.timeIntervalSince(now))
        }

        // Next upcoming obligatory prayer (by effective reminder/schedule time)
        let nextEntry = obligatory.first(where: { $0.effectiveTime > now })
            ?? tomorrow?.obligatoryEntries.first

        let timeUntilNext = nextEntry.map { max(0, $0.effectiveTime.timeIntervalSince(now)) }

        return PrayerStatusSnapshot(
            currentWindow: currentWindow,
            nextPrayer: nextEntry,
            timeUntilNextPrayer: timeUntilNext,
            timeRemainingInCurrentWindow: timeRemaining,
            currentWindowProgress: windowProgress,
            completedPrayersToday: completedPrayersToday,
            locationLabel: today.locationLabel,
            source: today.source
        )
    }

    // MARK: - Smart Adaptive Notification Evaluation

    /// Evaluates whether a prayer alert should fire now, honoring typing-lull breakpoints,
    /// active meeting quiet mode, and urgent window-closing escalation.
    public func evaluateAlert(
        at now: Date,
        snapshot: SignalSnapshot,
        today: DailyPrayerSchedule?,
        tomorrow: DailyPrayerSchedule?,
        yesterday: DailyPrayerSchedule? = nil,
        preferences: PrayerPreferences,
        waitForInputLullSeconds: Int = 5
    ) -> PrayerNotificationEvent? {
        guard preferences.isEnabled, let today else { return nil }
        rolloverDayIfNeeded(now: now, dateKey: today.dateKey, timeZone: resolvedTimeZone(for: preferences))

        let isBusyInMeetingOrFocus = isUserInBusyContext(snapshot: snapshot)

        // 1. Check snoozed prayers first
        for (prayer, snoozeUntil) in snoozedPrayerUntil where now >= snoozeUntil {
            snoozedPrayerUntil.removeValue(forKey: prayer)
            guard !completedPrayersToday.contains(prayer),
                  let entry = today.entry(for: prayer) else { continue }
            return makeEvent(
                entry: entry,
                alertKind: now >= entry.effectiveTime ? .prayerEntered : .prePrayer,
                now: now,
                isBusy: isBusyInMeetingOrFocus,
                preferences: preferences
            )
        }

        // 2. Check urgent closing window (e.g. <= 15m left in current prayer and not yet marked prayed)
        let urgentSeconds = TimeInterval(max(5, preferences.urgentWindowEndingMinutes) * 60)
        if let overnight = overnightIshaEntry(at: now, today: today, yesterday: yesterday) {
            let remaining = overnight.windowEnd.timeIntervalSince(now)
            if remaining > 0 && remaining <= urgentSeconds {
                let overnightDateKey = yesterday?.dateKey ?? "\(today.dateKey)-overnight"
                let key = alertKey(dateKey: overnightDateKey, prayer: .isha, kind: .windowClosingUrgent)
                if !firedAlertKeys.contains(key) {
                    firedAlertKeys.insert(key)
                    return makeEvent(
                        entry: overnight,
                        alertKind: .windowClosingUrgent,
                        now: now,
                        isBusy: isBusyInMeetingOrFocus,
                        preferences: preferences
                    )
                }
            }
        }

        for entry in today.obligatoryEntries {
            guard !completedPrayersToday.contains(entry.prayer) else { continue }
            let remaining = entry.windowEnd.timeIntervalSince(now)
            if remaining > 0 && remaining <= urgentSeconds && now >= entry.effectiveTime {
                let key = alertKey(dateKey: today.dateKey, prayer: entry.prayer, kind: .windowClosingUrgent)
                if !firedAlertKeys.contains(key) {
                    firedAlertKeys.insert(key)
                    return makeEvent(
                        entry: entry,
                        alertKind: .windowClosingUrgent,
                        now: now,
                        isBusy: isBusyInMeetingOrFocus,
                        preferences: preferences
                    )
                }
            }
        }

        // 3. Check prayer time arrival (within 3-minute catchup window after effectiveTime)
        for entry in today.obligatoryEntries {
            guard !completedPrayersToday.contains(entry.prayer) else { continue }
            let sinceEffective = now.timeIntervalSince(entry.effectiveTime)
            if sinceEffective >= 0 && sinceEffective <= 180 {
                let key = alertKey(dateKey: today.dateKey, prayer: entry.prayer, kind: .prayerEntered)
                if !firedAlertKeys.contains(key) {
                    if shouldDeferForTypingLull(
                        key: key,
                        now: now,
                        snapshot: snapshot,
                        preferences: preferences,
                        waitForInputLullSeconds: waitForInputLullSeconds,
                        maxDeferralSeconds: 45,
                        isBusy: isBusyInMeetingOrFocus
                    ) {
                        return nil
                    }
                    firedAlertKeys.insert(key)
                    return makeEvent(
                        entry: entry,
                        alertKind: .prayerEntered,
                        now: now,
                        isBusy: isBusyInMeetingOrFocus,
                        preferences: preferences
                    )
                }
            }
        }

        // 4. Check pre-prayer reminder (X minutes before effectiveTime)
        if preferences.prePrayerReminderMinutes > 0 {
            let leadSeconds = TimeInterval(preferences.prePrayerReminderMinutes * 60)
            var candidates: [(entry: ResolvedPrayerEntry, isTomorrow: Bool, dateKey: String)] =
                today.obligatoryEntries.map { ($0, false, today.dateKey) }
            if let tomorrow, let tomorrowFirst = tomorrow.obligatoryEntries.first {
                candidates.append((tomorrowFirst, true, tomorrow.dateKey))
            }

            for candidate in candidates {
                let entry = candidate.entry
                if !candidate.isTomorrow && completedPrayersToday.contains(entry.prayer) { continue }

                let untilEffective = entry.effectiveTime.timeIntervalSince(now)
                if untilEffective > 60 && untilEffective <= leadSeconds {
                    let key = alertKey(dateKey: candidate.dateKey, prayer: entry.prayer, kind: .prePrayer)
                    if !firedAlertKeys.contains(key) {
                        if shouldDeferForTypingLull(
                            key: key,
                            now: now,
                            snapshot: snapshot,
                            preferences: preferences,
                            waitForInputLullSeconds: waitForInputLullSeconds,
                            maxDeferralSeconds: 90,
                            isBusy: isBusyInMeetingOrFocus
                        ) {
                            return nil
                        }
                        firedAlertKeys.insert(key)
                        return makeEvent(
                            entry: entry,
                            alertKind: .prePrayer,
                            now: now,
                            isBusy: isBusyInMeetingOrFocus,
                            preferences: preferences
                        )
                    }
                }
            }
        }

        return nil
    }

    /// Returns `true` when an upcoming prayer is imminent enough that an unrelated stretch prompt should yield.
    public func shouldDeferStretchForImminentPrayer(
        at now: Date,
        today: DailyPrayerSchedule?,
        tomorrow: DailyPrayerSchedule?,
        preferences: PrayerPreferences
    ) -> Bool {
        guard preferences.isEnabled, preferences.deferStretchMinutesBeforePrayer > 0 else {
            return false
        }
        rolloverDayIfNeeded(now: now, dateKey: today?.dateKey, timeZone: resolvedTimeZone(for: preferences))
        guard let today else { return false }

        let nextToday = today.obligatoryEntries.first(where: { $0.effectiveTime > now })
        if let next = nextToday {
            if completedPrayersToday.contains(next.prayer) { return false }
            let until = max(0, next.effectiveTime.timeIntervalSince(now))
            return until <= TimeInterval(preferences.deferStretchMinutesBeforePrayer * 60)
        }

        // Next prayer belongs to tomorrow's schedule — never suppress using today's completed set.
        if let tomorrowNext = tomorrow?.obligatoryEntries.first {
            let until = max(0, tomorrowNext.effectiveTime.timeIntervalSince(now))
            return until <= TimeInterval(preferences.deferStretchMinutesBeforePrayer * 60)
        }

        return false
    }

    // MARK: - User Actions

    public func markPrayerCompleted(_ prayer: PrayerName, at now: Date = Date(), dateKey: String? = nil) {
        rolloverDayIfNeeded(now: now, dateKey: dateKey)
        completedPrayersToday.insert(prayer)
        snoozedPrayerUntil.removeValue(forKey: prayer)
    }

    public func togglePrayerCompleted(_ prayer: PrayerName, at now: Date = Date(), dateKey: String? = nil) {
        rolloverDayIfNeeded(now: now, dateKey: dateKey)
        if completedPrayersToday.contains(prayer) {
            completedPrayersToday.remove(prayer)
        } else {
            completedPrayersToday.insert(prayer)
            snoozedPrayerUntil.removeValue(forKey: prayer)
        }
    }

    public func snoozePrayer(_ prayer: PrayerName, minutes: Int, at now: Date = Date()) {
        let clamped = max(1, min(60, minutes))
        snoozedPrayerUntil[prayer] = now.addingTimeInterval(TimeInterval(clamped * 60))
    }

    public func resetAlertsForScheduleChange() {
        firedAlertKeys.removeAll()
        typingDeferralStartedAt.removeAll()
    }

    // MARK: - Helpers

    private func overnightIshaEntry(
        at now: Date,
        today: DailyPrayerSchedule,
        yesterday: DailyPrayerSchedule?
    ) -> ResolvedPrayerEntry? {
        guard let todayFajr = today.entry(for: .fajr), now < todayFajr.officialStart else {
            return nil
        }
        if let yIsha = yesterday?.entry(for: .isha) {
            return ResolvedPrayerEntry(
                prayer: .isha,
                officialStart: yIsha.officialStart,
                effectiveTime: yIsha.effectiveTime,
                windowEnd: todayFajr.officialStart,
                ruleApplied: yIsha.ruleApplied,
                wasClampedToValidWindow: yIsha.wasClampedToValidWindow,
                isDaylightSavingTime: yIsha.isDaylightSavingTime
            )
        }
        let estimatedStart = today.entry(for: .isha)?.officialStart.addingTimeInterval(-24 * 3600)
            ?? todayFajr.officialStart.addingTimeInterval(-6 * 3600)
        return ResolvedPrayerEntry(
            prayer: .isha,
            officialStart: estimatedStart,
            effectiveTime: estimatedStart,
            windowEnd: todayFajr.officialStart,
            ruleApplied: .standard,
            wasClampedToValidWindow: false,
            isDaylightSavingTime: todayFajr.isDaylightSavingTime
        )
    }

    private func isUserInBusyContext(snapshot: SignalSnapshot) -> Bool {
        if snapshot.isMicrophoneActive || snapshot.isCameraActive || snapshot.isFullScreenPresentation || snapshot.isFocusModeActive {
            return true
        }
        if snapshot.teamsPresence?.isInCallOrBusy == true {
            return true
        }
        return snapshot.activeCalendarEvents.contains {
            $0.isActive(at: snapshot.now) && $0.classification != .personalOrAway
        }
    }

    private func shouldDeferForTypingLull(
        key: String,
        now: Date,
        snapshot: SignalSnapshot,
        preferences: PrayerPreferences,
        waitForInputLullSeconds: Int,
        maxDeferralSeconds: TimeInterval,
        isBusy: Bool
    ) -> Bool {
        guard preferences.smartAdaptiveNotifications, !isBusy else { return false }
        let threshold = TimeInterval(max(1, waitForInputLullSeconds))
        guard snapshot.hidIdleSeconds < threshold else {
            typingDeferralStartedAt.removeValue(forKey: key)
            return false
        }
        let startedAt = typingDeferralStartedAt[key] ?? now
        if typingDeferralStartedAt[key] == nil {
            typingDeferralStartedAt[key] = startedAt
        }
        if now.timeIntervalSince(startedAt) >= maxDeferralSeconds {
            typingDeferralStartedAt.removeValue(forKey: key)
            return false
        }
        return true
    }

    private func makeEvent(
        entry: ResolvedPrayerEntry,
        alertKind: PrayerAlertKind,
        now: Date,
        isBusy: Bool,
        preferences: PrayerPreferences
    ) -> PrayerNotificationEvent {
        let formatter = DateFormatter()
        formatter.timeStyle = .short
        formatter.timeZone = resolvedTimeZone(for: preferences)
        let effectiveStr = formatter.string(from: entry.effectiveTime)
        let officialStr = formatter.string(from: entry.officialStart)

        let quietInMeeting = preferences.smartAdaptiveNotifications
            && preferences.quietDuringMeetingsUntilUrgent
            && isBusy
            && alertKind != .windowClosingUrgent

        let shouldPlaySound = preferences.playPrayerChime && !quietInMeeting

        let headline: String
        let detail: String

        switch alertKind {
        case .prePrayer:
            let mins = max(1, Int((entry.effectiveTime.timeIntervalSince(now) / 60.0).rounded()))
            headline = "\(entry.prayer.displayName) in \(mins) min (\(effectiveStr))"
            if entry.isCustomized {
                detail = "Custom schedule active · Official Takvim start: \(officialStr). Prepare for a mindful reset."
            } else {
                detail = "Prayer first: wrap up your current thought and prepare for wudu."
            }

        case .prayerEntered:
            headline = "Time for \(entry.prayer.displayName) (\(effectiveStr))"
            if entry.wasClampedToValidWindow {
                detail = "Adjusted to valid Takvim window start (\(officialStr)). Everything else can wait."
            } else if entry.isCustomized {
                detail = "Official Takvim entered at \(officialStr). Take a calm break for prayer."
            } else {
                detail = "Prayer has entered. Step away from the screen for a mindful reset."
            }

        case .windowClosingUrgent:
            let minsLeft = max(1, Int((entry.windowEnd.timeIntervalSince(now) / 60.0).rounded()))
            headline = "\(entry.prayer.displayName) window ends in \(minsLeft) min"
            detail = "Priority reminder before the next prayer window begins."
        }

        return PrayerNotificationEvent(
            prayer: entry.prayer,
            alertKind: alertKind,
            entry: entry,
            headline: headline,
            detail: detail,
            shouldPlaySound: shouldPlaySound,
            isQuietMeetingDelivery: quietInMeeting
        )
    }

    private func alertKey(dateKey: String, prayer: PrayerName, kind: PrayerAlertKind) -> String {
        "\(dateKey)-\(prayer.rawValue)-\(kind.rawValue)"
    }

    private func resolvedTimeZone(for preferences: PrayerPreferences) -> TimeZone {
        preferences.effectiveTimeZone
    }

    private func rolloverDayIfNeeded(now: Date, dateKey: String?, timeZone: TimeZone? = nil) {
        let key: String
        if let dateKey {
            key = dateKey
        } else if let timeZone {
            var cal = calendar
            cal.timeZone = timeZone
            key = DailyErgonomicStats.makeDateKey(for: now, calendar: cal)
        } else {
            key = DailyErgonomicStats.makeDateKey(for: now, calendar: calendar)
        }
        if completedDateKey != key {
            completedDateKey = key
            completedPrayersToday.removeAll()
            firedAlertKeys.removeAll()
            typingDeferralStartedAt.removeAll()
            snoozedPrayerUntil.removeAll()
        }
    }
}
