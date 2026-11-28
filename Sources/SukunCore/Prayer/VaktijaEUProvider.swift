import Foundation

/// Strategy implementation for `Vaktija.eu` covering 6,600+ European cities (Austria, Germany, Switzerland,
/// Sweden, France, Benelux, Italy, Balkans, and more).
public struct VaktijaEUProvider: PrayerScheduleProvider {
    public let source: PrayerScheduleSource = .vaktijaEU

    public init() {}

    public func fetchScheduleEntries(
        for date: Date,
        preferences: PrayerPreferences,
        calendar: Calendar,
        session: URLSession
    ) async -> [RawDailyPrayerTimes] {
        // Optional authenticated v4 API (returns entire year when `api-key` is provided)
        let trimmedKey = preferences.vaktijaEUAPIKey.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedKey.isEmpty,
           let apiURL = URL(string: "https://api.vaktija.eu/v4/locations/\(preferences.vaktijaEULocationID)") {
            do {
                var request = URLRequest(url: apiURL)
                request.timeoutInterval = 12
                request.setValue(trimmedKey, forHTTPHeaderField: "api-key")
                let (data, response) = try await session.data(for: request)
                if let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) {
                    let yearEntries = try Self.decodeV4Year(
                        from: data,
                        referenceYear: calendar.component(.year, from: date),
                        fallbackLocation: preferences.vaktijaEULocationName,
                        fallbackCalendar: calendar
                    )
                    if !yearEntries.isEmpty {
                        return yearEntries
                    }
                }
            } catch {
                // Fall through to zero-config public Vaktija.eu page schedule
            }
        }

