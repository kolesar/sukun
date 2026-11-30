import Foundation
import SukunCore
import Testing

@Suite("Prayer First & Dhikr")
struct PrayerAndDhikrTests {
    private let sarajevoTZ = TimeZone(identifier: "Europe/Sarajevo") ?? TimeZone(secondsFromGMT: 3600)!

    private func makeSarajevoDate(year: Int, month: Int, day: Int, hour: Int = 12, minute: Int = 0) -> Date {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = sarajevoTZ
        let comps = DateComponents(year: year, month: month, day: day, hour: hour, minute: minute, second: 0)
        return cal.date(from: comps)!
    }

    private func makeRawSchedule(
        year: Int,
        month: Int,
        day: Int,
        fajr: (Int, Int),
        sunrise: (Int, Int),
        dhuhr: (Int, Int),
        asr: (Int, Int),
        maghrib: (Int, Int),
        isha: (Int, Int)
    ) -> RawDailyPrayerTimes {
        let base = makeSarajevoDate(year: year, month: month, day: day)
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = sarajevoTZ
        let dateKey = DailyErgonomicStats.makeDateKey(for: base, calendar: cal)
        return RawDailyPrayerTimes(
            dateKey: dateKey,
            locationLabel: "Sarajevo",
            source: .vaktijaBA,
            fajr: makeSarajevoDate(year: year, month: month, day: day, hour: fajr.0, minute: fajr.1),
            sunrise: makeSarajevoDate(year: year, month: month, day: day, hour: sunrise.0, minute: sunrise.1),
            dhuhr: makeSarajevoDate(year: year, month: month, day: day, hour: dhuhr.0, minute: dhuhr.1),
            asr: makeSarajevoDate(year: year, month: month, day: day, hour: asr.0, minute: asr.1),
            maghrib: makeSarajevoDate(year: year, month: month, day: day, hour: maghrib.0, minute: maghrib.1),
            isha: makeSarajevoDate(year: year, month: month, day: day, hour: isha.0, minute: isha.1)
        )
    }

