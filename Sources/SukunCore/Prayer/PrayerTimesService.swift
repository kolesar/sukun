import Foundation

/// Facade orchestrating prayer schedule resolution across strategy providers (`Vaktija.ba`, `Vaktija.eu`, `AlAdhan`),
/// two-tier memory/disk caching, and offline astronomical fallback (`AstronomicalPrayerCalculator`).
public actor PrayerTimesService {
    private let session: URLSession
    private let diskCache: DiskJSONCache
    private let providers: [PrayerScheduleSource: any PrayerScheduleProvider]
    private let vaktijaBAProvider: VaktijaBAProvider
    private let vaktijaEUProvider: VaktijaEUProvider
    private let alAdhanProvider: AlAdhanProvider

    private var cachedVaktijaLocations: [VaktijaLocation] = []
    private var cachedVaktijaEULocations: [VaktijaEULocation] = []
    private var memoryDailyCache: [String: RawDailyPrayerTimes] = [:]

    public init(
        session: URLSession = .shared,
        cacheDirectory: URL? = nil,
        vaktijaBAProvider: VaktijaBAProvider = VaktijaBAProvider(),
        vaktijaEUProvider: VaktijaEUProvider = VaktijaEUProvider(),
        alAdhanProvider: AlAdhanProvider = AlAdhanProvider(),
        additionalProviders: [any PrayerScheduleProvider] = []
    ) {
        self.session = session
        if let cacheDirectory {
            self.diskCache = DiskJSONCache(directory: cacheDirectory)
        } else {
            let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            self.diskCache = DiskJSONCache(
                directory: appSupport?.appendingPathComponent("Sukun/PrayerCache", isDirectory: true)
            )
        }
        self.vaktijaBAProvider = vaktijaBAProvider
        self.vaktijaEUProvider = vaktijaEUProvider
        self.alAdhanProvider = alAdhanProvider

        var registry: [PrayerScheduleSource: any PrayerScheduleProvider] = [
            .vaktijaBA: vaktijaBAProvider,
            .vaktijaEU: vaktijaEUProvider,
            .alAdhan: alAdhanProvider
        ]
        for provider in additionalProviders {
            registry[provider.source] = provider
        }
        self.providers = registry
    }

    // MARK: - Daily Prayer Fetching & Caching

    /// Fetches today's and tomorrow's raw prayer times for the configured source,
    /// fetching `today` first so monthly/yearly batch responses warm the cache before resolving `tomorrow`.
    public func fetchSchedulePair(
        for now: Date,
        preferences: PrayerPreferences,
        calendar: Calendar = .current
    ) async -> (today: RawDailyPrayerTimes, tomorrow: RawDailyPrayerTimes) {
        let safePrefs = preferences.repairedVaktijaSelection()
        var targetCalendar = calendar
        targetCalendar.timeZone = safePrefs.effectiveTimeZone
        let tomorrowDate = targetCalendar.date(byAdding: .day, value: 1, to: now) ?? now.addingTimeInterval(86400)
        // Fetch today sequentially before tomorrow so batch providers populate the month/year cache once.
        let today = await fetchDailyTimes(for: now, preferences: safePrefs, calendar: targetCalendar)
        let tomorrow = await fetchDailyTimes(for: tomorrowDate, preferences: safePrefs, calendar: targetCalendar)
        return (today, tomorrow)
    }

    public func fetchDailyTimes(
        for date: Date,
        preferences: PrayerPreferences,
        calendar: Calendar = .current
    ) async -> RawDailyPrayerTimes {
        let safePrefs = preferences.repairedVaktijaSelection()
        let targetTimeZone = safePrefs.effectiveTimeZone
        var targetCalendar = calendar
        targetCalendar.timeZone = targetTimeZone

        let dateKey = DailyErgonomicStats.makeDateKey(for: date, calendar: targetCalendar)
        let cacheKey = safePrefs.cacheKey(forDateKey: dateKey)

        if let inMemory = memoryDailyCache[cacheKey] {
            if safePrefs.acceptsCached(inMemory, dateKey: dateKey) {
                return inMemory
            }
            memoryDailyCache.removeValue(forKey: cacheKey)
        }

        if let onDisk = diskCache.load(RawDailyPrayerTimes.self, filename: "\(cacheKey).json") {
            if safePrefs.acceptsCached(onDisk, dateKey: dateKey) {
                memoryDailyCache[cacheKey] = onDisk
                return onDisk
            }
        }

        if let provider = providers[safePrefs.source] {
            let entries = await provider.fetchScheduleEntries(
                for: date,
                preferences: safePrefs,
                calendar: targetCalendar,
                session: session
            )
            if !entries.isEmpty {
                for entry in entries where safePrefs.acceptsCached(entry, dateKey: entry.dateKey) {
                    let entryCacheKey = safePrefs.cacheKey(forDateKey: entry.dateKey)
                    storeDailyCache(entry, cacheKey: entryCacheKey)
                }
                if let match = entries.first(where: { $0.dateKey == dateKey && safePrefs.acceptsCached($0, dateKey: dateKey) }) {
                    return match
                }
            }
        }

        // Offline astronomical fallback guarantees prayer schedules always work without internet.
        return AstronomicalPrayerCalculator.calculate(
            for: date,
            latitude: safePrefs.latitude,
            longitude: safePrefs.longitude,
            locationLabel: safePrefs.activeLocationLabel,
            method: safePrefs.calculationMethod,
            asrSchool: safePrefs.asrSchool,
            highLatitudeRule: safePrefs.highLatitudeRule,
            timeZone: targetTimeZone
        )
    }

    // MARK: - Location Catalogs & Search

    public func fetchVaktijaLocations() async -> [VaktijaLocation] {
        if !cachedVaktijaLocations.isEmpty {
            return cachedVaktijaLocations
        }
        let cacheFilename = "vaktija_locations.json"
        if let diskLocations = diskCache.load([VaktijaLocation].self, filename: cacheFilename),
           diskLocations.count >= VaktijaBAProvider.fallbackLocations.count {
            cachedVaktijaLocations = diskLocations
            return diskLocations
        }
        if let fetched = await vaktijaBAProvider.fetchLocations(session: session) {
            cachedVaktijaLocations = fetched
            diskCache.save(fetched, filename: cacheFilename)
            return fetched
        }
        return VaktijaBAProvider.fallbackLocations
    }

    public func fetchVaktijaEULocations() async -> [VaktijaEULocation] {
        if !cachedVaktijaEULocations.isEmpty {
            return cachedVaktijaEULocations
        }
        let cacheFilename = "vaktija_eu_locations.json"
        if let diskLocations = diskCache.load([VaktijaEULocation].self, filename: cacheFilename), !diskLocations.isEmpty {
            cachedVaktijaEULocations = diskLocations
            return diskLocations
        }
        if let fetched = await vaktijaEUProvider.fetchLocations(session: session) {
            cachedVaktijaEULocations = fetched
            diskCache.save(fetched, filename: cacheFilename)
            return fetched
        }
        return VaktijaEUProvider.fallbackLocations
    }

    public func searchCities(query: String) async -> [GeocodedCityResult] {
        await alAdhanProvider.searchCities(query: query, session: session)
    }

    // MARK: - Private Cache Helper

    private func storeDailyCache(_ item: RawDailyPrayerTimes, cacheKey: String) {
        memoryDailyCache[cacheKey] = item
        diskCache.save(item, filename: "\(cacheKey).json")
    }

    // MARK: - Static Forwarding Helpers (Preserving Public Test & Utility Surface)

    public static func decodeVaktijaLocations(from data: Data) throws -> [VaktijaLocation] {
        try VaktijaBAProvider.decodeLocations(from: data)
    }

    public static func decodeVaktijaDay(
        from data: Data,
        for date: Date,
        fallbackLocation: String,
        calendar: Calendar
    ) throws -> RawDailyPrayerTimes {
        try VaktijaBAProvider.decodeDay(from: data, for: date, fallbackLocation: fallbackLocation, calendar: calendar)
    }

    public static func decodeVaktijaMonth(
        from data: Data,
        year: Int,
        month: Int,
        fallbackLocation: String,
        calendar: Calendar
    ) throws -> [RawDailyPrayerTimes] {
        try VaktijaBAProvider.decodeMonth(from: data, year: year, month: month, fallbackLocation: fallbackLocation, calendar: calendar)
    }

    public static func searchVaktijaLocations(
        _ locations: [VaktijaLocation],
        query: String,
        limit: Int = 50
    ) -> [VaktijaLocation] {
        VaktijaBAProvider.searchLocations(locations, query: query, limit: limit)
    }

    public static func decodeVaktijaEULocations(from data: Data) throws -> [VaktijaEULocation] {
        try VaktijaEUProvider.decodeLocations(from: data)
    }

    public static func decodeVaktijaEUV4Year(
        from data: Data,
        referenceYear: Int,
        fallbackLocation: String,
        fallbackCalendar: Calendar
    ) throws -> [RawDailyPrayerTimes] {
        try VaktijaEUProvider.decodeV4Year(from: data, referenceYear: referenceYear, fallbackLocation: fallbackLocation, fallbackCalendar: fallbackCalendar)
    }

    public static func decodeVaktijaEUPageHTML(
        from data: Data,
        fallbackLocation: String,
        fallbackCalendar: Calendar
    ) throws -> (entries: [RawDailyPrayerTimes], resolvedTimeZoneIdentifier: String?) {
        try VaktijaEUProvider.decodePageHTML(from: data, fallbackLocation: fallbackLocation, fallbackCalendar: fallbackCalendar)
    }

    public static func searchVaktijaEULocations(
        _ locations: [VaktijaEULocation],
        query: String,
        countryCode: String? = nil,
        limit: Int = 40
    ) -> [VaktijaEULocation] {
        VaktijaEUProvider.searchLocations(locations, query: query, countryCode: countryCode, limit: limit)
    }

    public static func defaultTimeZoneIdentifier(forEUCountryCode code: String) -> String {
        PrayerPreferences.defaultTimeZoneIdentifier(forEUCountryCode: code)
    }

    public static func decodeAlAdhanMonth(
        from data: Data,
        locationLabel: String,
        fallbackCalendar: Calendar
    ) throws -> [RawDailyPrayerTimes] {
        try AlAdhanProvider.decodeMonth(from: data, locationLabel: locationLabel, fallbackCalendar: fallbackCalendar)
    }

    public static func decodeOpenMeteoCities(from data: Data) throws -> [GeocodedCityResult] {
        try AlAdhanProvider.decodeOpenMeteoCities(from: data)
    }

    public static var fallbackEuropeanLocations: [VaktijaEULocation] { VaktijaEUProvider.fallbackLocations }
    public static var fallbackBosnianLocations: [VaktijaLocation] { VaktijaBAProvider.fallbackLocations }
    public static var builtInCities: [GeocodedCityResult] { AlAdhanProvider.builtInCities }
}
