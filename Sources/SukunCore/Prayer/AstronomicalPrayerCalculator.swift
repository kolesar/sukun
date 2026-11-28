import Foundation

/// Zero-dependency astronomical prayer time calculator based on Jean Meeus's solar algorithms.
/// Serves both as the standalone offline engine and as an automatic fallback when network APIs are unavailable.
public enum AstronomicalPrayerCalculator {
    public static func calculate(
        for date: Date,
        latitude: Double,
        longitude: Double,
        locationLabel: String,
        method: PrayerCalculationMethod,
        asrSchool: AsrJuristicSchool,
        highLatitudeRule: HighLatitudeRule,
        timeZone: TimeZone = .current
    ) -> RawDailyPrayerTimes {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let comps = calendar.dateComponents([.year, .month, .day], from: date)
        let year = comps.year ?? 2026
        let month = comps.month ?? 1
        let day = comps.day ?? 1

        let dateKey = DailyErgonomicStats.makeDateKey(for: date, calendar: calendar)
        // Evaluate timezone offset at local solar noon so DST transition days use the active daytime offset.
        var noonComps = DateComponents()
        noonComps.year = year
        noonComps.month = month
        noonComps.day = day
        noonComps.hour = 12
        noonComps.minute = 0
        noonComps.second = 0
        let referenceNoon = calendar.date(from: noonComps) ?? date
        let tzOffsetHours = Double(timeZone.secondsFromGMT(for: referenceNoon)) / 3600.0
        let startOfDay = calendar.startOfDay(for: referenceNoon)

        let jd = julianDay(year: year, month: month, day: day)
        let d = jd - 2451545.0

        // Solar coordinates (low-precision Meeus equations accurate within ~1 minute)
        let g = degreesToRadians(normalizeAngle(357.529 + 0.98560028 * d))
        let q = normalizeAngle(280.459 + 0.98564736 * d)
        let l = degreesToRadians(normalizeAngle(q + 1.915 * sin(g) + 0.020 * sin(2.0 * g)))

        let e = degreesToRadians(23.439 - 0.00000036 * d)
        let decl = asin(sin(e) * sin(l))
        let raHours = radiansToDegrees(atan2(cos(e) * sin(l), cos(l))) / 15.0
        let normalizedRA = normalizeHours(raHours)

        // Normalize equation of time into [-12, +12] hours to avoid ±24h wraparound near the vernal equinox.
        var eqOfTime = (q / 15.0) - normalizedRA
        if eqOfTime > 12.0 {
            eqOfTime -= 24.0
        } else if eqOfTime < -12.0 {
            eqOfTime += 24.0
        }

        // Solar transit (Dhuhr) in local clock hours
        let dhuhrHours = 12.0 + tzOffsetHours - (longitude / 15.0) - eqOfTime

        let sunriseAngle = 0.8333
        let sunriseDelta = hourAngleHours(latitude: latitude, declination: decl, angleBelowHorizon: sunriseAngle) ?? 6.0
        let sunriseHours = dhuhrHours - sunriseDelta
        let sunsetHours = dhuhrHours + sunriseDelta

        // Asr time (shadow length = shadowFactor + tan(|lat - decl|))
        let latRad = degreesToRadians(latitude)
        let asrTargetAngle = radiansToDegrees(atan(1.0 / (asrSchool.shadowFactor + tan(abs(latRad - decl)))))
        let asrDelta = hourAngleHours(latitude: latitude, declination: decl, altitudeAngle: asrTargetAngle) ?? 3.5
        let asrHours = dhuhrHours + asrDelta

        // Fajr & Isha with high-latitude fallback
        let nightDuration = (sunriseHours + 24.0) - sunsetHours

        var fajrHours: Double
        if let fajrDelta = hourAngleHours(latitude: latitude, declination: decl, angleBelowHorizon: method.fajrAngle),
           abs(latitude) < 48.5 || (dhuhrHours - fajrDelta) < sunriseHours {
            fajrHours = dhuhrHours - fajrDelta
            if abs(latitude) >= 48.5 {
                let portion = highLatitudeNightPortion(angle: method.fajrAngle, rule: highLatitudeRule) * nightDuration
                let minAllowed = sunriseHours - portion
                if fajrHours < minAllowed {
                    fajrHours = minAllowed
                }
            }
        } else {
            let portion = highLatitudeNightPortion(angle: method.fajrAngle, rule: highLatitudeRule) * nightDuration
            fajrHours = sunriseHours - portion
        }

        var ishaHours: Double
        if let fixedMinutes = method.ishaFixedMinutesAfterMaghrib {
            ishaHours = sunsetHours + Double(fixedMinutes) / 60.0
        } else {
            let ishaAngle = method.ishaAngle ?? 17.0
            if let ishaDelta = hourAngleHours(latitude: latitude, declination: decl, angleBelowHorizon: ishaAngle),
               abs(latitude) < 48.5 || (dhuhrHours + ishaDelta) > sunsetHours {
                ishaHours = dhuhrHours + ishaDelta
                if abs(latitude) >= 48.5 {
                    let portion = highLatitudeNightPortion(angle: ishaAngle, rule: highLatitudeRule) * nightDuration
                    let maxAllowed = sunsetHours + portion
                    if ishaHours > maxAllowed {
                        ishaHours = maxAllowed
                    }
                }
            } else {
                let portion = highLatitudeNightPortion(angle: ishaAngle, rule: highLatitudeRule) * nightDuration
                ishaHours = sunsetHours + portion
            }
        }

        // Slight safety margin matching Diyanet/Takvim convention (+1 min Dhuhr/Maghrib)
        let dhuhrAdjusted = dhuhrHours + (1.0 / 60.0)
        let maghribAdjusted = sunsetHours + (1.0 / 60.0)

        return RawDailyPrayerTimes(
            dateKey: dateKey,
            locationLabel: locationLabel,
            source: .offlineAstronomical,
            fajr: dateFromHours(fajrHours, startOfDay: startOfDay, referenceNoon: referenceNoon, calendar: calendar),
            sunrise: dateFromHours(sunriseHours, startOfDay: startOfDay, referenceNoon: referenceNoon, calendar: calendar),
            dhuhr: dateFromHours(dhuhrAdjusted, startOfDay: startOfDay, referenceNoon: referenceNoon, calendar: calendar),
            asr: dateFromHours(asrHours, startOfDay: startOfDay, referenceNoon: referenceNoon, calendar: calendar),
            maghrib: dateFromHours(maghribAdjusted, startOfDay: startOfDay, referenceNoon: referenceNoon, calendar: calendar),
            isha: dateFromHours(ishaHours, startOfDay: startOfDay, referenceNoon: referenceNoon, calendar: calendar)
        )
    }