    @Test("Astronomical calculator produces chronological times, handles vernal equinox & DST spring-forward, and later Hanafi Asr")
    func astronomicalCalculatorSanity() {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = sarajevoTZ

        let summerDay = makeSarajevoDate(year: 2026, month: 6, day: 21)
        let standard = AstronomicalPrayerCalculator.calculate(
            for: summerDay,
            latitude: 43.8563,
            longitude: 18.4131,
            locationLabel: "Sarajevo",
            method: .turkeyDiyanet,
            asrSchool: .standard,
            highLatitudeRule: .twilightAngle,
            timeZone: sarajevoTZ
        )
        let hanafi = AstronomicalPrayerCalculator.calculate(
            for: summerDay,
            latitude: 43.8563,
            longitude: 18.4131,
            locationLabel: "Sarajevo",
            method: .turkeyDiyanet,
            asrSchool: .hanafi,
            highLatitudeRule: .twilightAngle,
            timeZone: sarajevoTZ
        )

        #expect(standard.fajr < standard.sunrise)
        #expect(standard.sunrise < standard.dhuhr)
        #expect(standard.dhuhr < standard.asr)
        #expect(standard.asr < standard.maghrib)
        #expect(standard.maghrib < standard.isha)
        #expect(hanafi.asr > standard.asr)

        // Vernal equinox (March 20, 2026) — guards against +/-24h equation-of-time wraparound
        let equinoxDay = makeSarajevoDate(year: 2026, month: 3, day: 20)
        let equinox = AstronomicalPrayerCalculator.calculate(
            for: equinoxDay,
            latitude: 43.8563,
            longitude: 18.4131,
            locationLabel: "Sarajevo",
            method: .muslimWorldLeague,
            asrSchool: .standard,
            highLatitudeRule: .twilightAngle,
            timeZone: sarajevoTZ
        )
        #expect(equinox.fajr < equinox.sunrise)
        #expect(equinox.sunrise < equinox.dhuhr)
        #expect(equinox.dhuhr < equinox.asr)
        #expect(equinox.asr < equinox.maghrib)
        #expect(equinox.maghrib < equinox.isha)
        let dhuhrHour = cal.component(.hour, from: equinox.dhuhr)
        #expect(dhuhrHour == 11 || dhuhrHour == 12)

        // DST spring-forward Sunday (March 29, 2026 in Europe/Sarajevo) — Dhuhr should be ~12:51 CEST, not ~11:51
        let dstDay = makeSarajevoDate(year: 2026, month: 3, day: 29, hour: 0, minute: 30)
        let dstSchedule = AstronomicalPrayerCalculator.calculate(
            for: dstDay,
            latitude: 43.8563,
            longitude: 18.4131,
            locationLabel: "Sarajevo",
            method: .muslimWorldLeague,
            asrSchool: .standard,
            highLatitudeRule: .twilightAngle,
            timeZone: sarajevoTZ
        )
        #expect(cal.component(.hour, from: dstSchedule.dhuhr) == 12)
        #expect(cal.component(.minute, from: dstSchedule.dhuhr) >= 40)

        // Verify high-latitude summer fallback (Stockholm 59.33°N) produces valid ordered times even when Isha crosses midnight
        let stockholmTZ = TimeZone(identifier: "Europe/Stockholm") ?? sarajevoTZ
        let stockholm = AstronomicalPrayerCalculator.calculate(
            for: summerDay,
            latitude: 59.3293,
            longitude: 18.0686,
            locationLabel: "Stockholm",
            method: .muslimWorldLeague,
            asrSchool: .standard,
            highLatitudeRule: .middleOfTheNight,
            timeZone: stockholmTZ
        )
        #expect(stockholm.fajr < stockholm.sunrise)
        #expect(stockholm.sunrise < stockholm.dhuhr)
        #expect(stockholm.dhuhr < stockholm.asr)
        #expect(stockholm.asr < stockholm.maghrib)
        #expect(stockholm.maghrib < stockholm.isha)
    }

