import Foundation
import SukunCore
import Testing

@Suite("CitySearch Diacritic & Alias Normalization")
struct CitySearchTests {
    @Test("Normalizes Bosnian, German, Polish, Nordic, and Turkish diacritics cleanly")
    func diacriticAndNonDecomposingLatinFolding() {
        #expect(CitySearch.normalize("Široki Brijeg") == "siroki brijeg")
        #expect(CitySearch.normalize("Žepče") == "zepce")
        #expect(CitySearch.normalize("Čelić") == "celic")
        #expect(CitySearch.normalize("Đakovo") == "dakovo")
        #expect(CitySearch.normalize("Goražde") == "gorazde")
        #expect(CitySearch.normalize("Tešanj") == "tesanj")
        #expect(CitySearch.normalize("München") == "munchen")
        #expect(CitySearch.normalize("Zürich") == "zurich")
        #expect(CitySearch.normalize("Łódź") == "lodz")
        #expect(CitySearch.normalize("Malmö") == "malmo")
        #expect(CitySearch.normalize("København") == "kobenhavn")
        #expect(CitySearch.normalize("Gießen") == "giessen")
        #expect(CitySearch.normalize("İstanbul") == "istanbul")
    }

    @Test("Compact normalization bridges spaced and compound city names")
    func compactMatchingBridgesSpaces() {
        #expect(CitySearch.compact("Tomislav-Grad") == "tomislavgrad")
        #expect(CitySearch.compact("Tomislav Grad") == "tomislavgrad")
        #expect(CitySearch.compact("Tomislavgrad") == "tomislavgrad")
        #expect(CitySearch.compact("Siroki-Brijeg") == "sirokibrijeg")
        #expect(CitySearch.cacheToken("Široki Brijeg") == "siroki-brijeg")
        #expect(CitySearch.cacheToken("München") == "munchen")
    }

    @Test("BiH diacritic-free queries match exact Vaktija.ba cities")
    func vaktijaBASearchFindsDiacriticCities() {
        let all = VaktijaBAProvider.fallbackLocations

        let siroki = VaktijaBAProvider.searchLocations(all, query: "Siroki Brijeg")
        #expect(siroki.first?.name == "Široki Brijeg")

        let zepce = VaktijaBAProvider.searchLocations(all, query: "zepce")
        #expect(zepce.first?.name == "Žepče")

        let bihac = VaktijaBAProvider.searchLocations(all, query: "Bihac")
        #expect(bihac.first?.name == "Bihać")

        let tesanj = VaktijaBAProvider.searchLocations(all, query: "tesanj")
        #expect(tesanj.first?.name == "Tešanj")

        let celic = VaktijaBAProvider.searchLocations(all, query: "Celic")
        #expect(celic.first?.name == "Čelić")

        let tomislav = VaktijaBAProvider.searchLocations(all, query: "Tomislavgrad")
        #expect(tomislav.first?.name == "Tomislav-Grad")
    }

    @Test("European city aliases match Bosnian, English, and local spellings")
    func europeanAliasSearch() {
        let eu = PrayerTimesService.fallbackEuropeanLocations

        let bec = PrayerTimesService.searchVaktijaEULocations(eu, query: "Beč")
        #expect(bec.first?.slug == "wien")

        let vienna = PrayerTimesService.searchVaktijaEULocations(eu, query: "Vienna")
        #expect(vienna.first?.slug == "wien")

        let munich = PrayerTimesService.searchVaktijaEULocations(eu, query: "Minhen")
        #expect(munich.first?.slug == "muenchen")

        let zurich = PrayerTimesService.searchVaktijaEULocations(eu, query: "Zurich")
        #expect(zurich.first?.slug == "zuerich")

        let cologne = PrayerTimesService.searchVaktijaEULocations(eu, query: "Cologne")
        #expect(cologne.first?.slug == "koeln")
    }

    @Test("Exact prefix matches outrank substring matches")
    func searchRankingOrder() throws {
        let exact = try #require(CitySearch.score(name: "Bihać", normalizedQuery: "bihac"))
        let prefix = try #require(CitySearch.score(name: "Bihać Centar", normalizedQuery: "bihac"))
        let contains = try #require(CitySearch.score(name: "Novi Bihać", normalizedQuery: "bihac"))
        #expect(exact < prefix)
        #expect(prefix < contains)
    }
}
