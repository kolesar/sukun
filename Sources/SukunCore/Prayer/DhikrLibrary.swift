import Foundation

public enum DhikrCategory: String, CaseIterable, Codable, Sendable {
    case tasbih
    case hamd
    case istighfar
    case tawakkul
    case salawat
    case breathAnchor

    public var displayName: String {
        switch self {
        case .tasbih: return "Tasbih (Glorification)"
        case .hamd: return "Hamd (Gratitude)"
        case .istighfar: return "Istighfar (Seeking Forgiveness)"
        case .tawakkul: return "Tawakkul (Trust & Reliance)"
        case .salawat: return "Salawat (Blessings)"
        case .breathAnchor: return "Mindful Breath Anchor"
        }
    }
}

/// Represents a concise, authentic Dhikr (remembrance) designed to pair naturally with
/// micro-break stretching and slowed autonomic breathing.
public struct DhikrItem: Identifiable, Codable, Hashable, Sendable {
    public let id: String
    public let arabic: String
    public let transliteration: String
    public let category: DhikrCategory
    public let source: String
    public let breathPairingCue: String
    public let translations: [DhikrLanguage: String]
    public let inhalePrompt: String?
    public let exhalePrompt: String?

    public init(
        id: String,
        arabic: String,
        transliteration: String,
        category: DhikrCategory,
        source: String,
        breathPairingCue: String,
        translations: [DhikrLanguage: String],
        inhalePrompt: String? = nil,
        exhalePrompt: String? = nil
    ) {
        self.id = id
        self.arabic = arabic
        self.transliteration = transliteration
        self.category = category
        self.source = source
        self.breathPairingCue = breathPairingCue
        self.translations = translations
        self.inhalePrompt = inhalePrompt
        self.exhalePrompt = exhalePrompt
    }

    public func translation(for language: DhikrLanguage, appLanguageCode: String = Loc.currentCode) -> String? {
        let resolved: DhikrLanguage = (language == .followApp)
            ? DhikrLanguage.fromAppLanguageCode(appLanguageCode)
            : language
        guard resolved != .arabicOnly else { return nil }
        return translations[resolved] ?? translations[.english]
    }
}