    @Test("Vaktija.ba, AlAdhan, and Open-Meteo JSON payloads decode cleanly including post-midnight Isha")
    func prayerAPIDecoders() throws {
        let locationsJSON = #"["Banja Luka","Bihać","Sarajevo"]"#.data(using: .utf8)!
        let locations = try PrayerTimesService.decodeVaktijaLocations(from: locationsJSON)
        #expect(locations.count == 3)
        #expect(locations[2] == VaktijaLocation(id: 2, name: "Sarajevo"))

        let dayJSON = """
        {
          "lokacija": "Sarajevo",
          "vakat": ["3:38", "5:35", "12:53", "16:48", "20:08", "21:50"]
        }
        """.data(using: .utf8)!
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = sarajevoTZ
        let targetDate = makeSarajevoDate(year: 2026, month: 6, day: 15)
        let vaktijaDay = try PrayerTimesService.decodeVaktijaDay(
            from: dayJSON,
            for: targetDate,
            fallbackLocation: "Sarajevo",
            calendar: cal
        )
        #expect(vaktijaDay.locationLabel == "Sarajevo")
        #expect(cal.component(.hour, from: vaktijaDay.fajr) == 3)
        #expect(cal.component(.minute, from: vaktijaDay.fajr) == 38)
        #expect(cal.component(.hour, from: vaktijaDay.dhuhr) == 12)
        #expect(cal.component(.minute, from: vaktijaDay.dhuhr) == 53)

        let monthJSON = """
        {
          "lokacija": "Mostar",
          "dan": [
            { "vakat": ["4:50", "6:20", "11:45", "14:25", "16:40", "18:05"] }
          ]
        }
        """.data(using: .utf8)!
        let vaktijaMonth = try PrayerTimesService.decodeVaktijaMonth(
            from: monthJSON,
            year: 2026,
            month: 11,
            fallbackLocation: "Mostar",
            calendar: cal
        )
        #expect(vaktijaMonth.count == 1)
        #expect(vaktijaMonth[0].dateKey == "2026-11-01")
        #expect(vaktijaMonth[0].locationLabel == "Mostar")

        let alAdhanJSON = """
        {
          "data": [
            {
              "timings": {
                "Fajr": "04:55 (CET)",
                "Sunrise": "06:32 (CET)",
                "Dhuhr": "11:42 (CET)",
                "Asr": "14:22 (CET)",
                "Maghrib": "16:38 (CET)",
                "Isha": "18:04 (CET)"
              },
              "date": { "gregorian": { "date": "27-11-2026" } },
              "meta": { "timezone": "Europe/Vienna" }
            }
          ]
        }
        """.data(using: .utf8)!
        let alAdhanMonth = try PrayerTimesService.decodeAlAdhanMonth(
            from: alAdhanJSON,
            locationLabel: "Vienna",
            fallbackCalendar: cal
        )
        #expect(alAdhanMonth.count == 1)
        #expect(alAdhanMonth[0].dateKey == "2026-11-27")
        #expect(alAdhanMonth[0].locationLabel == "Vienna")

        // Post-midnight Isha normalization (e.g. northern summer 00:25 Isha after 22:15 Maghrib)
        let postMidnightAlAdhan = """
        {
          "data": [
            {
              "timings": {
                "Fajr": "02:10 (CEST)",
                "Sunrise": "04:05 (CEST)",
                "Dhuhr": "13:15 (CEST)",
                "Asr": "17:45 (CEST)",
                "Maghrib": "22:15 (CEST)",
                "Isha": "00:25 (CEST)"
              },
              "date": { "gregorian": { "date": "21-06-2026" } },
              "meta": { "timezone": "Europe/Stockholm" }
            }
          ]
        }
        """.data(using: .utf8)!
        let nordicDay = try PrayerTimesService.decodeAlAdhanMonth(
            from: postMidnightAlAdhan,
            locationLabel: "Stockholm",
            fallbackCalendar: cal
        )
        #expect(nordicDay.count == 1)
        #expect(nordicDay[0].isha > nordicDay[0].maghrib)

        let openMeteoJSON = """
        {
          "results": [
            {
              "id": 2761369,
              "name": "Vienna",
              "country": "Austria",
              "latitude": 48.20849,
              "longitude": 16.37208,
              "timezone": "Europe/Vienna"
            }
          ]
        }
        """.data(using: .utf8)!
        let cities = try PrayerTimesService.decodeOpenMeteoCities(from: openMeteoJSON)
        #expect(cities.count == 1)
        #expect(cities[0].name == "Vienna")
        #expect(cities[0].timeZoneIdentifier == "Europe/Vienna")

        let vaktijaEULocationsJSON = """
        {
          "status": "success",
          "data": [
            {
              "id": 288,
              "name": "Wien",
              "slug": "wien",
              "latitude": 48.2082,
              "longitude": 16.3738,
              "country": { "id": 9, "name": "austria", "slug": "austria", "code": "AT" }
            },
            {
              "id": 5,
              "name": "München",
              "slug": "muenchen",
              "latitude": 48.1351,
              "longitude": 11.5820,
              "country": { "id": 1, "name": "germany", "slug": "germany", "code": "DE" }
            }
          ]
        }
        """.data(using: .utf8)!
        let euLocations = try PrayerTimesService.decodeVaktijaEULocations(from: vaktijaEULocationsJSON)
        #expect(euLocations.count == 2)
        let viennaMatches = PrayerTimesService.searchVaktijaEULocations(euLocations, query: "Vienna")
        #expect(viennaMatches.first?.slug == "wien")
        let munichMatches = PrayerTimesService.searchVaktijaEULocations(euLocations, query: "Munich", countryCode: "DE")
        #expect(munichMatches.first?.slug == "muenchen")

        let vaktijaEUHTML = """
        <html><head></head><body>
        <script id="__NEXT_DATA__" type="application/json">
        {
          "props": {
            "pageProps": {
              "locationRes": { "id": 288, "name": "Wien", "slug": "wien", "timezone": "Europe/Vienna" },
              "monthStart": "2026-11-01",
              "monthDays": [
                { "day": 27, "fajr": "05:27:00", "sunrise": "07:12:00", "dhuhr": "11:47:00", "asr": "13:50:00", "maghrib": "16:13:00", "isha": "17:45:00" }
              ],
              "todayDay": 27
            }
          }
        }
        </script>
        </body></html>
        """.data(using: .utf8)!
        let euPage = try PrayerTimesService.decodeVaktijaEUPageHTML(
            from: vaktijaEUHTML,
            fallbackLocation: "Wien",
            fallbackCalendar: cal
        )
        #expect(euPage.resolvedTimeZoneIdentifier == "Europe/Vienna")
        #expect(euPage.entries.count == 1)
        #expect(euPage.entries[0].source == .vaktijaEU)
        #expect(euPage.entries[0].dateKey == "2026-11-27")
        #expect(euPage.entries[0].locationLabel == "Wien")

        let vaktijaEUYearJSON = """
        {
          "status": "success",
          "data": {
            "id": 7,
            "name": "Ulm",
            "timezone": "Europe/Berlin",
            "months": {
              "11": {
                "days": {
                  "27": { "day": 27, "month": 11, "fajr": "05:45:00", "sunrise": "07:30:00", "dhuhr": "12:08:00", "asr": "14:12:00", "maghrib": "16:34:00", "isha": "18:04:00" }
                }
              }
            }
          }
        }
        """.data(using: .utf8)!
        let euYear = try PrayerTimesService.decodeVaktijaEUV4Year(
            from: vaktijaEUYearJSON,
            referenceYear: 2026,
            fallbackLocation: "Ulm",
            fallbackCalendar: cal
        )
        #expect(euYear.count == 1)
        #expect(euYear[0].locationLabel == "Ulm")
        #expect(euYear[0].dateKey == "2026-11-27")
    }

