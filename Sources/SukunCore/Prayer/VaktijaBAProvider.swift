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

        // Try monthly endpoint first to populate the entire month cache in a single request.
        if let monthURL = URL(string: "https://api.vaktija.ba/vaktija/v1/\(preferences.vaktijaLocationID)/\(year)/\(month)") {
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

        guard let dayURL = URL(string: "https://api.vaktija.ba/vaktija/v1/\(preferences.vaktijaLocationID)/\(year)/\(month)/\(day)") else {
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

    /// Built-in subset of Bosnia & Herzegovina / Sandzak location IDs for immediate offline startup.
    public static let fallbackLocations: [VaktijaLocation] = [
        VaktijaLocation(id: 1, name: "Banja Luka"),
        VaktijaLocation(id: 3, name: "Bihać"),
        VaktijaLocation(id: 7, name: "Brčko"),
        VaktijaLocation(id: 11, name: "Bugojno"),
        VaktijaLocation(id: 12, name: "Cazin"),
        VaktijaLocation(id: 19, name: "Doboj"),
        VaktijaLocation(id: 31, name: "Goražde"),
        VaktijaLocation(id: 32, name: "Gornji Vakuf"),
        VaktijaLocation(id: 33, name: "Gračanica"),
        VaktijaLocation(id: 34, name: "Gradačac"),
        VaktijaLocation(id: 43, name: "Jajce"),
        VaktijaLocation(id: 46, name: "Kakanj"),
        VaktijaLocation(id: 50, name: "Konjic"),
        VaktijaLocation(id: 59, name: "Livno"),
        VaktijaLocation(id: 66, name: "Mostar"),
        VaktijaLocation(id: 71, name: "Novi Pazar"),
        VaktijaLocation(id: 74, name: "Prijedor"),
        VaktijaLocation(id: 77, name: "Sarajevo"),
        VaktijaLocation(id: 83, name: "Srebrenica"),
        VaktijaLocation(id: 89, name: "Tešanj"),
        VaktijaLocation(id: 90, name: "Travnik"),
        VaktijaLocation(id: 92, name: "Tuzla"),
        VaktijaLocation(id: 95, name: "Visoko"),
        VaktijaLocation(id: 100, name: "Zenica"),
        VaktijaLocation(id: 102, name: "Živinice")
    ]
}