/// Open-source extensible library of authentic Adhkar with multi-language translations
/// covering all 10 supported Sukun app languages plus Indonesian.
public enum DhikrLibrary {
    public static let items: [DhikrItem] = [
        DhikrItem(
            id: "subhanallah-bihamdihi-azim",
            arabic: "سُبْحَانَ اللَّهِ وَبِحَمْدِهِ، سُبْحَانَ اللَّهِ الْعَظِيمِ",
            transliteration: "SubhanAllahi wa bihamdihi, SubhanAllahil-'Azim",
            category: .tasbih,
            source: "Sahih al-Bukhari 6406 · Sahih Muslim 2694",
            breathPairingCue: "Inhale softly; recite on the slow exhale.",
            translations: [
                .english: "Glory be to Allah and praise Him; glory be to Allah, the Supreme.",
                .bosnian: "Slavljen neka je Allah i hvala Mu; slavljen neka je Allah Uzvišeni.",
                .german: "Gepriesen sei Allah und Lob sei Ihm; gepriesen sei Allah, der Allmächtige.",
                .slovenian: "Slava Allahu in hvala Njemu; slava Allahu, Veličanstvenemu.",
                .macedonian: "Слава на Аллах и благодарност Нему; слава на Аллах, Величествениот.",
                .albanian: "Lavdi Allahut dhe falënderim Atij; lavdi Allahut, të Madhërishmit.",
                .turkish: "Allah'ı hamd ile tesbih ederim; Yüce Allah her türlü noksanlıktan münezzehtir.",
                .french: "Gloire et louange à Allah ; gloire à Allah, le Tout-Puissant.",
                .urdu: "اللہ کی سب تعریف اور اُس کی حمد ہے؛ اللہ پاک ہے، عظمت والا۔",
                .indonesian: "Maha Suci Allah dan segala puji bagi-Nya; Maha Suci Allah Yang Maha Agung."
            ],
            inhalePrompt: "SubhanAllahi wa bihamdihi",
            exhalePrompt: "SubhanAllahil-'Azim"
        ),
        DhikrItem(
            id: "astaghfirullah-al-azim",
            arabic: "أَسْتَغْفِرُ اللَّهَ الْعَظِيمَ وَأَتُوبُ إِلَيْهِ",
            transliteration: "Astaghfirullahal-'Azim wa atubu ilayh",
            category: .istighfar,
            source: "Sunan Abi Dawud 1517 · Riyad as-Salihin",
            breathPairingCue: "Release shoulder tension while exhaling this remembrance.",
            translations: [
                .english: "I seek the forgiveness of Allah, the Almighty, and repent to Him.",
                .bosnian: "Tražim oprost od Allaha Uzvišenog i Njemu se kajem.",
                .german: "Ich bitte Allah, den Allmächtigen, um Vergebung und kehre reumütig zu Ihm zurück.",
                .slovenian: "Prosim Allaha, Veličanstvenega, za odpuščanje in se kesam pred Njim.",
                .macedonian: "Барам прошка од Аллах, Величествениот, и се каам пред Него.",
                .albanian: "Kërkoj falje nga Allahu, i Madhërishmi, dhe pendohem para Tij.",
                .turkish: "Yüce Allah'tan bağışlanma diler ve O'na tövbe ederim.",
                .french: "Je demande pardon à Allah, le Tout-Puissant, et je me repens auprès de Lui.",
                .urdu: "میں اللہ عظمت والے سے بخشش مانگتا ہوں اور اُس کی طرف رجوع کرتا ہوں۔",
                .indonesian: "Aku memohon ampun kepada Allah Yang Maha Agung dan bertobat kepada-Nya."
            ],
            inhalePrompt: "Astaghfirullahal-'Azim",
            exhalePrompt: "wa atubu ilayh"
        ),
        DhikrItem(
            id: "alhamdulillah-ala-kulli-hal",
            arabic: "الْحَمْدُ لِلَّهِ عَلَى كُلِّ حَالٍ",
            transliteration: "Alhamdulillahi 'ala kulli hal",
            category: .hamd,
            source: "Sunan Ibn Majah 3803",
            breathPairingCue: "Pause briefly and notice gratitude in your chest.",
            translations: [
                .english: "All praise is due to Allah in every circumstance.",
                .bosnian: "Hvala Allahu u svakom stanju.",
                .german: "Alles Lob gebührt Allah in jeder Lebenslage.",
                .slovenian: "Hvala Allahu v vsakem položaju.",
                .macedonian: "Благодарност му припаѓа на Аллах во секоја состојба.",
                .albanian: "Të gjitha falënderimet i takojnë Allahut në çdo gjendje.",
                .turkish: "Her halükarda Allah'a hamdolsun.",
                .french: "Louange à Allah en toute circonstance.",
                .urdu: "ہر حال میں تمام تعریف اللہ کے لیے ہے۔",
                .indonesian: "Segala puji bagi Allah dalam setiap keadaan."
            ],
            inhalePrompt: "Alhamdulillah",
            exhalePrompt: "'ala kulli hal"
        ),
        DhikrItem(
            id: "la-hawla-wa-la-quwwata",
            arabic: "لَا حَوْلَ وَلَا قُوَّةَ إِلَّا بِاللَّهِ",
            transliteration: "La hawla wa la quwwata illa billah",
            category: .tawakkul,
            source: "Sahih al-Bukhari 4205 · Sahih Muslim 2704",
            breathPairingCue: "Ideal during deep stretches to release mental strain.",
            translations: [
                .english: "There is no power and no strength except through Allah.",
                .bosnian: "Nema snage niti moći osim s Allahom.",
                .german: "Es gibt keine Macht und keine Kraft außer durch Allah.",
                .slovenian: "Nobena moč in nobena sila ni brez Allaha.",
                .macedonian: "Нема моќ ни сила освен со Аллах.",
                .albanian: "Nuk ka fuqi as forcë përveç me Allahun.",
                .turkish: "Güç ve kuvvet yalnızca Allah'tandır.",
                .french: "Il n'y a de force ni de puissance qu'en Allah.",
                .urdu: "اللہ کے سوا کوئی طاقت اور قوت نہیں۔",
                .indonesian: "Tiada daya dan upaya melainkan dengan pertolongan Allah."
            ],
            inhalePrompt: "La hawla wa la quwwata",
            exhalePrompt: "illa billah"
        ),
        DhikrItem(
            id: "baqiyat-as-salihat",
            arabic: "سُبْحَانَ اللَّهِ، وَالْحَمْدُ لِلَّهِ، وَلَا إِلَهَ إِلَّا اللَّهُ، وَاللَّهُ أَكْبَرُ",
            transliteration: "SubhanAllah, walhamdulillah, wa la ilaha illallah, wallahu Akbar",
            category: .breathAnchor,
            source: "Sahih Muslim 2695",
            breathPairingCue: "Pair one phrase gently with each calm breath cycle.",
            translations: [
                .english: "Glory be to Allah, all praise is due to Allah, there is no deity worthy of worship except Allah, and Allah is the Greatest.",
                .bosnian: "Slavljen neka je Allah, hvala Allahu, nema boga osim Allaha i Allah je Najveći.",
                .german: "Gepriesen sei Allah, alles Lob gebührt Allah, es gibt keine Gottheit außer Allah, und Allah ist der Größte.",
                .slovenian: "Slava Allahu, hvala Allahu, ni božanstva razen Allaha in Allah je največji.",
                .macedonian: "Слава на Аллах, благодарност на Аллах, нема божество освен Аллах и Аллах е најголем.",
                .albanian: "Lavdi Allahut, falënderim Allahut, nuk ka hyjni përveç Allahut dhe Allahu është më i madhi.",
                .turkish: "Allah noksanlıklardan münezzehtir, hamd Allah'adır, Allah'tan başka ilah yoktur ve Allah en büyüktür.",
                .french: "Gloire à Allah, louange à Allah, il n'y a de divinité digne d'adoration qu'Allah, et Allah est le Plus Grand.",
                .urdu: "اللہ پاک ہے، سب تعریف اللہ کے لیے ہے، اللہ کے سوا کوئی معبود نہیں اور اللہ سب سے بڑا ہے۔",
                .indonesian: "Maha Suci Allah, segala puji bagi Allah, tiada tuhan selain Allah, dan Allah Maha Besar."
            ],
            inhalePrompt: "SubhanAllah · Alhamdulillah",
            exhalePrompt: "La ilaha illallah · Allahu Akbar"
        ),
        DhikrItem(
            id: "hasbunallah",
            arabic: "حَسْبُنَا اللَّهُ وَنِعْمَ الْوَكِيلُ",
            transliteration: "Hasbunallahu wa ni'mal-wakil",
            category: .tawakkul,
            source: "Quran 3:173 · Sahih al-Bukhari 4563",
            breathPairingCue: "Recite slowly when stepping back from stressful work tasks.",
            translations: [
                .english: "Sufficient for us is Allah, and He is the best Disposer of affairs.",
                .bosnian: "Dovoljan nam je Allah i divan je On zaštitnik.",
                .german: "Allah genügt uns, und welch ein trefflicher Sachwalter ist Er.",
                .slovenian: "Allah nam zadostuje in On je najboljši zaupnik.",
                .macedonian: "Доволен ни е Аллах и Тој е најдобриот заштитник.",
                .albanian: "Na mjafton Allahu dhe Ai është mbrojtësi më i mirë.",
                .turkish: "Allah bize yeter, O ne güzel vekildir.",
                .french: "Allah nous suffit, et Il est le meilleur Garant.",
                .urdu: "ہمارے لیے اللہ کافی ہے اور وہ بہترین کارساز ہے۔",
                .indonesian: "Cukuplah Allah menjadi Penolong kami dan Allah adalah sebaik-baik Pelindung."
            ],
            inhalePrompt: "Hasbunallah",
            exhalePrompt: "wa ni'mal-wakil"
        ),
        DhikrItem(
            id: "salawat-ibrahimi-short",
            arabic: "اللَّهُمَّ صَلِّ وَسَلِّمْ عَلَى نَبِيِّنَا مُحَمَّدٍ",
            transliteration: "Allahumma salli wa sallim 'ala nabiyyina Muhammad",
            category: .salawat,
            source: "Sahih Muslim 408 (Salawat tradition)",
            breathPairingCue: "Calmly recite once or three times during posture transitions.",
            translations: [
                .english: "O Allah, send peace and blessings upon our Prophet Muhammad.",
                .bosnian: "Allahu moj, donesi salavat i selam na našeg poslanika Muhammeda.",
                .german: "O Allah, sende Segen und Frieden auf unseren Propheten Muhammad.",
                .slovenian: "O Allah, pošlji mir in blagoslov na našega preroka Mohameda.",
                .macedonian: "Аллах, испрати мир и благослов на нашиот пратеник Мухамед.",
                .albanian: "O Allah, dërgo paqe dhe bekim mbi Profetin tonë Muhamed.",
                .turkish: "Allah'ım, Peygamberimiz Muhammed'e salat ve selam eyle.",
                .french: "Ô Allah, répands Tes bénédictions et Ta paix sur notre Prophète Muhammad.",
                .urdu: "اے اللہ، ہمارے نبی محمد پر درود و سلام نازل فرما۔",
                .indonesian: "Ya Allah, limpahkanlah shalawat dan salam kepada Nabi kami Muhammad."
            ],
            inhalePrompt: "Allahumma salli wa sallim",
            exhalePrompt: "'ala nabiyyina Muhammad"
        ),
        DhikrItem(
            id: "ya-hayyu-ya-qayyum",
            arabic: "يَا حَيُّ يَا قَيُّومُ بِرَحْمَتِكَ أَسْتَغِيثُ",
            transliteration: "Ya Hayyu ya Qayyum, birahmatika astaghith",
            category: .tawakkul,
            source: "Sunan at-Tirmidhi 3524",
            breathPairingCue: "Inhale clarity, exhale fatigue with this supplication.",
            translations: [
                .english: "O Ever-Living, O Sustainer of all, in Your mercy I seek relief.",
                .bosnian: "O Živi, o Vječni Održavatelju, Tvojom milošću tražim pomoć.",
                .german: "O Ewiglebender, o Erhalter aller Dinge, bei Deiner Barmherzigkeit suche ich Hilfe.",
                .slovenian: "O Živi, o Vzdrževalec vsega, po Tvojem usmiljenju prosim pomoči.",
                .macedonian: "О Жив, о Одржувачу, со Твојата милост барам помош.",
                .albanian: "O i Gjalli, o Mbajtësi, me mëshirën Tënde kërkoj ndihmë.",
                .turkish: "Ey Hayy ve Kayyum olan Allah'ım, rahmetinle yardımını diliyorum.",
                .french: "Ô Vivant, Ô Subsistant par Soi-même, c'est par Ta miséricorde que j'implore secours.",
                .urdu: "اے زندہ، اے قائم رکھنے والے، تیری رحمت سے میں مدد مانگتا ہوں۔",
                .indonesian: "Wahai Yang Maha Hidup, Wahai Yang Terus-Menerus Mengurus makhluk-Nya, dengan rahmat-Mu aku memohon pertolongan."
            ],
            inhalePrompt: "Ya Hayyu ya Qayyum",
            exhalePrompt: "birahmatika astaghith"
        ),
        DhikrItem(
            id: "la-ilaha-illallah-wahdahu",
            arabic: "لَا إِلَهَ إِلَّا اللَّهُ وَحْدَهُ لَا شَرِيكَ لَهُ، لَهُ الْمُلْكُ وَلَهُ الْحَمْدُ وَهُوَ عَلَى كُلِّ شَيْءٍ قَدِيرٌ",
            transliteration: "La ilaha illallahu wahdahu la sharika lah, lahul-mulku wa lahul-hamdu wa huwa 'ala kulli shay'in qadir",
            category: .tasbih,
            source: "Sahih al-Bukhari 3293 · Sahih Muslim 2691",
            breathPairingCue: "Take two relaxed breath cycles for the full remembrance.",
            translations: [
                .english: "There is no deity worthy of worship except Allah alone, without partner; to Him belongs all sovereignty and praise, and He is over all things competent.",
                .bosnian: "Nema boga osim Allaha Jedinoga, koji nema sudruga; Njemu pripada vlast i hvala, i On sve može.",
                .german: "Es gibt keine Gottheit außer Allah allein, ohne Teilhaber; Sein ist die Herrschaft und Sein ist das Lob, und Er hat Macht über alle Dinge.",
                .slovenian: "Ni božanstva razen Allaha samega, brez partnerja; Njegova je oblast in hvala, in On je vsemogočen.",
                .macedonian: "Нема божество освен Аллах Единствениот, без содружник; Негова е власта и благодарноста, и Тој е семоќен.",
                .albanian: "Nuk ka hyjni përveç Allahut të Vetëm, pa shok; Atij i takon sundimi dhe lavdia, dhe Ai është i gjithëfuqishëm.",
                .turkish: "Allah'tan başka ilah yoktur, O tektir ve ortağı yoktur; mülk O'nundur, hamd O'nadır ve O her şeye kadirdir.",
                .french: "Il n'y a de divinité qu'Allah Seul, sans associé ; à Lui la royauté, à Lui la louange, et Il est Omnipotent.",
                .urdu: "اللہ کے سوا کوئی معبود نہیں، وہ اکیلا ہے، اُس کا کوئی شریک نہیں؛ اُسی کے لیے بادشاہت اور تعریف ہے، اور وہ ہر چیز پر قادر ہے۔",
                .indonesian: "Tiada tuhan selain Allah semata, tiada sekutu bagi-Nya; milik-Nya kerajaan dan segala puji, dan Dia Maha Kuasa atas segala sesuatu."
            ],
            inhalePrompt: "La ilaha illallahu wahdahu la sharika lah",
            exhalePrompt: "lahul-mulku wa lahul-hamd"
        ),
        DhikrItem(
            id: "subhanaka-allahumma",
            arabic: "سُبْحَانَكَ اللَّهُمَّ وَبِحَمْدِكَ، أَشْهَدُ أَنْ لَا إِلَهَ إِلَّا أَنْتَ، أَسْتَغْفِرُكَ وَأَتُوبُ إِلَيْكَ",
            transliteration: "Subhanaka Allahumma wa bihamdika, ashhadu an la ilaha illa Anta, astaghfiruka wa atubu ilayk",
            category: .istighfar,
            source: "Sunan at-Tirmidhi 3433 · Sunan Abi Dawud 4858",
            breathPairingCue: "Recommended at the end of a work session or meeting block.",
            translations: [
                .english: "Glory be to You, O Allah, and praise be to You. I bear witness there is no deity except You; I seek Your forgiveness and repent to You.",
                .bosnian: "Slavljen si Ti, Allahu, i hvala Ti. Svjedočim da nema boga osim Tebe; tražim Tvoj oprost i Tebi se kajem.",
                .german: "Gepriesen seist Du, o Allah, und Lob sei Dir. Ich bezeuge, dass es keine Gottheit gibt außer Dir; ich bitte Dich um Vergebung und wende mich reuig Dir zu.",
                .slovenian: "Slava Tebi, o Allah, in hvala Tebi. Pričujem, da ni božanstva razen Tebe; prosim Te za odpuščanje in se kesam pred Teboj.",
                .macedonian: "Славен си Ти, Аллах, и благодарност Тебе. Сведочам дека нема божество освен Тебе; барам прошка и се каам пред Тебе.",
                .albanian: "Lavdi Ty, o Allah, dhe falënderim Ty. Dëshmoj se nuk ka hyjni përveç Teje; kërkoj falje dhe pendohem para Teje.",
                .turkish: "Allah'ım, Seni hamdinle tesbih ederim. Senden başka ilah olmadığına şahitlik eder, Senden bağışlanma diler ve Sana tövbe ederim.",
                .french: "Gloire et louange à Toi, ô Allah. J'atteste qu'il n'y a de divinité que Toi ; je Te demande pardon et me repens auprès de Toi.",
                .urdu: "اے اللہ، تیری تعریف اور حمد ہے۔ میں گواہی دیتا ہوں کہ تیرے سوا کوئی معبود نہیں؛ میں تجھ سے بخشش مانگتا ہوں اور تیری طرف رجوع کرتا ہوں۔",
                .indonesian: "Maha Suci Engkau ya Allah dan segala puji bagi-Mu. Aku bersaksi tiada tuhan selain Engkau; aku memohon ampun dan bertobat kepada-Mu."
            ],
            inhalePrompt: "Subhanaka Allahumma wa bihamdika",
            exhalePrompt: "astaghfiruka wa atubu ilayk"
        )
    ]