    @Test("Custom seasonal Dhuhr, sunrise-relative Fajr, and negative offsetMinutes resolve accurately")
    @MainActor
    func customPrayerRuleResolution() {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = sarajevoTZ
        let engine = PrayerScheduleEngine(calendar: cal)

        var prefs = PrayerPreferences()
        prefs.isEnabled = true
        prefs.source = .vaktijaBA
        prefs.applyPreset(.bosnianJamaat) // Dhuhr: 13:30 summer / 12:30 winter; Fajr: -30m before sunrise

        // 1. Summer day (DST active): official Dhuhr 12:48 -> 13:30, Sunrise 05:05 -> Fajr 04:35
        let summerRaw = makeRawSchedule(
            year: 2026, month: 7, day: 15,
            fajr: (2, 55), sunrise: (5, 5), dhuhr: (12, 48), asr: (16, 45), maghrib: (20, 28), isha: (22, 18)
        )
        let summerResolved = engine.resolveDailySchedule(raw: summerRaw, preferences: prefs)
        let summerDhuhr = summerResolved.entry(for: .dhuhr)!
        #expect(summerDhuhr.isDaylightSavingTime == true)
        #expect(summerDhuhr.wasClampedToValidWindow == false)
        #expect(cal.component(.hour, from: summerDhuhr.effectiveTime) == 13)
        #expect(cal.component(.minute, from: summerDhuhr.effectiveTime) == 30)

        let summerFajr = summerResolved.entry(for: .fajr)!
        #expect(summerFajr.wasClampedToValidWindow == false)
        #expect(cal.component(.hour, from: summerFajr.effectiveTime) == 4)
        #expect(cal.component(.minute, from: summerFajr.effectiveTime) == 35)

        // 2. Winter day (DST inactive): official Dhuhr 11:36 -> 12:30
        let winterRaw = makeRawSchedule(
            year: 2026, month: 11, day: 27,
            fajr: (5, 10), sunrise: (6, 52), dhuhr: (11, 36), asr: (14, 15), maghrib: (16, 22), isha: (17, 55)
        )
        let winterResolved = engine.resolveDailySchedule(raw: winterRaw, preferences: prefs)
        let winterDhuhr = winterResolved.entry(for: .dhuhr)!
        #expect(winterDhuhr.isDaylightSavingTime == false)
        #expect(cal.component(.hour, from: winterDhuhr.effectiveTime) == 12)
        #expect(cal.component(.minute, from: winterDhuhr.effectiveTime) == 30)

        // 3. Safety clamping when user sets custom winter Dhuhr to 12:00, but official Takvim Dhuhr is 12:06
        var earlyPrefs = prefs
        earlyPrefs.setCustomRule(
            PrayerCustomRule(mode: .seasonalFixed, summerHour: 13, summerMinute: 0, winterHour: 12, winterMinute: 0, clampToEarliestValid: true),
            for: .dhuhr
        )
        let lateJanRaw = makeRawSchedule(
            year: 2026, month: 1, day: 28,
            fajr: (5, 34), sunrise: (7, 8), dhuhr: (12, 6), asr: (14, 42), maghrib: (16, 56), isha: (18, 25)
        )
        let clampedResolved = engine.resolveDailySchedule(raw: lateJanRaw, preferences: earlyPrefs)
        let clampedDhuhr = clampedResolved.entry(for: .dhuhr)!
        #expect(clampedDhuhr.wasClampedToValidWindow == true)
        #expect(clampedDhuhr.effectiveTime == clampedDhuhr.officialStart)

        // 4. Explicit negative offsetMinutes is respected (not silently clamped back to 0)
        var negOffsetPrefs = prefs
        negOffsetPrefs.setCustomRule(
            PrayerCustomRule(mode: .offsetMinutes, offsetMinutes: -5, clampToEarliestValid: true),
            for: .maghrib
        )
        let negResolved = engine.resolveDailySchedule(raw: winterRaw, preferences: negOffsetPrefs)
        let maghrib = negResolved.entry(for: .maghrib)!
        #expect(cal.component(.hour, from: maghrib.effectiveTime) == 16)
        #expect(cal.component(.minute, from: maghrib.effectiveTime) == 17)
    }

