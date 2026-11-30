import Foundation

/// Strategy implementation for the official Islamic Community in Bosnia & Herzegovina (`Vaktija.ba`) API.
public struct VaktijaBAProvider: PrayerScheduleProvider {
    public let source: PrayerScheduleSource = .vaktijaBA

    public init() {}

    public func fetchScheduleEntries(
        for date: Date,
        preferences: PrayerPreferences,
        calendar: Calendar,
        session: URLSession
    ) async -> [RawDailyPrayerTimes] {
        let comps = calendar.dateComponents([.year, .month, .day], from: date)
        guard let year = comps.year, let month = comps.month, let day = comps.day else {
            return []
        }

        // Self-heal stale/drifted IDs (e.g. legacy 25-city fallback indices) before querying Vaktija.ba.
        let resolvedID = Self.canonicalLocationID(
            preferences.vaktijaLocationID,
            name: preferences.vaktijaLocationName
        )

        // Try monthly endpoint first to populate the entire month cache in a single request.
        if let monthURL = URL(string: "https://api.vaktija.ba/vaktija/v1/\(resolvedID)/\(year)/\(month)") {
            do {
                var request = URLRequest(url: monthURL)
                request.timeoutInterval = 10
                let (data, response) = try await session.data(for: request)
                if let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode),
                   let monthEntries = try? Self.decodeMonth(
                       from: data,
                       year: year,
                       month: month,
                       fallbackLocation: preferences.vaktijaLocationName,
                       calendar: calendar
                   ),
                   !monthEntries.isEmpty {
                    return monthEntries
                }
            } catch {
                // Fall through to single-day endpoint
            }
        }

        guard let dayURL = URL(string: "https://api.vaktija.ba/vaktija/v1/\(resolvedID)/\(year)/\(month)/\(day)") else {
            return []
        }

