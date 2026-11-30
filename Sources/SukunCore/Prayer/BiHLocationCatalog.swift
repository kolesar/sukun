import Foundation

/// Offline coordinate catalog for all 118 official `Vaktija.ba` locations (SSOT).
///
/// The Vaktija.ba API publishes only city names and numeric array indices; keeping verified
/// coordinates locally ensures the location editor displays truthful coordinates and the
/// offline astronomical fallback calculates accurate solar times for the selected BiH/Sandžak city.
public enum BiHLocationCatalog {
    public struct Coordinates: Equatable, Sendable {
        public let latitude: Double
        public let longitude: Double

        public init(latitude: Double, longitude: Double) {
            self.latitude = latitude
            self.longitude = longitude
        }
    }

    /// Resolves any Vaktija.ba city name (with or without diacritics) to its offline coordinates.
    public static func coordinates(for cityName: String) -> Coordinates? {
        let key = CitySearch.normalize(cityName)
        guard !key.isEmpty else { return nil }
        return coordinatesByNormalizedName[key]
    }

    private static let rawCoordinates: [(name: String, lat: Double, lon: Double)] = [
        ("Banovići", 44.4086, 18.5389),
        ("Banja Luka", 44.7722, 17.1910),
        ("Bihać", 44.8169, 15.8700),
        ("Bijeljina", 44.7575, 19.2144),
        ("Bileća", 42.8758, 18.4297),
        ("Bosanski Brod", 45.1333, 18.0000),
        ("Bosanska Dubica", 45.0769, 16.8097),
        ("Bosanska Gradiška", 45.1500, 17.2500),
        ("Bosansko Grahovo", 44.1744, 16.3650),
        ("Bosanska Krupa", 44.8833, 16.1500),
        ("Bosanski Novi", 45.0333, 16.3667),
        ("Bosanski Petrovac", 44.5558, 16.3658),
        ("Bosanski Šamac", 45.0667, 18.4500),
        ("Bratunac", 44.1833, 19.3333),
        ("Brčko", 44.8728, 18.8106),
        ("Breza", 44.0219, 18.2622),
        ("Bugojno", 44.0531, 17.4508),
        ("Busovača", 44.1000, 17.8833),
        ("Bužim", 45.0536, 16.0325),
        ("Cazin", 44.9667, 15.9431),
        ("Čajniče", 43.5567, 19.0722),
        ("Čapljina", 43.1194, 17.6853),
        ("Čelić", 44.7236, 18.8186),
        ("Čelinac", 44.7333, 17.3167),
        ("Čitluk", 43.2333, 17.7000),
        ("Derventa", 44.9819, 17.9089),
        ("Doboj", 44.7308, 18.0856),
        ("Donji Vakuf", 44.1436, 17.4000),
        ("Drvar", 44.3697, 16.3869),
        ("Foča", 43.5067, 18.7781),
        ("Fojnica", 43.9608, 17.8953),
        ("Gacko", 43.1681, 18.5417),
        ("Glamoč", 44.0475, 16.8506),
        ("Goražde", 43.6667, 18.9764),
        ("Gornji Vakuf", 43.9392, 17.5908),
        ("Gračanica", 44.7033, 18.3125),
        ("Gradačac", 44.8792, 18.4253),
        ("Grude", 43.3833, 17.3833),
        ("Hadžići", 43.8219, 18.2050),
        ("Han-Pijesak", 44.0667, 18.9500),
        ("Hlivno", 43.8269, 17.0075),
        ("Ilijaš", 43.9519, 18.2736),
        ("Jablanica", 43.6597, 17.7594),
        ("Jajce", 44.3394, 17.2697),
        ("Kakanj", 44.1286, 18.1144),
        ("Kalesija", 44.4500, 18.8667),
        ("Kalinovik", 43.5019, 18.4431),
        ("Kiseljak", 43.9422, 18.0767),
        ("Kladanj", 44.2233, 18.6917),
        ("Ključ", 44.5333, 16.7833),
        ("Konjic", 43.6514, 17.9600),
        ("Kotor-Varoš", 44.6167, 17.3667),
        ("Kreševo", 43.8833, 18.0500),
        ("Kupres", 43.9833, 17.3000),
        ("Laktaši", 44.9000, 17.3000),
        ("Lopare", 44.6333, 18.8500),
        ("Lukavac", 44.5397, 18.5244),
        ("Ljubinje", 42.9500, 18.0833),
        ("Ljubuški", 43.1983, 17.5453),
        ("Maglaj", 44.5497, 18.0997),
        ("Modriča", 44.9558, 18.3028),
        ("Mostar", 43.3438, 17.8078),
        ("Mrkonjić-Grad", 44.4167, 17.0833),
        ("Neum", 42.9231, 17.6167),
        ("Nevesinje", 43.2581, 18.1133),
        ("Novi Travnik", 44.1667, 17.6500),
        ("Odžak", 45.0000, 18.3333),
        ("Olovo", 44.1297, 18.5806),
        ("Orašje", 45.0333, 18.7000),
        ("Pale", 43.8167, 18.5667),
        ("Posušje", 43.4728, 17.3286),
        ("Prijedor", 44.9800, 16.7133),
        ("Prnjavor", 44.8667, 17.6500),
        ("Prozor", 43.8167, 17.6000),
        ("Rogatica", 43.8000, 19.0033),
        ("Rudo", 43.6167, 19.3667),
        ("Sanski Most", 44.7658, 16.6647),
        ("Sarajevo", 43.8563, 18.4131),
        ("Skender-Vakuf", 44.4667, 17.5500),
        ("Sokolac", 43.9333, 18.7833),
        ("Srbac", 45.1000, 17.5333),
        ("Srebrenica", 44.1042, 19.2981),
        ("Srebrenik", 44.7083, 18.4917),
        ("Stolac", 43.0842, 17.9597),
        ("Šekovići", 44.2833, 18.8500),
        ("Šipovo", 44.2833, 17.0833),
        ("Široki Brijeg", 43.3833, 17.5833),
        ("Teslić", 44.6083, 17.8611),
        ("Tešanj", 44.6103, 17.9833),
        ("Tomislav-Grad", 43.7269, 17.2250),
        ("Travnik", 44.2269, 17.6656),
        ("Trebinje", 42.7111, 18.3436),
        ("Trnovo", 43.6667, 18.4500),
        ("Tuzla", 44.5384, 18.6763),
        ("Ugljevik", 44.6833, 19.0167),
        ("Vareš", 44.1611, 18.3289),
        ("Velika Kladuša", 45.1833, 15.8000),
        ("Visoko", 44.0000, 18.1833),
        ("Višegrad", 43.7856, 19.2933),
        ("Vitez", 44.1500, 17.7833),
        ("Vlasenica", 44.1833, 18.9500),
        ("Zavidovići", 44.4481, 18.1500),
        ("Zenica", 44.2036, 17.9078),
        ("Zvornik", 44.3831, 19.1019),
        ("Žepa", 43.9535, 19.1327),
        ("Žepče", 44.4286, 18.0328),
        ("Živinice", 44.4500, 18.6500),
        ("Bijelo Polje", 43.0386, 19.7461),
        ("Gusinje", 42.5637, 19.8330),
        ("Nova Varoš", 43.4597, 19.8231),
        ("Novi Pazar", 43.1367, 20.5122),
        ("Plav", 42.5967, 19.9419),
        ("Pljevlja", 43.3572, 19.3592),
        ("Priboj", 43.5842, 19.5244),
        ("Prijepolje", 43.3867, 19.6461),
        ("Rožaje", 42.8397, 20.1667),
        ("Sjenica", 43.2722, 20.0017),
        ("Tutin", 42.9917, 20.3333)
    ]

    private static let coordinatesByNormalizedName: [String: Coordinates] = {
        var map: [String: Coordinates] = [:]
        map.reserveCapacity(rawCoordinates.count + 2)
        for entry in rawCoordinates {
            map[CitySearch.normalize(entry.name)] = Coordinates(latitude: entry.lat, longitude: entry.lon)
        }
        // Common alias convenience lookups
        if let livno = map["hlivno"] { map["livno"] = livno }
        if let knezevo = map["skender vakuf"] { map["knezevo"] = knezevo }
        return map
    }()
}