    @Test("Smart prayer alerts wait for typing pause, quiet down in meetings, and escalate urgently before window ends")
    @MainActor
    func smartAdaptivePrayerNotifications() {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = sarajevoTZ
        let engine = PrayerScheduleEngine(calendar: cal)

        var prefs = PrayerPreferences()
        prefs.isEnabled = true
        prefs.prePrayerReminderMinutes = 10
        prefs.smartAdaptiveNotifications = true
        prefs.quietDuringMeetingsUntilUrgent = true
        prefs.urgentWindowEndingMinutes = 15
        prefs.deferStretchMinutesBeforePrayer = 5
        prefs.playPrayerChime = true

        let raw = makeRawSchedule(
            year: 2026, month: 11, day: 27,
            fajr: (5, 10), sunrise: (6, 52), dhuhr: (11, 36), asr: (14, 15), maghrib: (16, 22), isha: (17, 55)
        )
        let schedule = engine.resolveDailySchedule(raw: raw, preferences: prefs)

        // Active typing at 11:28 (8 min before Dhuhr) -> deferred until typing lull
        let tTyping = makeSarajevoDate(year: 2026, month: 11, day: 27, hour: 11, minute: 28)
        let typingSnap = SignalSnapshot(now: tTyping, hidIdleSeconds: 1.0)
        let deferred = engine.evaluateAlert(
            at: tTyping,
            snapshot: typingSnap,
            today: schedule,
            tomorrow: nil,
            preferences: prefs,
            waitForInputLullSeconds: 5
        )
        #expect(deferred == nil)

        // Input lull reached at 11:28:10 -> pre-prayer alert fires
        let tLull = tTyping.addingTimeInterval(10)
        let lullSnap = SignalSnapshot(now: tLull, hidIdleSeconds: 6.0)
        let preAlert = engine.evaluateAlert(
            at: tLull,
            snapshot: lullSnap,
            today: schedule,
            tomorrow: nil,
            preferences: prefs,
            waitForInputLullSeconds: 5
        )
        #expect(preAlert?.prayer == .dhuhr)
        #expect(preAlert?.alertKind == .prePrayer)
        #expect(preAlert?.shouldPlaySound == true)

        // Stretch deferral within 5 minutes before Dhuhr (11:32)
        let tImminent = makeSarajevoDate(year: 2026, month: 11, day: 27, hour: 11, minute: 32)
        #expect(engine.shouldDeferStretchForImminentPrayer(at: tImminent, today: schedule, tomorrow: nil, preferences: prefs) == true)

        // Dhuhr entered while user is on a mic call -> quiet banner, no chime
        let tDhuhr = makeSarajevoDate(year: 2026, month: 11, day: 27, hour: 11, minute: 36)
        let callSnap = SignalSnapshot(now: tDhuhr, hidIdleSeconds: 0.5, isMicrophoneActive: true)
        let quietEntered = engine.evaluateAlert(
            at: tDhuhr,
            snapshot: callSnap,
            today: schedule,
            tomorrow: nil,
            preferences: prefs
        )
        #expect(quietEntered?.prayer == .dhuhr)
        #expect(quietEntered?.alertKind == .prayerEntered)
        #expect(quietEntered?.isQuietMeetingDelivery == true)
        #expect(quietEntered?.shouldPlaySound == false)

        // 10 minutes before Asr (14:05), Dhuhr is not yet marked prayed -> urgent closing alert overrides quiet call mode
        let tUrgent = makeSarajevoDate(year: 2026, month: 11, day: 27, hour: 14, minute: 5)
        let urgentCallSnap = SignalSnapshot(now: tUrgent, hidIdleSeconds: 1.0, isMicrophoneActive: true)
        let urgentAlert = engine.evaluateAlert(
            at: tUrgent,
            snapshot: urgentCallSnap,
            today: schedule,
            tomorrow: nil,
            preferences: prefs
        )
        #expect(urgentAlert?.prayer == .dhuhr)
        #expect(urgentAlert?.alertKind == .windowClosingUrgent)
        #expect(urgentAlert?.isQuietMeetingDelivery == false)
        #expect(urgentAlert?.shouldPlaySound == true)

        // Mark Asr prayed before it arrives -> Asr alert is suppressed and stretch deferral stops
        engine.markPrayerCompleted(.asr, at: tUrgent, dateKey: schedule.dateKey)
        let tBeforeAsr = makeSarajevoDate(year: 2026, month: 11, day: 27, hour: 14, minute: 12)
        #expect(engine.shouldDeferStretchForImminentPrayer(at: tBeforeAsr, today: schedule, tomorrow: nil, preferences: prefs) == false)
    }

