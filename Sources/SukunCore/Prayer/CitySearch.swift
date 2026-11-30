import Foundation

/// Single canonical, locale-safe search normalizer and ranker for prayer city catalogs (SSOT + DRY).
///
/// Strips combining diacritics (FormD), folds non-decomposing Latin/European letters (`đ → d`,
/// `ł → l`, `ø → o`, `ß → ss`, `ı → i`, etc.), normalizes separators (`-`, `_`, `.`, `/`, `'`, `,`)
/// into spaces, supports compact (space-removed) matching (`Tomislavgrad` ↔ `Tomislav-Grad`),
/// and resolves official BiH & European city aliases.
public enum CitySearch {
    /// Normalizes a city name or search query for diacritic-insensitive, case-insensitive matching.
    public static func normalize(_ raw: String?) -> String {
        guard let raw, !raw.isEmpty else { return "" }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }

        // Decompose (NFD) and drop combining diacritic marks.
        let decomposed = trimmed.decomposedStringWithCanonicalMapping
        var stripped = String()
        stripped.reserveCapacity(decomposed.count)
        for scalar in decomposed.unicodeScalars {
            if scalar.properties.generalCategory == .nonspacingMark {
                continue
            }
            stripped.unicodeScalars.append(scalar)
        }

        // Lowercase using locale-independent Unicode case folding, then fold non-decomposing letters.
        var folded = stripped.precomposedStringWithCanonicalMapping.lowercased()
        let replacements: [(String, String)] = [
            ("đ", "d"),
            ("ð", "d"),
            ("ł", "l"),
            ("ø", "o"),
            ("æ", "ae"),
            ("œ", "oe"),
            ("ß", "ss"),
            ("þ", "th"),
            ("ı", "i")
        ]
        for (source, target) in replacements where folded.contains(source) {
            folded = folded.replacingOccurrences(of: source, with: target)
        }