        do {
            var request = URLRequest(url: dayURL)
            request.timeoutInterval = 10
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
                return []
            }
            let dayEntry = try Self.decodeDay(
                from: data,
                for: date,
                fallbackLocation: preferences.vaktijaLocationName,
                calendar: calendar
            )
            return [dayEntry]
        } catch {
            return []
        }
    }

    public func fetchLocations(session: URLSession) async -> [VaktijaLocation]? {
        guard let url = URL(string: "https://api.vaktija.ba/vaktija/v1/lokacije") else {
            return nil
        }

        do {
            var request = URLRequest(url: url)
            request.timeoutInterval = 10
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

    // MARK: - Canonical ID Resolution & Search

    /// Resolves a stored `(id, name)` pair against the verified 118-city `Vaktija.ba` index table.
    ///
    /// Legacy macOS builds shipped a 25-city fallback with shifted array indexes (for example,
    /// Bihać at `3` instead of `2`, Tešanj at `89` instead of `88`). Matching by normalized city
    /// name repairs persisted preferences automatically while keeping valid API indices intact.
    public static func canonicalLocationID(_ storedID: Int, name: String?) -> Int {
        let normName = CitySearch.normalize(name)
        if !normName.isEmpty {
            if let exact = fallbackLocations.first(where: { CitySearch.normalize($0.name) == normName }) {
                return exact.id
            }
            // Also resolve known BiH aliases such as "Livno" -> "Hlivno" (40) or "Kneževo" -> "Skender-Vakuf" (78).
            if let aliasMatch = searchLocations(fallbackLocations, query: normName, limit: 1).first,
               CitySearch.score(name: aliasMatch.name, normalizedQuery: normName) == 0 {
                return aliasMatch.id
            }
        }
        return storedID
    }

    /// Resolves the canonical `VaktijaLocation` for a stored `(id, name)` pair if known.
    public static func canonicalLocation(id storedID: Int, name: String?) -> VaktijaLocation? {
        let resolvedID = canonicalLocationID(storedID, name: name)
        return fallbackLocations.first { $0.id == resolvedID }
    }

    /// Diacritic-insensitive, alias-aware search over `Vaktija.ba` locations powered by `CitySearch`.
    public static func searchLocations(
        _ locations: [VaktijaLocation],
        query: String,
        limit: Int = 50
    ) -> [VaktijaLocation] {
        let normalizedQuery = CitySearch.normalize(query)
        guard !normalizedQuery.isEmpty else {
            return Array(locations.prefix(limit))
        }

        var scored: [(location: VaktijaLocation, score: Int)] = []
        scored.reserveCapacity(min(locations.count, limit * 2))

        for loc in locations {
            if let score = CitySearch.score(name: loc.name, normalizedQuery: normalizedQuery) {
                scored.append((loc, score))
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

    // MARK: - Pure Static Decoders

    public static func decodeLocations(from data: Data) throws -> [VaktijaLocation] {
        let names = try JSONDecoder().decode([String].self, from: data)
        return names.enumerated().map { index, name in
            VaktijaLocation(id: index, name: name)
        }
    }

    public static func decodeDay(
        from data: Data,
        for date: Date,
        fallbackLocation: String,
        calendar: Calendar
    ) throws -> RawDailyPrayerTimes {
        struct Payload: Decodable {
            let lokacija: String?
            let vakat: [String]
        }

        let decoded = try JSONDecoder().decode(Payload.self, from: data)
        guard decoded.vakat.count >= 6 else {
            throw PrayerServiceError.invalidPayload("Expected 6 vakat entries, received \(decoded.vakat.count)")
        }

        let dayStart = calendar.startOfDay(for: date)
        let dateKey = DailyErgonomicStats.makeDateKey(for: date, calendar: calendar)
        let label = decoded.lokacija ?? fallbackLocation

        let times = try decoded.vakat.prefix(6).map { raw -> Date in
            guard let parsed = PrayerClockParser.parse(raw, onDayStart: dayStart, calendar: calendar) else {
                throw PrayerServiceError.invalidPayload("Unrecognized time string '\(raw)'")
            }
            return parsed
        }
        let isha = PrayerClockParser.normalizeIsha(times[5], afterMaghrib: times[4], calendar: calendar)

        return RawDailyPrayerTimes(
            dateKey: dateKey,
            locationLabel: label,
            source: .vaktijaBA,
            fajr: times[0],
            sunrise: times[1],
            dhuhr: times[2],
            asr: times[3],
            maghrib: times[4],
            isha: isha
        )
    }

    public static func decodeMonth(
        from data: Data,
        year: Int,
        month: Int,
        fallbackLocation: String,
        calendar: Calendar
    ) throws -> [RawDailyPrayerTimes] {
        struct MonthDay: Decodable {
            let vakat: [String]
        }
        struct MonthPayload: Decodable {
            let lokacija: String?
            let dan: [MonthDay]
        }

        let decoded = try JSONDecoder().decode(MonthPayload.self, from: data)
        let label = decoded.lokacija ?? fallbackLocation
        var results: [RawDailyPrayerTimes] = []

        for (index, dayItem) in decoded.dan.enumerated() {
            guard dayItem.vakat.count >= 6 else { continue }
            var comps = DateComponents()
            comps.year = year
            comps.month = month
            comps.day = index + 1
            guard let dayDate = calendar.date(from: comps) else { continue }
            let dayStart = calendar.startOfDay(for: dayDate)
            let dateKey = DailyErgonomicStats.makeDateKey(for: dayDate, calendar: calendar)

            let parsedTimes = dayItem.vakat.prefix(6).compactMap {
                PrayerClockParser.parse($0, onDayStart: dayStart, calendar: calendar)
            }
            guard parsedTimes.count == 6 else { continue }
            let isha = PrayerClockParser.normalizeIsha(parsedTimes[5], afterMaghrib: parsedTimes[4], calendar: calendar)

            results.append(RawDailyPrayerTimes(
                dateKey: dateKey,
                locationLabel: label,
                source: .vaktijaBA,
                fajr: parsedTimes[0],
                sunrise: parsedTimes[1],
                dhuhr: parsedTimes[2],
                asr: parsedTimes[3],
                maghrib: parsedTimes[4],
                isha: isha
            ))
        }
        return results
    }

    /// Complete 118-city offline location catalog verified against the live `Vaktija.ba` `/lokacije` array.
    /// IDs are the exact 0-based array indexes used by Vaktija.ba schedule endpoints — do not reorder.
    public static let fallbackLocations: [VaktijaLocation] = [
        VaktijaLocation(id: 0, name: "Banovići"),
        VaktijaLocation(id: 1, name: "Banja Luka"),
        VaktijaLocation(id: 2, name: "Bihać"),
        VaktijaLocation(id: 3, name: "Bijeljina"),
        VaktijaLocation(id: 4, name: "Bileća"),
        VaktijaLocation(id: 5, name: "Bosanski Brod"),
        VaktijaLocation(id: 6, name: "Bosanska Dubica"),
        VaktijaLocation(id: 7, name: "Bosanska Gradiška"),
        VaktijaLocation(id: 8, name: "Bosansko Grahovo"),
        VaktijaLocation(id: 9, name: "Bosanska Krupa"),
        VaktijaLocation(id: 10, name: "Bosanski Novi"),
        VaktijaLocation(id: 11, name: "Bosanski Petrovac"),
        VaktijaLocation(id: 12, name: "Bosanski Šamac"),
        VaktijaLocation(id: 13, name: "Bratunac"),
        VaktijaLocation(id: 14, name: "Brčko"),
        VaktijaLocation(id: 15, name: "Breza"),
        VaktijaLocation(id: 16, name: "Bugojno"),
        VaktijaLocation(id: 17, name: "Busovača"),
        VaktijaLocation(id: 18, name: "Bužim"),
        VaktijaLocation(id: 19, name: "Cazin"),
        VaktijaLocation(id: 20, name: "Čajniče"),
        VaktijaLocation(id: 21, name: "Čapljina"),
        VaktijaLocation(id: 22, name: "Čelić"),
        VaktijaLocation(id: 23, name: "Čelinac"),
        VaktijaLocation(id: 24, name: "Čitluk"),
        VaktijaLocation(id: 25, name: "Derventa"),
        VaktijaLocation(id: 26, name: "Doboj"),
        VaktijaLocation(id: 27, name: "Donji Vakuf"),
        VaktijaLocation(id: 28, name: "Drvar"),
        VaktijaLocation(id: 29, name: "Foča"),
        VaktijaLocation(id: 30, name: "Fojnica"),
        VaktijaLocation(id: 31, name: "Gacko"),
        VaktijaLocation(id: 32, name: "Glamoč"),
        VaktijaLocation(id: 33, name: "Goražde"),
        VaktijaLocation(id: 34, name: "Gornji Vakuf"),
        VaktijaLocation(id: 35, name: "Gračanica"),
        VaktijaLocation(id: 36, name: "Gradačac"),
        VaktijaLocation(id: 37, name: "Grude"),
        VaktijaLocation(id: 38, name: "Hadžići"),
        VaktijaLocation(id: 39, name: "Han-Pijesak"),
        VaktijaLocation(id: 40, name: "Hlivno"),
        VaktijaLocation(id: 41, name: "Ilijaš"),
        VaktijaLocation(id: 42, name: "Jablanica"),
        VaktijaLocation(id: 43, name: "Jajce"),
        VaktijaLocation(id: 44, name: "Kakanj"),
        VaktijaLocation(id: 45, name: "Kalesija"),
        VaktijaLocation(id: 46, name: "Kalinovik"),
        VaktijaLocation(id: 47, name: "Kiseljak"),
        VaktijaLocation(id: 48, name: "Kladanj"),
        VaktijaLocation(id: 49, name: "Ključ"),
        VaktijaLocation(id: 50, name: "Konjic"),
        VaktijaLocation(id: 51, name: "Kotor-Varoš"),
        VaktijaLocation(id: 52, name: "Kreševo"),
        VaktijaLocation(id: 53, name: "Kupres"),
        VaktijaLocation(id: 54, name: "Laktaši"),
        VaktijaLocation(id: 55, name: "Lopare"),
        VaktijaLocation(id: 56, name: "Lukavac"),
        VaktijaLocation(id: 57, name: "Ljubinje"),
        VaktijaLocation(id: 58, name: "Ljubuški"),
        VaktijaLocation(id: 59, name: "Maglaj"),
        VaktijaLocation(id: 60, name: "Modriča"),
        VaktijaLocation(id: 61, name: "Mostar"),
        VaktijaLocation(id: 62, name: "Mrkonjić-Grad"),
        VaktijaLocation(id: 63, name: "Neum"),
        VaktijaLocation(id: 64, name: "Nevesinje"),
        VaktijaLocation(id: 65, name: "Novi Travnik"),
        VaktijaLocation(id: 66, name: "Odžak"),
        VaktijaLocation(id: 67, name: "Olovo"),
        VaktijaLocation(id: 68, name: "Orašje"),
        VaktijaLocation(id: 69, name: "Pale"),
        VaktijaLocation(id: 70, name: "Posušje"),
        VaktijaLocation(id: 71, name: "Prijedor"),
        VaktijaLocation(id: 72, name: "Prnjavor"),
        VaktijaLocation(id: 73, name: "Prozor"),
        VaktijaLocation(id: 74, name: "Rogatica"),
        VaktijaLocation(id: 75, name: "Rudo"),
        VaktijaLocation(id: 76, name: "Sanski Most"),
        VaktijaLocation(id: 77, name: "Sarajevo"),
        VaktijaLocation(id: 78, name: "Skender-Vakuf"),
        VaktijaLocation(id: 79, name: "Sokolac"),
        VaktijaLocation(id: 80, name: "Srbac"),
        VaktijaLocation(id: 81, name: "Srebrenica"),
        VaktijaLocation(id: 82, name: "Srebrenik"),
        VaktijaLocation(id: 83, name: "Stolac"),
        VaktijaLocation(id: 84, name: "Šekovići"),
        VaktijaLocation(id: 85, name: "Šipovo"),
        VaktijaLocation(id: 86, name: "Široki Brijeg"),
        VaktijaLocation(id: 87, name: "Teslić"),
        VaktijaLocation(id: 88, name: "Tešanj"),
        VaktijaLocation(id: 89, name: "Tomislav-Grad"),
        VaktijaLocation(id: 90, name: "Travnik"),
        VaktijaLocation(id: 91, name: "Trebinje"),
        VaktijaLocation(id: 92, name: "Trnovo"),
        VaktijaLocation(id: 93, name: "Tuzla"),
        VaktijaLocation(id: 94, name: "Ugljevik"),
        VaktijaLocation(id: 95, name: "Vareš"),
        VaktijaLocation(id: 96, name: "Velika Kladuša"),
        VaktijaLocation(id: 97, name: "Visoko"),
        VaktijaLocation(id: 98, name: "Višegrad"),
        VaktijaLocation(id: 99, name: "Vitez"),
        VaktijaLocation(id: 100, name: "Vlasenica"),
        VaktijaLocation(id: 101, name: "Zavidovići"),
        VaktijaLocation(id: 102, name: "Zenica"),
        VaktijaLocation(id: 103, name: "Zvornik"),
        VaktijaLocation(id: 104, name: "Žepa"),
        VaktijaLocation(id: 105, name: "Žepče"),
        VaktijaLocation(id: 106, name: "Živinice"),
        VaktijaLocation(id: 107, name: "Bijelo Polje"),
        VaktijaLocation(id: 108, name: "Gusinje"),
        VaktijaLocation(id: 109, name: "Nova Varoš"),
        VaktijaLocation(id: 110, name: "Novi Pazar"),
        VaktijaLocation(id: 111, name: "Plav"),
        VaktijaLocation(id: 112, name: "Pljevlja"),
        VaktijaLocation(id: 113, name: "Priboj"),
        VaktijaLocation(id: 114, name: "Prijepolje"),
        VaktijaLocation(id: 115, name: "Rožaje"),
        VaktijaLocation(id: 116, name: "Sjenica"),
        VaktijaLocation(id: 117, name: "Tutin")
    ]
}
