import Foundation
import Observation
import SukunCore

/// Dedicated coordinator managing Prayer First schedules, location catalogs, Dhikr rotation, and alert evaluation (SRP).
@Observable
@MainActor
final class PrayerCoordinator {
    var todaySchedule: DailyPrayerSchedule?
    var tomorrowSchedule: DailyPrayerSchedule?
    var status: PrayerStatusSnapshot = .empty
    var vaktijaLocations: [VaktijaLocation] = PrayerTimesService.fallbackBosnianLocations
    var vaktijaEULocations: [VaktijaEULocation] = PrayerTimesService.fallbackEuropeanLocations
    var isLoadingVaktijaEULocations: Bool = false
    var citySearchResults: [GeocodedCityResult] = PrayerTimesService.builtInCities
    var isRefreshingSchedule: Bool = false
    var isSearchingCities: Bool = false
    var statusMessage: String?

    var onCompletedPrayersChanged: ((String, Set<PrayerName>) -> Void)?

    private let engine: PrayerScheduleEngine
    private let service: PrayerTimesService
    private let defaults: UserDefaults
    private static let recentDhikrStorageKey = "sukun.recentDhikrIDs.v1"

    private var recentDhikrIDs: [String] = []
    private var lastFetchDateKey: String = ""
    private var cachedRawToday: RawDailyPrayerTimes?
    private var cachedRawTomorrow: RawDailyPrayerTimes?
    private var cachedRawYesterday: RawDailyPrayerTimes?
    private var yesterdaySchedule: DailyPrayerSchedule?

    init(
        engine: PrayerScheduleEngine = PrayerScheduleEngine(),
        service: PrayerTimesService = PrayerTimesService(),
        defaults: UserDefaults = .standard
    ) {
        self.engine = engine
        self.service = service
        self.defaults = defaults
        let validIDs = Set(DhikrLibrary.items.map(\.id))
        let stored = defaults.stringArray(forKey: Self.recentDhikrStorageKey) ?? []
        self.recentDhikrIDs = stored.filter { validIDs.contains($0) }
    }

    // MARK: - Persistence Restoration

    func restoreCompletedPrayers(_ prayers: Set<PrayerName>, forDateKey dateKey: String) {
        engine.restoreCompletedPrayers(prayers, forDateKey: dateKey)
        status = engine.statusSnapshot(
            at: Date(),
            today: todaySchedule,
            tomorrow: tomorrowSchedule,
            yesterday: yesterdaySchedule
        )
    }

    // MARK: - Catalogs & Cities

    func loadVaktijaLocationsIfNeeded() async {
        let fetched = await service.fetchVaktijaLocations()
        if !fetched.isEmpty {
            vaktijaLocations = fetched
        }
    }

    func loadVaktijaEULocationsIfNeeded() async {
        guard !isLoadingVaktijaEULocations else { return }
        isLoadingVaktijaEULocations = true
        defer { isLoadingVaktijaEULocations = false }
        let fetched = await service.fetchVaktijaEULocations()
        if !fetched.isEmpty {
            vaktijaEULocations = fetched
        }
    }

    func searchGlobalCities(query: String) async {
        isSearchingCities = true
        defer { isSearchingCities = false }
        citySearchResults = await service.searchCities(query: query)
    }

    // MARK: - Schedule Refresh & Resolution

    func refreshScheduleIfNeeded(preferences: PrayerPreferences) async {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = preferences.effectiveTimeZone
        let todayKey = DailyErgonomicStats.makeDateKey(for: Date(), calendar: cal)
        if lastFetchDateKey != todayKey || todaySchedule == nil {
            await refreshScheduleNow(preferences: preferences)
        }
    }

    func refreshScheduleNow(preferences: PrayerPreferences) async {
        isRefreshingSchedule = true
        defer { isRefreshingSchedule = false }

        let now = Date()
        let pair = await service.fetchSchedulePair(for: now, preferences: preferences)
        cachedRawToday = pair.today
        cachedRawTomorrow = pair.tomorrow

        // When it's between midnight and Fajr, resolve yesterday's schedule too for accurate overnight Isha tracking.
        if now < pair.today.fajr {
            var cal = Calendar(identifier: .gregorian)
            cal.timeZone = preferences.effectiveTimeZone
            if let yesterdayDate = cal.date(byAdding: .day, value: -1, to: now) {
                cachedRawYesterday = await service.fetchDailyTimes(for: yesterdayDate, preferences: preferences, calendar: cal)
            }
        } else {
            cachedRawYesterday = nil
        }

        lastFetchDateKey = pair.today.dateKey
        recomputeFromRaw(preferences: preferences, at: now)
        statusMessage = "Synced · \(pair.today.locationLabel) (\(pair.today.source.shortLabel))"
    }

