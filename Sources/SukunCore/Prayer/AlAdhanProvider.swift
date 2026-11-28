import Foundation

/// Strategy implementation for the global `AlAdhan` prayer API and Open-Meteo city geocoding.
public struct AlAdhanProvider: PrayerScheduleProvider {
    public let source: PrayerScheduleSource = .alAdhan

    public init() {}

    public func fetchScheduleEntries(
        for date: Date,
        preferences: PrayerPreferences,
        calendar: Calendar,
        session: URLSession
    ) async -> [RawDailyPrayerTimes] {
        let comps = calendar.dateComponents([.year, .month], from: date)
        guard let year = comps.year, let month = comps.month else { return [] }

        var urlComps = URLComponents(string: "https://api.aladhan.com/v1/calendar/\(year)/\(month)")
        urlComps?.queryItems = [
            URLQueryItem(name: "latitude", value: String(preferences.latitude)),
            URLQueryItem(name: "longitude", value: String(preferences.longitude)),
            URLQueryItem(name: "method", value: String(preferences.calculationMethod.alAdhanMethodID)),
            URLQueryItem(name: "school", value: String(preferences.asrSchool.alAdhanSchoolID)),
            URLQueryItem(
                name: "latitudeAdjustmentMethod",
                value: String(preferences.highLatitudeRule.alAdhanLatitudeAdjustmentID)
            )
        ]
        guard let url = urlComps?.url else { return [] }

        do {
            var request = URLRequest(url: url)
            request.timeoutInterval = 12
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
                return []
            }
            return try Self.decodeMonth(
                from: data,
                locationLabel: preferences.cityName,
                fallbackCalendar: calendar
            )
        } catch {
            return []
        }
    }

    public func searchCities(query: String, session: URLSession) async -> [GeocodedCityResult] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return Self.builtInCities
        }

        let localMatches = Self.builtInCities.filter {
            $0.name.localizedCaseInsensitiveContains(trimmed) ||
            $0.country.localizedCaseInsensitiveContains(trimmed)
        }

        var comps = URLComponents(string: "https://geocoding-api.open-meteo.com/v1/search")
        comps?.queryItems = [
            URLQueryItem(name: "name", value: trimmed),
            URLQueryItem(name: "count", value: "10"),
            URLQueryItem(name: "language", value: "en"),
            URLQueryItem(name: "format", value: "json")
        ]
        guard let url = comps?.url else { return localMatches }

        do {
            var request = URLRequest(url: url)
            request.timeoutInterval = 8
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
                return localMatches
            }
            let remote = try Self.decodeOpenMeteoCities(from: data)
            return remote.isEmpty ? localMatches : remote
        } catch {
            return localMatches
        }
    }

    // MARK: - Pure Static Decoders

    public static func decodeMonth(
        from data: Data,
        locationLabel: String,
        fallbackCalendar: Calendar
    ) throws -> [RawDailyPrayerTimes] {
        struct Timings: Decodable {
            let Fajr: String
            let Sunrise: String
            let Dhuhr: String
            let Asr: String
            let Maghrib: String
            let Isha: String
        }
        struct GregorianDate: Decodable {
            let date: String
        }
        struct DateWrapper: Decodable {
            let gregorian: GregorianDate
        }
        struct Meta: Decodable {
            let timezone: String?
        }
        struct DayEntry: Decodable {
            let timings: Timings
            let date: DateWrapper
            let meta: Meta?
        }
        struct Response: Decodable {
            let data: [DayEntry]
        }

        let decoded = try JSONDecoder().decode(Response.self, from: data)
        var results: [RawDailyPrayerTimes] = []

        for entry in decoded.data {
            var cal = fallbackCalendar
            if let tzName = entry.meta?.timezone, let tz = TimeZone(identifier: tzName) {
                cal.timeZone = tz
            }
            let parts = entry.date.gregorian.date.split(separator: "-")
            guard parts.count == 3,
                  let day = Int(parts[0]),
                  let month = Int(parts[1]),
                  let year = Int(parts[2]) else {
                continue
            }
            var comps = DateComponents()
            comps.year = year
            comps.month = month
            comps.day = day
            guard let dateObj = cal.date(from: comps) else { continue }
            let dayStart = cal.startOfDay(for: dateObj)
            let dateKey = DailyErgonomicStats.makeDateKey(for: dateObj, calendar: cal)

            guard let fajr = PrayerClockParser.parse(entry.timings.Fajr, onDayStart: dayStart, calendar: cal),
                  let sunrise = PrayerClockParser.parse(entry.timings.Sunrise, onDayStart: dayStart, calendar: cal),
                  let dhuhr = PrayerClockParser.parse(entry.timings.Dhuhr, onDayStart: dayStart, calendar: cal),
                  let asr = PrayerClockParser.parse(entry.timings.Asr, onDayStart: dayStart, calendar: cal),
                  let maghrib = PrayerClockParser.parse(entry.timings.Maghrib, onDayStart: dayStart, calendar: cal),
                  let rawIsha = PrayerClockParser.parse(entry.timings.Isha, onDayStart: dayStart, calendar: cal) else {
                continue
            }
            let isha = PrayerClockParser.normalizeIsha(rawIsha, afterMaghrib: maghrib, calendar: cal)

            results.append(RawDailyPrayerTimes(
                dateKey: dateKey,
                locationLabel: locationLabel,
                source: .alAdhan,
                fajr: fajr,
                sunrise: sunrise,
                dhuhr: dhuhr,
                asr: asr,
                maghrib: maghrib,
                isha: isha
            ))
        }
        return results
    }

    public static func decodeOpenMeteoCities(from data: Data) throws -> [GeocodedCityResult] {
        struct CityRow: Decodable {
            let id: Int?
            let name: String
            let country: String?
            let latitude: Double
            let longitude: Double
            let timezone: String?
        }
        struct Payload: Decodable {
            let results: [CityRow]?
        }

        let decoded = try JSONDecoder().decode(Payload.self, from: data)
        return (decoded.results ?? []).map { row in
            GeocodedCityResult(
                id: "\(row.id ?? Int(row.latitude * 1000))-\(row.name)",
                name: row.name,
                country: row.country ?? "",
                latitude: row.latitude,
                longitude: row.longitude,
                timeZoneIdentifier: row.timezone
            )
        }
    }

    public static let builtInCities: [GeocodedCityResult] = [
        GeocodedCityResult(id: "sarajevo", name: "Sarajevo", country: "Bosnia and Herzegovina", latitude: 43.8563, longitude: 18.4131, timeZoneIdentifier: "Europe/Sarajevo"),
        GeocodedCityResult(id: "mostar", name: "Mostar", country: "Bosnia and Herzegovina", latitude: 43.3438, longitude: 17.8078, timeZoneIdentifier: "Europe/Sarajevo"),
        GeocodedCityResult(id: "tuzla", name: "Tuzla", country: "Bosnia and Herzegovina", latitude: 44.5384, longitude: 18.6671, timeZoneIdentifier: "Europe/Sarajevo"),
        GeocodedCityResult(id: "zenica", name: "Zenica", country: "Bosnia and Herzegovina", latitude: 44.2017, longitude: 17.9040, timeZoneIdentifier: "Europe/Sarajevo"),
        GeocodedCityResult(id: "banjaluka", name: "Banja Luka", country: "Bosnia and Herzegovina", latitude: 44.7722, longitude: 17.1910, timeZoneIdentifier: "Europe/Sarajevo"),
        GeocodedCityResult(id: "vienna", name: "Vienna", country: "Austria", latitude: 48.2082, longitude: 16.3738, timeZoneIdentifier: "Europe/Vienna"),
        GeocodedCityResult(id: "munich", name: "Munich", country: "Germany", latitude: 48.1351, longitude: 11.5820, timeZoneIdentifier: "Europe/Berlin"),
        GeocodedCityResult(id: "berlin", name: "Berlin", country: "Germany", latitude: 52.5200, longitude: 13.4050, timeZoneIdentifier: "Europe/Berlin"),
        GeocodedCityResult(id: "zurich", name: "Zurich", country: "Switzerland", latitude: 47.3769, longitude: 8.5417, timeZoneIdentifier: "Europe/Zurich"),
        GeocodedCityResult(id: "stockholm", name: "Stockholm", country: "Sweden", latitude: 59.3293, longitude: 18.0686, timeZoneIdentifier: "Europe/Stockholm"),
        GeocodedCityResult(id: "london", name: "London", country: "United Kingdom", latitude: 51.5074, longitude: -0.1278, timeZoneIdentifier: "Europe/London"),
        GeocodedCityResult(id: "istanbul", name: "Istanbul", country: "Turkey", latitude: 41.0082, longitude: 28.9784, timeZoneIdentifier: "Europe/Istanbul"),
        GeocodedCityResult(id: "makkah", name: "Makkah", country: "Saudi Arabia", latitude: 21.4225, longitude: 39.8262, timeZoneIdentifier: "Asia/Riyadh"),
        GeocodedCityResult(id: "madinah", name: "Madinah", country: "Saudi Arabia", latitude: 24.4672, longitude: 39.6112, timeZoneIdentifier: "Asia/Riyadh"),
        GeocodedCityResult(id: "cairo", name: "Cairo", country: "Egypt", latitude: 30.0444, longitude: 31.2357, timeZoneIdentifier: "Africa/Cairo"),
        GeocodedCityResult(id: "kualalumpur", name: "Kuala Lumpur", country: "Malaysia", latitude: 3.1390, longitude: 101.6869, timeZoneIdentifier: "Asia/Kuala_Lumpur"),
        GeocodedCityResult(id: "newyork", name: "New York", country: "United States", latitude: 40.7128, longitude: -74.0060, timeZoneIdentifier: "America/New_York"),
        GeocodedCityResult(id: "chicago", name: "Chicago", country: "United States", latitude: 41.8781, longitude: -87.6298, timeZoneIdentifier: "America/Chicago"),
        GeocodedCityResult(id: "toronto", name: "Toronto", country: "Canada", latitude: 43.6532, longitude: -79.3832, timeZoneIdentifier: "America/Toronto")
    ]
}
