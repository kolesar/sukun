import Foundation
import SukunCore
import Testing

@Suite("Vaktija.ba 118-City Catalog & Cache Integrity")
struct VaktijaAndCacheIntegrityTests {
    @Test("Vaktija.ba fallback catalog contains all 118 verified cities with monotonic IDs 0..117")
    func vaktija118CityIntegrity() {
        let cities = VaktijaBAProvider.fallbackLocations
        #expect(cities.count == 118)

        for (index, city) in cities.enumerated() {
            #expect(city.id == index)
            #expect(!city.name.isEmpty)
        }

        // Key reference indexes from live api.vaktija.ba/vaktija/v1/lokacije
        #expect(cities[0].name == "Banovići")
        #expect(cities[1].name == "Banja Luka")
        #expect(cities[2].name == "Bihać")
        #expect(cities[22].name == "Čelić")
        #expect(cities[77].name == "Sarajevo")
        #expect(cities[86].name == "Široki Brijeg")
        #expect(cities[88].name == "Tešanj")
        #expect(cities[93].name == "Tuzla")
        #expect(cities[102].name == "Zenica")
        #expect(cities[117].name == "Tutin")
    }

    @Test("BiHLocationCatalog supplies valid offline coordinates for every single Vaktija.ba city")
    func bihCoordinatesCoverAll118Cities() {
        for city in VaktijaBAProvider.fallbackLocations {
            let coords = BiHLocationCatalog.coordinates(for: city.name)
            #expect(coords != nil, "Missing offline BiH coordinates for \(city.name)")
            if let coords {
                // Bosnia & Herzegovina + Sandžak + Diaspora bounding box
                #expect(coords.latitude > 41.5 && coords.latitude < 46.0)
                #expect(coords.longitude > 15.0 && coords.longitude < 21.5)
            }
        }
    }

    @Test("Canonical lookup self-heals legacy shifted Vaktija.ba IDs (e.g. Bihać=1 -> 2, Tešanj=83 -> 88)")
    func canonicalSelfHealingRepairsShiftedIDs() {
        #expect(VaktijaBAProvider.canonicalLocationID(1, name: "Bihać") == 2)
        #expect(VaktijaBAProvider.canonicalLocationID(83, name: "Tešanj") == 88)
        #expect(VaktijaBAProvider.canonicalLocationID(77, name: "Sarajevo") == 77)
        #expect(VaktijaBAProvider.canonicalLocationID(999, name: "Široki Brijeg") == 86)

        var legacyPrefs = PrayerPreferences()
        legacyPrefs.source = .vaktijaBA
        legacyPrefs.vaktijaLocationID = 83
        legacyPrefs.vaktijaLocationName = "Tešanj"

        let repaired = legacyPrefs.repairedVaktijaSelection()
        #expect(repaired.vaktijaLocationID == 88)
        #expect(repaired.vaktijaLocationName == "Tešanj")
        #expect(repaired.latitude > 44.5 && repaired.latitude < 44.7)
        #expect(repaired.longitude > 17.9 && repaired.longitude < 18.1)
    }

    @Test("PrayerPreferences.acceptsCached rejects mismatched city, provider, or date payloads")
    func cacheIntegrityRejectsPoisonedEntries() {
        var prefs = PrayerPreferences()
        prefs.source = .vaktijaBA
        prefs.vaktijaLocationID = 88
        prefs.vaktijaLocationName = "Tešanj"
        prefs.cityName = "Tešanj"

        let now = Date()
        let validEntry = RawDailyPrayerTimes(
            dateKey: "2026-11-30",
            locationLabel: "Tešanj",
            source: .vaktijaBA,
            fajr: now, sunrise: now, dhuhr: now, asr: now, maghrib: now, isha: now
        )
        let wrongCity = RawDailyPrayerTimes(
            dateKey: "2026-11-30",
            locationLabel: "Sarajevo",
            source: .vaktijaBA,
            fajr: now, sunrise: now, dhuhr: now, asr: now, maghrib: now, isha: now
        )
        let wrongSource = RawDailyPrayerTimes(
            dateKey: "2026-11-30",
            locationLabel: "Tešanj",
            source: .alAdhan,
            fajr: now, sunrise: now, dhuhr: now, asr: now, maghrib: now, isha: now
        )
        let wrongDate = RawDailyPrayerTimes(
            dateKey: "2026-11-29",
            locationLabel: "Tešanj",
            source: .vaktijaBA,
            fajr: now, sunrise: now, dhuhr: now, asr: now, maghrib: now, isha: now
        )

        #expect(prefs.acceptsCached(validEntry, dateKey: "2026-11-30") == true)
        #expect(prefs.acceptsCached(wrongCity, dateKey: "2026-11-30") == false)
        #expect(prefs.acceptsCached(wrongSource, dateKey: "2026-11-30") == false)
        #expect(prefs.acceptsCached(wrongDate, dateKey: "2026-11-30") == false)
    }

    @Test("Cache keys are distinct across cities sharing a legacy numeric ID")
    func cacheKeysIncludeCityToken() {
        var prefsA = PrayerPreferences()
        prefsA.source = .vaktijaBA
        prefsA.vaktijaLocationID = 83
        prefsA.vaktijaLocationName = "Tešanj"

        var prefsB = PrayerPreferences()
        prefsB.source = .vaktijaBA
        prefsB.vaktijaLocationID = 83
        prefsB.vaktijaLocationName = "Srebrenik"

        #expect(prefsA.cacheKey(forDateKey: "2026-11-30") != prefsB.cacheKey(forDateKey: "2026-11-30"))
    }
}