    func handlePreferencesChanged(old: PrayerPreferences, new: PrayerPreferences) {
        guard old != new else { return }

        let sourceOrLocationChanged =
            old.source != new.source ||
            old.vaktijaLocationID != new.vaktijaLocationID ||
            old.vaktijaEULocationID != new.vaktijaEULocationID ||
            old.vaktijaEULocationSlug != new.vaktijaEULocationSlug ||
            old.vaktijaEUAPIKey != new.vaktijaEUAPIKey ||
            old.latitude != new.latitude ||
            old.longitude != new.longitude ||
            old.calculationMethod != new.calculationMethod ||
            old.asrSchool != new.asrSchool ||
            old.highLatitudeRule != new.highLatitudeRule ||
            old.isEnabled != new.isEnabled

        engine.resetAlertsForScheduleChange()
        if sourceOrLocationChanged {
            Task { [weak self] in
                await self?.refreshScheduleNow(preferences: new)
            }
        } else {
            recomputeFromRaw(preferences: new)
        }
    }

    func recomputeFromRaw(preferences: PrayerPreferences, at now: Date = Date()) {
        guard let rawToday = cachedRawToday else {
            todaySchedule = nil
            tomorrowSchedule = nil
            yesterdaySchedule = nil
            status = .empty
            return
        }
        let resolvedToday = engine.resolveDailySchedule(
            raw: rawToday,
            tomorrowRaw: cachedRawTomorrow,
            preferences: preferences
        )
        let resolvedTomorrow = cachedRawTomorrow.map {
            engine.resolveDailySchedule(raw: $0, tomorrowRaw: nil, preferences: preferences)
        }
        let resolvedYesterday = cachedRawYesterday.map {
            engine.resolveDailySchedule(raw: $0, tomorrowRaw: rawToday, preferences: preferences)
        }
        todaySchedule = resolvedToday
        tomorrowSchedule = resolvedTomorrow
        yesterdaySchedule = resolvedYesterday
        status = engine.statusSnapshot(
            at: now,
            today: resolvedToday,
            tomorrow: resolvedTomorrow,
            yesterday: resolvedYesterday
        )
    }

    // MARK: - Tick Evaluation & Completion State

    func evaluateTick(
        at now: Date,
        snapshot: SignalSnapshot,
        preferences: PrayerPreferences,
        waitForInputLullSeconds: Int
    ) -> PrayerNotificationEvent? {
        guard preferences.isEnabled else { return nil }
        status = engine.statusSnapshot(
            at: now,
            today: todaySchedule,
            tomorrow: tomorrowSchedule,
            yesterday: yesterdaySchedule
        )
        return engine.evaluateAlert(
            at: now,
            snapshot: snapshot,
            today: todaySchedule,
            tomorrow: tomorrowSchedule,
            yesterday: yesterdaySchedule,
            preferences: preferences,
            waitForInputLullSeconds: waitForInputLullSeconds
        )
    }

    func shouldDeferStretch(at now: Date, preferences: PrayerPreferences) -> Bool {
        engine.shouldDeferStretchForImminentPrayer(
            at: now,
            today: todaySchedule,
            tomorrow: tomorrowSchedule,
            preferences: preferences
        )
    }

    func markCompleted(_ prayer: PrayerName) {
        let key = todaySchedule?.dateKey ?? DailyErgonomicStats.makeDateKey(for: Date())
        engine.markPrayerCompleted(prayer, dateKey: key)
        status = engine.statusSnapshot(
            at: Date(),
            today: todaySchedule,
            tomorrow: tomorrowSchedule,
            yesterday: yesterdaySchedule
        )
        onCompletedPrayersChanged?(key, engine.completedPrayersToday)
    }