        // Normalize separators and collapse repeated whitespace.
        var result = String()
        result.reserveCapacity(folded.count)
        var pendingSpace = false
        for char in folded {
            if char.isWhitespace || Self.separatorCharacters.contains(char) {
                pendingSpace = !result.isEmpty
                continue
            }
            if pendingSpace {
                result.append(" ")
                pendingSpace = false
            }
            result.append(char)
        }
        return result
    }

    /// Normalizes and strips all spaces so compound and hyphenated city names match identically
    /// (for example `"Tomislav-Grad"`, `"Tomislav Grad"`, and `"Tomislavgrad"` all yield `"tomislavgrad"`).
    public static func compact(_ raw: String?) -> String {
        normalize(raw).replacingOccurrences(of: " ", with: "")
    }

    /// Produces a URL/filename-safe cache token from a city name or slug.
    public static func cacheToken(_ raw: String?) -> String {
        let normalized = normalize(raw)
        guard !normalized.isEmpty else { return "unknown" }
        var token = String()
        token.reserveCapacity(normalized.count)
        for scalar in normalized.unicodeScalars {
            if CharacterSet.alphanumerics.contains(scalar) {
                token.unicodeScalars.append(scalar)
            } else if scalar == " " || scalar == "-" {
                if token.last != "-" {
                    token.append("-")
                }
            }
        }
        let cleaned = token.trimmingCharacters(in: CharacterSet(charactersIn: "-"))
        return cleaned.isEmpty ? "unknown" : cleaned
    }

    /// Returns `true` when `candidate` matches `normalizedQuery` (exact, contains, compact, or alias).
    public static func matches(_ candidate: String?, normalizedQuery: String) -> Bool {
        score(name: candidate, country: nil, slug: nil, normalizedQuery: normalizedQuery) != nil
    }

    /// Ranks a candidate city against an already-normalized query.
    ///
    /// - Returns: `0` (exact), `1` (prefix), `2` (contains), `3` (country-only), or `nil` (no match).
    public static func score(
        name: String?,
        country: String? = nil,
        slug: String? = nil,
        normalizedQuery: String
    ) -> Int? {
        guard !normalizedQuery.isEmpty else { return 0 }

        let normName = normalize(name)
        let normSlug = normalize(slug?.replacingOccurrences(of: "-", with: " "))

        if let direct = scoreTerm(normalizedQuery, normName: normName, normSlug: normSlug) {
            return direct
        }

        // Compact comparison (spaces stripped): makes "Tomislavgrad" match "Tomislav-Grad".
        let compactName = compact(name)
        let compactSlug = compact(slug)
        let compactQuery = compact(normalizedQuery)
        if let compactMatch = scoreTerm(compactQuery, normName: compactName, normSlug: compactSlug) {
            return compactMatch
        }

        if let country, normalize(country).contains(normalizedQuery) {
            return 3
        }

        if let aliases = cityAliases[normalizedQuery] {
            var bestAliasScore: Int?
            for alias in aliases {
                let normAlias = normalize(alias)
                if let candidate = scoreTerm(normAlias, normName: normName, normSlug: normSlug) {
                    bestAliasScore = min(bestAliasScore ?? .max, candidate)
                }
            }
            if let bestAliasScore {
                return bestAliasScore
            }
        }

        return nil
    }

    // MARK: - Private Helpers

    private static let separatorCharacters: Set<Character> = ["-", "_", ".", "/", "'", "’", ","]

    private static func scoreTerm(_ term: String, normName: String, normSlug: String) -> Int? {
        guard !term.isEmpty else { return nil }
        if normName == term || (!normSlug.isEmpty && normSlug == term) {
            return 0
        }
        if normName.hasPrefix(term) || (!normSlug.isEmpty && normSlug.hasPrefix(term)) {
            return 1
        }
        if normName.contains(term) || (!normSlug.isEmpty && normSlug.contains(term)) {
            return 2
        }
        return nil
    }

    /// Official BiH & European aliases bridging local/Bosnian/English spellings to catalog entries.
    private static let cityAliases: [String: [String]] = [
        // Bosnia & Herzegovina official Vaktija.ba names vs common local usage
        "livno": ["hlivno"],
        "hlivno": ["livno"],
        "knezevo": ["skender vakuf"],
        "skender vakuf": ["knezevo"],
        "novi grad": ["bosanski novi"],
        "kozarska dubica": ["bosanska dubica"],
        "gradiska": ["bosanska gradiska"],
        "samac": ["bosanski samac"],
        "brod": ["bosanski brod"],
        // European English & Bosnian exonym aliases for Vaktija.eu
        "vienna": ["wien"],
        "bec": ["wien"],
        "munich": ["muenchen", "munchen"],
        "minhen": ["muenchen", "munchen"],
        "cologne": ["koeln", "koln"],
        "keln": ["koeln", "koln"],
        "nuremberg": ["nuernberg", "nurnberg"],
        "nirnberg": ["nuernberg", "nurnberg"],
        "copenhagen": ["kobenhavn", "kopenhagen"],
        "kopenhagen": ["kobenhavn"],
        "gothenburg": ["goteborg", "goeteborg"],
        "geneva": ["geneve", "genf"],
        "zeneva": ["geneve", "genf"],
        "zurich": ["zuerich", "zurich"],
        "cirih": ["zuerich", "zurich"],
        "prague": ["praha"],
        "prag": ["praha"],
        "belgrade": ["beograd"],
        "milan": ["milano"],
        "rome": ["roma"],
        "rim": ["roma"],
        "venice": ["venezia"],
        "venecija": ["venezia"],
        "florence": ["firenze"],
        "naples": ["napoli"],
        "turin": ["torino"],
        "warsaw": ["warszawa"],
        "varsava": ["warszawa"],
        "brussels": ["bruxelles", "brussel"],
        "brisel": ["bruxelles", "brussel"]
    ]
}