    @Test("Overnight Isha window (00:00 -> Fajr) and tomorrow's Fajr alerts/deferral avoid today's Fajr collision")
    @MainActor
    func overnightIshaAndTomorrowFajrHandling() {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = sarajevoTZ
        let engine = PrayerScheduleEngine(calendar: cal)

        var prefs = PrayerPreferences()
        prefs.isEnabled = true
        prefs.prePrayerReminderMinutes = 10
        prefs.urgentWindowEndingMinutes = 15
        prefs.deferStretchMinutesBeforePrayer = 10

        let yesterdayRaw = makeRawSchedule(
            year: 2026, month: 11, day: 26,
            fajr: (5, 9), sunrise: (6, 51), dhuhr: (11, 36), asr: (14, 15), maghrib: (16, 22), isha: (17, 55)
        )
        let todayRaw = makeRawSchedule(
            year: 2026, month: 11, day: 27,
            fajr: (5, 10), sunrise: (6, 52), dhuhr: (11, 36), asr: (14, 15), maghrib: (16, 22), isha: (17, 55)
        )
        let tomorrowRaw = makeRawSchedule(
            year: 2026, month: 11, day: 28,
            fajr: (0, 20), sunrise: (6, 53), dhuhr: (11, 37), asr: (14, 15), maghrib: (16, 21), isha: (17, 54)
        )

        let yesterday = engine.resolveDailySchedule(raw: yesterdayRaw, preferences: prefs)
        let today = engine.resolveDailySchedule(raw: todayRaw, preferences: prefs)
        let tomorrow = engine.resolveDailySchedule(raw: tomorrowRaw, preferences: prefs)

        // 01:30 AM before Fajr -> active prayer is overnight Isha from yesterday
        let tOvernight = makeSarajevoDate(year: 2026, month: 11, day: 27, hour: 1, minute: 30)
        let overnightSnap = engine.statusSnapshot(at: tOvernight, today: today, tomorrow: tomorrow, yesterday: yesterday)
        #expect(overnightSnap.currentWindow?.prayer == .isha)
        #expect(overnightSnap.nextPrayer?.prayer == .fajr)

        // 05:00 AM (10 min before Fajr) -> urgent closing alert fires for overnight Isha if not completed
        let tClosingIsha = makeSarajevoDate(year: 2026, month: 11, day: 27, hour: 5, minute: 0)
        let closingAlert = engine.evaluateAlert(
            at: tClosingIsha,
            snapshot: SignalSnapshot(now: tClosingIsha, hidIdleSeconds: 10),
            today: today,
            tomorrow: tomorrow,
            yesterday: yesterday,
            preferences: prefs
        )
        #expect(closingAlert?.prayer == .isha)
        #expect(closingAlert?.alertKind == .windowClosingUrgent)

        // Even when today's Fajr was completed earlier, late-night pre-prayer deferral/alert for tomorrow's Fajr still works
        engine.markPrayerCompleted(.fajr, at: makeSarajevoDate(year: 2026, month: 11, day: 27, hour: 5, minute: 30), dateKey: today.dateKey)
        let tLateNight = makeSarajevoDate(year: 2026, month: 11, day: 27, hour: 23, minute: 55)
        // Tomorrow's Fajr is at 00:20 (25 min away) -> 23:55 is >10m, let's check at 23:59 with a 00:05 Fajr
        let tomorrowEarlyFajr = engine.resolveDailySchedule(
            raw: makeRawSchedule(
                year: 2026, month: 11, day: 28,
                fajr: (0, 5), sunrise: (6, 53), dhuhr: (11, 37), asr: (14, 15), maghrib: (16, 21), isha: (17, 54)
            ),
            preferences: prefs
        )
        #expect(engine.shouldDeferStretchForImminentPrayer(at: tLateNight, today: today, tomorrow: tomorrowEarlyFajr, preferences: prefs) == true)
        let preTomorrowFajr = engine.evaluateAlert(
            at: tLateNight,
            snapshot: SignalSnapshot(now: tLateNight, hidIdleSeconds: 10),
            today: today,
            tomorrow: tomorrowEarlyFajr,
            preferences: prefs
        )
        #expect(preTomorrowFajr?.prayer == .fajr)
        #expect(preTomorrowFajr?.alertKind == .prePrayer)
    }