        // Zero-config public schedule page embedding `__NEXT_DATA__` with full current month + IANA timezone
        let slug = preferences.vaktijaEULocationSlug.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !slug.isEmpty,
              let encodedSlug = slug.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed),
              let pageURL = URL(string: "https://vaktija.eu/\(encodedSlug)") else {
            return []
        }

        do {
            var request = URLRequest(url: pageURL)
            request.timeoutInterval = 12
            request.setValue("Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7)", forHTTPHeaderField: "User-Agent")
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
                return []
            }
            let decoded = try Self.decodePageHTML(
                from: data,
                fallbackLocation: preferences.vaktijaEULocationName,
                fallbackCalendar: calendar
            )
            return decoded.entries
        } catch {
            return []
        }
    }

    public func fetchLocations(session: URLSession) async -> [VaktijaEULocation]? {
        guard let url = URL(string: "https://api.vaktija.eu/v4/locations") else {
            return nil
        }

        do {
            var request = URLRequest(url: url)
            request.timeoutInterval = 12
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
                return nil
            }
            let decoded = try Self.decodeLocations(from: data)
            return decoded.isEmpty ? nil : decoded
        } catch {
            return nil
        }
    }

    // MARK: - Pure Static Decoders & Search Helpers

    public static func decodeLocations(from data: Data) throws -> [VaktijaEULocation] {
        struct CountryRow: Decodable {
            let name: String?
            let code: String?
        }
        struct LocationRow: Decodable {
            let id: Int
            let name: String
            let slug: String
            let latitude: Double?
            let longitude: Double?
            let country: CountryRow?
        }
        struct Response: Decodable {
            let data: [LocationRow]
        }

        let decoded = try JSONDecoder().decode(Response.self, from: data)
        return decoded.data
            .map { row in
                VaktijaEULocation(
                    id: row.id,
                    name: row.name,
                    slug: row.slug,
                    latitude: row.latitude ?? 48.2082,
                    longitude: row.longitude ?? 16.3738,
                    countryCode: row.country?.code ?? "",
                    countryName: row.country?.name ?? ""
                )
            }
            .sorted { lhs, rhs in
                lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
            }
    }

    public static func decodeV4Year(
        from data: Data,
        referenceYear: Int,
        fallbackLocation: String,
        fallbackCalendar: Calendar
    ) throws -> [RawDailyPrayerTimes] {
        struct DayRow: Decodable {
            let day: Int
            let month: Int
            let fajr: String
            let sunrise: String
            let dhuhr: String
            let asr: String
            let maghrib: String
            let isha: String
        }
        struct MonthContainer: Decodable {
            let days: [String: DayRow]
        }
        struct LocationData: Decodable {
            let name: String?
            let timezone: String?
            let months: [String: MonthContainer]
        }
        struct Response: Decodable {
            let data: LocationData
        }

        let decoded = try JSONDecoder().decode(Response.self, from: data)
        var cal = fallbackCalendar
        if let tzID = decoded.data.timezone, let tz = TimeZone(identifier: tzID) {
            cal.timeZone = tz
        }
        let label = decoded.data.name ?? fallbackLocation
        var results: [RawDailyPrayerTimes] = []

        for (_, monthContainer) in decoded.data.months {
            for (_, dayRow) in monthContainer.days {
                var comps = DateComponents()
                comps.year = referenceYear
                comps.month = dayRow.month
                comps.day = dayRow.day
                guard let dayDate = cal.date(from: comps) else { continue }
                let dayStart = cal.startOfDay(for: dayDate)
                let dateKey = DailyErgonomicStats.makeDateKey(for: dayDate, calendar: cal)

                guard let fajr = PrayerClockParser.parse(dayRow.fajr, onDayStart: dayStart, calendar: cal),
                      let sunrise = PrayerClockParser.parse(dayRow.sunrise, onDayStart: dayStart, calendar: cal),
                      let dhuhr = PrayerClockParser.parse(dayRow.dhuhr, onDayStart: dayStart, calendar: cal),
                      let asr = PrayerClockParser.parse(dayRow.asr, onDayStart: dayStart, calendar: cal),
                      let maghrib = PrayerClockParser.parse(dayRow.maghrib, onDayStart: dayStart, calendar: cal),
                      let rawIsha = PrayerClockParser.parse(dayRow.isha, onDayStart: dayStart, calendar: cal) else {
                    continue
                }
                let isha = PrayerClockParser.normalizeIsha(rawIsha, afterMaghrib: maghrib, calendar: cal)

                results.append(RawDailyPrayerTimes(
                    dateKey: dateKey,
                    locationLabel: label,
                    source: .vaktijaEU,
                    fajr: fajr,
                    sunrise: sunrise,
                    dhuhr: dhuhr,
                    asr: asr,
                    maghrib: maghrib,
                    isha: isha
                ))
            }
        }
        return results.sorted { $0.dateKey < $1.dateKey }
    }

    public static func decodePageHTML(
        from data: Data,
        fallbackLocation: String,
        fallbackCalendar: Calendar
    ) throws -> (entries: [RawDailyPrayerTimes], resolvedTimeZoneIdentifier: String?) {
        guard let html = String(data: data, encoding: .utf8) else {
            throw PrayerServiceError.invalidPayload("Unable to decode Vaktija.eu page UTF-8 text.")
        }

        let marker = "id=\"__NEXT_DATA__\""
        guard let markerRange = html.range(of: marker),
              let openEnd = html[markerRange.upperBound...].range(of: ">"),
              let closeRange = html[openEnd.upperBound...].range(of: "</script>") else {
            throw PrayerServiceError.invalidPayload("Missing __NEXT_DATA__ payload on Vaktija.eu page.")
        }

        let jsonString = String(html[openEnd.upperBound..<closeRange.lowerBound])
        guard let jsonData = jsonString.data(using: .utf8) else {
            throw PrayerServiceError.invalidPayload("Invalid __NEXT_DATA__ UTF-8 encoding.")
        }

        struct LocationRes: Decodable {
            let name: String?
            let timezone: String?
        }
        struct PrayerBlock: Decodable {
            let fajr: String
            let sunrise: String
            let dhuhr: String
            let asr: String
            let maghrib: String
            let isha: String
        }
        struct MonthDay: Decodable {
            let day: Int
            let fajr: String
            let sunrise: String
            let dhuhr: String
            let asr: String
            let maghrib: String
            let isha: String
        }
        struct PageProps: Decodable {
            let locationRes: LocationRes?
            let dailyPrayersRes: PrayerBlock?
            let monthStart: String?
            let monthDays: [MonthDay]?
            let todayDay: Int?
        }
        struct PropsWrapper: Decodable {
            let pageProps: PageProps
        }
        struct NextData: Decodable {
            let props: PropsWrapper
        }

        let decoded = try JSONDecoder().decode(NextData.self, from: jsonData)
        let pageProps = decoded.props.pageProps
        var cal = fallbackCalendar
        let resolvedTZ = pageProps.locationRes?.timezone
        if let resolvedTZ, let tz = TimeZone(identifier: resolvedTZ) {
            cal.timeZone = tz
        }
        let label = pageProps.locationRes?.name ?? fallbackLocation

        let monthParts = pageProps.monthStart?.split(separator: "-")
        let validMonthParts = (monthParts?.count == 3) ? monthParts : nil
        let parsedYear = validMonthParts.flatMap { Int($0[0]) }
        let parsedMonth = validMonthParts.flatMap { Int($0[1]) }

        var results: [RawDailyPrayerTimes] = []

        if let year = parsedYear,
           let month = parsedMonth,
           let monthDays = pageProps.monthDays,
           !monthDays.isEmpty {
            for row in monthDays {
                var comps = DateComponents()
                comps.year = year
                comps.month = month
                comps.day = row.day
                guard let dayDate = cal.date(from: comps) else { continue }
                let dayStart = cal.startOfDay(for: dayDate)
                let dateKey = DailyErgonomicStats.makeDateKey(for: dayDate, calendar: cal)

                guard let fajr = PrayerClockParser.parse(row.fajr, onDayStart: dayStart, calendar: cal),
                      let sunrise = PrayerClockParser.parse(row.sunrise, onDayStart: dayStart, calendar: cal),
                      let dhuhr = PrayerClockParser.parse(row.dhuhr, onDayStart: dayStart, calendar: cal),
                      let asr = PrayerClockParser.parse(row.asr, onDayStart: dayStart, calendar: cal),
                      let maghrib = PrayerClockParser.parse(row.maghrib, onDayStart: dayStart, calendar: cal),
                      let rawIsha = PrayerClockParser.parse(row.isha, onDayStart: dayStart, calendar: cal) else {
                    continue
                }
                let isha = PrayerClockParser.normalizeIsha(rawIsha, afterMaghrib: maghrib, calendar: cal)

                results.append(RawDailyPrayerTimes(
                    dateKey: dateKey,
                    locationLabel: label,
                    source: .vaktijaEU,
                    fajr: fajr,
                    sunrise: sunrise,
                    dhuhr: dhuhr,
                    asr: asr,
                    maghrib: maghrib,
                    isha: isha
                ))
            }
        }

        if results.isEmpty, let daily = pageProps.dailyPrayersRes {
            var targetDate = Date()
            if let year = parsedYear,
               let month = parsedMonth,
               let todayDay = pageProps.todayDay {
                var comps = DateComponents()
                comps.year = year
                comps.month = month
                comps.day = todayDay
                if let d = cal.date(from: comps) {
                    targetDate = d
                }
            }
            let dayStart = cal.startOfDay(for: targetDate)
            let dateKey = DailyErgonomicStats.makeDateKey(for: targetDate, calendar: cal)
            if let fajr = PrayerClockParser.parse(daily.fajr, onDayStart: dayStart, calendar: cal),
               let sunrise = PrayerClockParser.parse(daily.sunrise, onDayStart: dayStart, calendar: cal),
               let dhuhr = PrayerClockParser.parse(daily.dhuhr, onDayStart: dayStart, calendar: cal),
               let asr = PrayerClockParser.parse(daily.asr, onDayStart: dayStart, calendar: cal),
               let maghrib = PrayerClockParser.parse(daily.maghrib, onDayStart: dayStart, calendar: cal),
               let rawIsha = PrayerClockParser.parse(daily.isha, onDayStart: dayStart, calendar: cal) {
                let isha = PrayerClockParser.normalizeIsha(rawIsha, afterMaghrib: maghrib, calendar: cal)
                results.append(RawDailyPrayerTimes(
                    dateKey: dateKey,
                    locationLabel: label,
                    source: .vaktijaEU,
                    fajr: fajr,
                    sunrise: sunrise,
                    dhuhr: dhuhr,
                    asr: asr,
                    maghrib: maghrib,
                    isha: isha
                ))
            }
        }

        guard !results.isEmpty else {
            throw PrayerServiceError.invalidPayload("No prayer times found in Vaktija.eu page data.")
        }

        return (results, resolvedTZ)
    }

    public static func searchLocations(
        _ locations: [VaktijaEULocation],
        query: String,
        countryCode: String? = nil,
        limit: Int = 40
    ) -> [VaktijaEULocation] {
        let countryFiltered: [VaktijaEULocation]
        if let countryCode, !countryCode.isEmpty {
            countryFiltered = locations.filter { $0.countryCode.caseInsensitiveCompare(countryCode) == .orderedSame }
        } else {
            countryFiltered = locations
        }

        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return Array(countryFiltered.prefix(limit))
        }

        let normalizedQuery = normalizeSearchText(trimmed)
        let aliasTerms = euCityAliases[normalizedQuery] ?? []
        let candidateTerms = [normalizedQuery] + aliasTerms

        var scored: [(location: VaktijaEULocation, score: Int)] = []
        scored.reserveCapacity(min(countryFiltered.count, limit * 2))

        for loc in countryFiltered {
            let normName = normalizeSearchText(loc.name)
            let normSlug = normalizeSearchText(loc.slug.replacingOccurrences(of: "-", with: " "))
            let normCountry = normalizeSearchText(loc.displayCountryName)

            var bestScore: Int?
            for term in candidateTerms {
                if normName == term || normSlug == term {
                    bestScore = min(bestScore ?? .max, 0)
                } else if normName.hasPrefix(term) || normSlug.hasPrefix(term) {
                    bestScore = min(bestScore ?? .max, 1)
                } else if normName.contains(term) || normSlug.contains(term) {
                    bestScore = min(bestScore ?? .max, 2)
                } else if normCountry.contains(term) {
                    bestScore = min(bestScore ?? .max, 3)
                }
            }
            if let bestScore {
                scored.append((loc, bestScore))
            }
        }

        scored.sort { lhs, rhs in
            if lhs.score != rhs.score { return lhs.score < rhs.score }
            if lhs.location.name.count != rhs.location.name.count {
                return lhs.location.name.count < rhs.location.name.count
            }
            return lhs.location.name.localizedCaseInsensitiveCompare(rhs.location.name) == .orderedAscending
        }

        return Array(scored.prefix(limit).map(\.location))
    }

    private static func normalizeSearchText(_ raw: String) -> String {
        raw.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .current)
            .replacingOccurrences(of: "ö", with: "o")
            .replacingOccurrences(of: "ü", with: "u")
            .replacingOccurrences(of: "ä", with: "a")
            .replacingOccurrences(of: "ø", with: "o")
            .replacingOccurrences(of: "æ", with: "ae")
            .replacingOccurrences(of: "ß", with: "ss")
            .lowercased()
    }

    private static let euCityAliases: [String: [String]] = [
        "vienna": ["wien"],
        "munich": ["muenchen", "munchen"],
        "cologne": ["koeln", "koln"],
        "nuremberg": ["nuernberg", "nurnberg"],
        "copenhagen": ["kobenhavn", "kopenhagen"],
        "gothenburg": ["goteborg", "goeteborg"],
        "geneva": ["geneve", "genf"],
        "zurich": ["zuerich", "zurich"],
        "prague": ["praha"],
        "belgrade": ["beograd"],
        "milan": ["milano"],
        "rome": ["roma"],
        "venice": ["venezia"],
        "florence": ["firenze"],
        "naples": ["napoli"],
        "turin": ["torino"],
        "warsaw": ["warszawa"],
        "brussels": ["bruxelles", "brussel"]
    ]

    /// Popular European locations with verified Vaktija.eu v4 IDs and slugs for instant offline selection.
    public static let fallbackLocations: [VaktijaEULocation] = [
        VaktijaEULocation(id: 288, name: "Wien", slug: "wien", latitude: 48.2082, longitude: 16.3738, countryCode: "AT", countryName: "Austria"),
        VaktijaEULocation(id: 277, name: "Graz", slug: "graz", latitude: 47.0707, longitude: 15.4395, countryCode: "AT", countryName: "Austria"),
        VaktijaEULocation(id: 280, name: "Linz", slug: "linz", latitude: 48.3069, longitude: 14.2858, countryCode: "AT", countryName: "Austria"),
        VaktijaEULocation(id: 283, name: "Salzburg", slug: "salzburg", latitude: 47.8095, longitude: 13.0550, countryCode: "AT", countryName: "Austria"),
        VaktijaEULocation(id: 278, name: "Innsbruck", slug: "innsbruck", latitude: 47.2692, longitude: 11.4041, countryCode: "AT", countryName: "Austria"),
        VaktijaEULocation(id: 5, name: "München", slug: "muenchen", latitude: 48.1351, longitude: 11.5820, countryCode: "DE", countryName: "Germany"),
        VaktijaEULocation(id: 3, name: "Berlin", slug: "berlin", latitude: 52.5200, longitude: 13.4050, countryCode: "DE", countryName: "Germany"),
        VaktijaEULocation(id: 4, name: "Frankfurt", slug: "frankfurt", latitude: 50.1109, longitude: 8.6821, countryCode: "DE", countryName: "Germany"),
        VaktijaEULocation(id: 1, name: "Stuttgart", slug: "stuttgart", latitude: 48.7758, longitude: 9.1829, countryCode: "DE", countryName: "Germany"),
        VaktijaEULocation(id: 2, name: "Hamburg", slug: "hamburg", latitude: 53.5511, longitude: 9.9937, countryCode: "DE", countryName: "Germany"),
        VaktijaEULocation(id: 63, name: "Köln", slug: "koeln", latitude: 50.9375, longitude: 6.9603, countryCode: "DE", countryName: "Germany"),
        VaktijaEULocation(id: 7, name: "Ulm", slug: "ulm", latitude: 48.4011, longitude: 9.9876, countryCode: "DE", countryName: "Germany"),
        VaktijaEULocation(id: 240, name: "Zürich", slug: "zuerich", latitude: 47.3769, longitude: 8.5417, countryCode: "CH", countryName: "Switzerland"),
        VaktijaEULocation(id: 243, name: "Basel", slug: "basel", latitude: 47.5596, longitude: 7.5886, countryCode: "CH", countryName: "Switzerland"),
        VaktijaEULocation(id: 244, name: "Bern", slug: "bern", latitude: 46.9480, longitude: 7.4474, countryCode: "CH", countryName: "Switzerland"),
        VaktijaEULocation(id: 4932, name: "Lausanne", slug: "lausanne", latitude: 46.5667, longitude: 6.5993, countryCode: "CH", countryName: "Switzerland"),
        VaktijaEULocation(id: 122, name: "Stockholm", slug: "stockholm", latitude: 59.3293, longitude: 18.0686, countryCode: "SE", countryName: "Sweden"),
        VaktijaEULocation(id: 118, name: "Malmö", slug: "malmoe", latitude: 55.6050, longitude: 13.0038, countryCode: "SE", countryName: "Sweden"),
        VaktijaEULocation(id: 114, name: "Göteborg", slug: "goeteborg", latitude: 57.7089, longitude: 11.9746, countryCode: "SE", countryName: "Sweden"),
        VaktijaEULocation(id: 77, name: "København", slug: "kopenhagen", latitude: 55.6761, longitude: 12.5683, countryCode: "DK", countryName: "Denmark"),
        VaktijaEULocation(id: 97, name: "Oslo", slug: "oslo", latitude: 59.9139, longitude: 10.7522, countryCode: "NO", countryName: "Norway"),
        VaktijaEULocation(id: 260, name: "Amsterdam", slug: "amsterdam", latitude: 52.3676, longitude: 4.9041, countryCode: "NL", countryName: "Netherlands"),
        VaktijaEULocation(id: 261, name: "Rotterdam", slug: "rotterdam", latitude: 51.9244, longitude: 4.4777, countryCode: "NL", countryName: "Netherlands"),
        VaktijaEULocation(id: 258, name: "Luxembourg", slug: "luxembourg", latitude: 49.6116, longitude: 6.1319, countryCode: "LU", countryName: "Luxembourg"),
        VaktijaEULocation(id: 530, name: "Paris", slug: "paris", latitude: 48.8566, longitude: 2.3522, countryCode: "FR", countryName: "France"),
        VaktijaEULocation(id: 521, name: "Lyon", slug: "lyon", latitude: 45.7640, longitude: 4.8357, countryCode: "FR", countryName: "France"),
        VaktijaEULocation(id: 500, name: "Ljubljana", slug: "ljubljana", latitude: 46.0569, longitude: 14.5058, countryCode: "SI", countryName: "Slovenia"),
        VaktijaEULocation(id: 484, name: "Zagreb", slug: "zagreb", latitude: 45.8150, longitude: 15.9819, countryCode: "HR", countryName: "Croatia"),
        VaktijaEULocation(id: 132, name: "Sarajevo", slug: "sarajevo", latitude: 43.8563, longitude: 18.4131, countryCode: "BA", countryName: "Bosnia & Herzegovina"),
        VaktijaEULocation(id: 194, name: "Mostar", slug: "mostar", latitude: 43.3438, longitude: 17.8078, countryCode: "BA", countryName: "Bosnia & Herzegovina"),
        VaktijaEULocation(id: 225, name: "Tuzla", slug: "tuzla", latitude: 44.5384, longitude: 18.6763, countryCode: "BA", countryName: "Bosnia & Herzegovina"),
        VaktijaEULocation(id: 134, name: "Banja Luka", slug: "banja-luka", latitude: 44.7722, longitude: 17.1910, countryCode: "BA", countryName: "Bosnia & Herzegovina"),
        VaktijaEULocation(id: 453, name: "Beograd", slug: "beograd", latitude: 44.7866, longitude: 20.4489, countryCode: "RS", countryName: "Serbia"),
        VaktijaEULocation(id: 463, name: "Podgorica", slug: "podgorica", latitude: 42.4304, longitude: 19.2594, countryCode: "ME", countryName: "Montenegro")
    ]
}