    func toggleCompleted(_ prayer: PrayerName) {
        let key = todaySchedule?.dateKey ?? DailyErgonomicStats.makeDateKey(for: Date())
        engine.togglePrayerCompleted(prayer, dateKey: key)
        status = engine.statusSnapshot(
            at: Date(),
            today: todaySchedule,
            tomorrow: tomorrowSchedule,
            yesterday: yesterdaySchedule
        )
        onCompletedPrayersChanged?(key, engine.completedPrayersToday)
    }

    func snooze(_ prayer: PrayerName, minutes: Int) {
        engine.snoozePrayer(prayer, minutes: minutes)
    }

    func makePreviewEvent(preferences: PrayerPreferences, now: Date = Date()) -> PrayerNotificationEvent {
        let fallbackEntry = todaySchedule?.obligatoryEntries.first(where: { $0.effectiveTime > now })
            ?? todaySchedule?.obligatoryEntries.first
            ?? ResolvedPrayerEntry(
                prayer: .dhuhr,
                officialStart: now.addingTimeInterval(600),
                effectiveTime: now.addingTimeInterval(600),
                windowEnd: now.addingTimeInterval(4 * 3600),
                ruleApplied: preferences.customRule(for: .dhuhr),
                wasClampedToValidWindow: false,
                isDaylightSavingTime: preferences.effectiveTimeZone.isDaylightSavingTime(for: now)
            )

        return PrayerNotificationEvent(
            prayer: fallbackEntry.prayer,
            alertKind: .prePrayer,
            entry: fallbackEntry,
            headline: "\(fallbackEntry.prayer.displayName) in \(max(1, preferences.prePrayerReminderMinutes)) min",
            detail: "Prayer first: prepare for wudu and a calm spiritual reset.",
            shouldPlaySound: preferences.playPrayerChime,
            isQuietMeetingDelivery: false
        )
    }

    // MARK: - Dhikr Rotation

    func nextOverlayDhikr(after currentID: String?) -> DhikrItem {
        let next = DhikrLibrary.nextDhikr(after: currentID)
        appendRecentDhikr(next.id)
        return next
    }

    func pickInitialOverlayDhikr(
        mode: DhikrRotationMode,
        preferredCategories: [DhikrCategory] = []
    ) -> DhikrItem {
        let picked = DhikrLibrary.selectDhikr(
            mode: mode,
            recentIDs: recentDhikrIDs,
            preferredCategories: preferredCategories
        )
        appendRecentDhikr(picked.id)
        return picked
    }

    func buildPrayerToolSummary(preferences: PrayerPreferences, now: Date = Date()) -> String {
        guard preferences.isEnabled else {
            return "Prayer First reminders are currently disabled."
        }
        guard let schedule = todaySchedule else {
            return "Prayer schedule for \(preferences.activeLocationLabel) is loading."
        }
        let formatter = DateFormatter()
        formatter.timeStyle = .short
        formatter.timeZone = preferences.effectiveTimeZone
        let rows = schedule.obligatoryEntries.map { entry in
            let done = engine.completedPrayersToday.contains(entry.prayer) ? " (completed)" : ""
            return "\(entry.prayer.displayName) \(formatter.string(from: entry.effectiveTime))\(done)"
        }.joined(separator: ", ")

        let nextSummary: String
        if let next = status.nextPrayer, let until = status.timeUntilNextPrayer {
            let totalMins = max(1, Int(until / 60))
            let durationText: String
            if totalMins >= 60 {
                let hours = totalMins / 60
                let remMins = totalMins % 60
                durationText = remMins > 0 ? "\(hours)h \(remMins)m" : "\(hours)h"
            } else {
                durationText = "\(totalMins)m"
            }
            nextSummary = "Next: \(next.prayer.displayName) in \(durationText)."
        } else {
            nextSummary = "All of today's prayers have passed."
        }
        return "Location: \(schedule.locationLabel) (\(schedule.source.shortLabel)). \(nextSummary) Today: \(rows)."
    }

    private func appendRecentDhikr(_ id: String) {
        recentDhikrIDs.append(id)
        if recentDhikrIDs.count > DhikrLibrary.items.count {
            recentDhikrIDs.removeFirst()
        }
        defaults.set(recentDhikrIDs, forKey: Self.recentDhikrStorageKey)
    }
}