    @Test("DhikrLibrary rotates through all 10 items without repeating early and exposes inhale/exhale prompts")
    func dhikrLibraryCoverageAndRotation() {
        #expect(DhikrLibrary.items.count == 10)
        for item in DhikrLibrary.items {
            #expect(!item.arabic.isEmpty)
            #expect(!item.transliteration.isEmpty)
            #expect(!item.source.isEmpty)
            #expect(!(item.inhalePrompt?.isEmpty ?? true))
            #expect(!(item.exhalePrompt?.isEmpty ?? true))
            #expect(item.translation(for: .arabicOnly) == nil)
            for lang in DhikrLanguage.allCases where lang != .arabicOnly {
                let text = item.translation(for: lang)
                #expect(text != nil && !(text?.isEmpty ?? true))
            }
        }

        // Verify French typo fix ("que Toi", not "qu'Toi")
        let kaffarah = DhikrLibrary.items.first { $0.id == "subhanaka-allahumma" }
        #expect(kaffarah?.translation(for: .french)?.contains("que Toi") == true)

        // Full 10-break rotation visits every single dhikr before repeating
        var seen: [String] = []
        for _ in 0..<DhikrLibrary.items.count {
            let next = DhikrLibrary.selectDhikr(mode: .rotatePerBreak, recentIDs: seen)
            #expect(!seen.contains(next.id))
            seen.append(next.id)
        }
        #expect(Set(seen).count == DhikrLibrary.items.count)

        let cycled = DhikrLibrary.nextDhikr(after: seen[0])
        #expect(cycled.id != seen[0])
    }