    public static func selectDhikr(
        mode: DhikrRotationMode,
        recentIDs: [String],
        preferredCategories: [DhikrCategory] = []
    ) -> DhikrItem {
        let basePool: [DhikrItem]
        switch mode {
        case .rotatePerBreak:
            basePool = items
        case .matchBreathing:
            let breathFriendly = items.filter {
                $0.category == .breathAnchor || $0.category == .tasbih || $0.category == .istighfar
            }
            basePool = breathFriendly.isEmpty ? items : breathFriendly
        }

        // True full-pool lookback so every item in the library is visited before repeating.
        let lookbackCount = max(0, basePool.count - 1)
        let recentSet = Set(recentIDs.suffix(lookbackCount))

        // Optionally prioritize context-matched categories (e.g., istighfar/tawakkul after heavy meetings).
        if !preferredCategories.isEmpty {
            for category in preferredCategories {
                if let contextual = basePool.first(where: { $0.category == category && !recentSet.contains($0.id) }) {
                    return contextual
                }
            }
        }

        // Rotate sequentially after the most recently shown item to avoid repeating the first few entries.
        if let lastID = recentIDs.last,
           let lastIdx = basePool.firstIndex(where: { $0.id == lastID }) {
            for offset in 1...basePool.count {
                let candidate = basePool[(lastIdx + offset) % basePool.count]
                if !recentSet.contains(candidate.id) {
                    return candidate
                }
            }
            return basePool[(lastIdx + 1) % basePool.count]
        }

        if let fresh = basePool.first(where: { !recentSet.contains($0.id) }) {
            return fresh
        }
        return basePool.first ?? items[0]
    }

    public static func nextDhikr(after currentID: String?) -> DhikrItem {
        guard let currentID,
              let index = items.firstIndex(where: { $0.id == currentID }) else {
            return items[0]
        }
        return items[(index + 1) % items.count]
    }
}