    // MARK: - Solar Geometry Helpers

    private static func julianDay(year: Int, month: Int, day: Int) -> Double {
        var y = year
        var m = month
        if m <= 2 {
            y -= 1
            m += 12
        }
        let a = floor(Double(y) / 100.0)
        let b = 2.0 - a + floor(a / 4.0)
        return floor(365.25 * Double(y + 4716))
            + floor(30.6001 * Double(m + 1))
            + Double(day) + b - 1524.5
    }

    private static func hourAngleHours(
        latitude: Double,
        declination: Double,
        angleBelowHorizon: Double
    ) -> Double? {
        hourAngleHours(latitude: latitude, declination: declination, altitudeAngle: -angleBelowHorizon)
    }

    private static func hourAngleHours(
        latitude: Double,
        declination: Double,
        altitudeAngle: Double
    ) -> Double? {
        let latRad = degreesToRadians(latitude)
        let altRad = degreesToRadians(altitudeAngle)
        let numerator = sin(altRad) - sin(latRad) * sin(declination)
        let denominator = cos(latRad) * cos(declination)
        guard abs(denominator) > 1e-9 else { return nil }
        let cosH = numerator / denominator
        guard cosH >= -1.0 && cosH <= 1.0 else { return nil }
        return radiansToDegrees(acos(cosH)) / 15.0
    }

    private static func highLatitudeNightPortion(angle: Double, rule: HighLatitudeRule) -> Double {
        switch rule {
        case .twilightAngle:
            return angle / 60.0
        case .middleOfTheNight:
            return 0.5
        case .seventhOfTheNight:
            return 1.0 / 7.0
        }
    }

    private static func dateFromHours(
        _ hours: Double,
        startOfDay: Date,
        referenceNoon: Date,
        calendar: Calendar
    ) -> Date {
        let totalMinutes = Int((hours * 60.0).rounded())
        let dayOffset = Int(floor(Double(totalMinutes) / 1440.0))
        let minuteOfDay = ((totalMinutes % 1440) + 1440) % 1440
        let hour = minuteOfDay / 60
        let minute = minuteOfDay % 60

        let targetDay = dayOffset == 0
            ? startOfDay
            : (calendar.date(byAdding: .day, value: dayOffset, to: startOfDay) ?? startOfDay.addingTimeInterval(TimeInterval(dayOffset * 86400)))

        if let wallClockDate = calendar.date(bySettingHour: hour, minute: minute, second: 0, of: targetDay) {
            return wallClockDate
        }
        return referenceNoon.addingTimeInterval(TimeInterval((totalMinutes - 720) * 60))
    }

    private static func degreesToRadians(_ deg: Double) -> Double {
        deg * .pi / 180.0
    }

    private static func radiansToDegrees(_ rad: Double) -> Double {
        rad * 180.0 / .pi
    }

    private static func normalizeAngle(_ angle: Double) -> Double {
        var a = angle.truncatingRemainder(dividingBy: 360.0)
        if a < 0 { a += 360.0 }
        return a
    }

    private static func normalizeHours(_ hours: Double) -> Double {
        var h = hours.truncatingRemainder(dividingBy: 24.0)
        if h < 0 { h += 24.0 }
        return h
    }
}