    @Test("ErgonomicPreferences decodes legacy payloads without prayer key cleanly")
    func legacyPreferencesCompatibility() throws {
        let legacyJSON = #"{"isEnabled":true,"microBreakIntervalMinutes":35}"#.data(using: .utf8)!
        let decoded = try JSONDecoder().decode(ErgonomicPreferences.self, from: legacyJSON)
        #expect(decoded.isEnabled == true)
        #expect(decoded.microBreakIntervalMinutes == 35)
        #expect(decoded.prayer.isEnabled == false)
        #expect(decoded.prayer.vaktijaLocationName == "Sarajevo")

        var roundTripPrefs = decoded
        roundTripPrefs.prayer.isEnabled = true
        roundTripPrefs.prayer.applyPreset(.bosnianJamaat)
        roundTripPrefs.prayer.dhikrLanguage = .bosnian
        let reencoded = try JSONEncoder().encode(roundTripPrefs)
        let redecoded = try JSONDecoder().decode(ErgonomicPreferences.self, from: reencoded)
        #expect(redecoded.prayer == roundTripPrefs.prayer)
    }

    @Test("PrayerPreferences acts as SSOT for active location, EU time zone fallback, and config-scoped cache keys")
    func prayerPreferencesSingleSourceOfTruth() {
        var prefs = PrayerPreferences()
        prefs.source = .vaktijaBA
        prefs.vaktijaLocationID = 77
        prefs.vaktijaLocationName = "Sarajevo"
        #expect(prefs.activeLocationLabel == "Sarajevo")
        #expect(prefs.effectiveTimeZone.identifier == "Europe/Sarajevo")
        #expect(prefs.cacheKey(forDateKey: "2026-11-28") == "vaktija-77-sarajevo-2026-11-28")

        // Switching to a non-BA EU city while timeZoneIdentifier is still default Europe/Sarajevo resolves country TZ
        prefs.source = .vaktijaEU
        prefs.vaktijaEULocationID = 99
        prefs.vaktijaEULocationName = "London"
        prefs.vaktijaEUCountryCode = "GB"
        prefs.timeZoneIdentifier = "Europe/Sarajevo"
        #expect(prefs.effectiveTimeZone.identifier == "Europe/London")

        prefs.vaktijaEULocationID = 5
        prefs.vaktijaEULocationName = "München"
        prefs.vaktijaEUCountryCode = "DE"
        prefs.timeZoneIdentifier = "Europe/Berlin"
        #expect(prefs.activeLocationLabel == "München")
        #expect(prefs.effectiveTimeZone.identifier == "Europe/Berlin")
        #expect(prefs.cacheKey(forDateKey: "2026-11-28") == "vaktija-eu-5-munchen-2026-11-28")

        prefs.source = .offlineAstronomical
        prefs.cityName = "London"
        prefs.latitude = 51.5074
        prefs.longitude = -0.1278
        prefs.timeZoneIdentifier = "Europe/London"
        #expect(prefs.activeLocationLabel == "London")
        #expect(prefs.effectiveTimeZone.identifier == "Europe/London")
        let keyStandard = prefs.cacheKey(forDateKey: "2026-11-28")
        #expect(keyStandard.hasPrefix("offline-51.51--0.13-"))
        prefs.asrSchool = .hanafi
        #expect(prefs.cacheKey(forDateKey: "2026-11-28") != keyStandard)
    }
}
