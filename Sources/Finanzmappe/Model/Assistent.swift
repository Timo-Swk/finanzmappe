import Foundation

// MARK: - Kategorie automatisch erkennen

/// Schlägt anhand des Namens eine Kategorie vor („Netflix“ → Abos, „E.ON“ → Wohnen, „Claude“ → Abos …).
/// Nur allgemeine Firmen- und Produktnamen, keine neuen Kategorien.
///
/// Schreibweisen werden vorher vereinheitlicht: Groß/klein, Umlaute („ü“ = „ue“ = „u“), Punkte
/// („E.ON“ = „EON“), Endungen wie „.de“/„.ai“, „+“ = „plus“, Leerzeichen und Bindestriche
/// („Chat GPT“ = „ChatGPT“, „Disney+“ = „Disney Plus“).
///
/// Begriffe: bis 3 Zeichen nur als ganzes Wort (sonst wäre „Netflix“ ein ETF), „=wort“ ebenfalls nur als
/// ganzes Wort, „*wort“ als Wortende („Zeitungsabo“), alles andere irgendwo im Namen.
enum KategorieErkennung {
    /// Strom-, Gas- und Wärmeanbieter – auch für den Wechsel-Wecker.
    static let energieBegriffe: [String] = [
        "strom", "=gas", "erdgas", "gasvertrag", "gaskosten", "gastarif", "energie", "energy", "stadtwerk", "fernwärme", "wärme", "heizöl", "pellets",
        "grundversorg", "abschlag",
        "eon", "e on", "enbw", "vattenfall", "rwe", "ewe", "innogy", "westenergie", "yello", "lichtblick",
        "tibber", "octopus", "polarstern", "eprimo", "e wie einfach", "stromio", "grünwelt", "gasag",
        "entega", "mainova", "n-ergie", "swm", "enercity", "badenova", "enviam", "süwag", "teag", "drewag",
        "maingau", "evm", "naturstrom", "ostrom", "rabot", "eins energie", "thüga",
    ]

    private static let wohnenBegriffe: [String] = ["miete", "nebenkosten", "wasser", "heizung", "hausgeld",
        "wohnung", "hausverwaltung", "müll", "abfall", "schornsteinfeger", "baufinanzierung", "hypothek",
        "immobilienkredit", "hauskredit", "möbel", "ikea", "putzhilfe", "reinigungskraft"] + energieBegriffe

    /// Reihenfolge ist wichtig: Der erste Treffer gewinnt, spezifischere Regeln stehen vorne
    /// (z. B. „KFZ-Versicherung“ → Mobilität, „Aldi Talk“ → Handy statt Lebenshaltung).
    private static let regeln: [(Kategorie, [String])] = [
        // Vorrang für bekannte Überschneidungen
        (.gebuehren, ["lohnsteuer", "miles & more", "miles and more"]),
        (.kommunikation, ["aldi talk", "lidl connect", "edeka smart", "kaufland mobil", "netto mobil",
                          "penny mobil", "ewe tel", "ewetel"]),
        (.wohnen, ["mieterverein", "mieterbund"]),
        (.abos, ["uber one", "wolt plus", "lieferando plus", "zalando plus"]),

        (.gehalt, ["gehalt", "lohn", "bonus", "weihnachtsgeld", "urlaubsgeld", "=rente", "altersrente",
                   "betriebsrente", "witwenrente", "kindergeld", "elterngeld", "bürgergeld",
                   "arbeitslosengeld", "krankengeld", "minijob", "nebenjob", "mieteinnahme",
                   "dividende", "steuererstattung", "rückerstattung"]),
        (.sparen, ["sparplan", "sparrate", "sparkonto", "sparbuch", "sparziel", "=sparen", "etf", "msci",
                   "depot", "aktien", "fonds", "bauspar", "lbs", "bhw", "wüstenrot", "schwäbisch hall",
                   "tagesgeld", "festgeld", "geldmarkt", "rücklage", "notgroschen", "smartvermögen",
                   "vermögenswirksam", "vwl", "altersvorsorge", "riester", "rürup", "basisrente",
                   "rentenversicherung", "kapitallebensversicherung", "entgeltumwandlung", "=bav",
                   "trade republic", "scalable", "=deka", "union investment", "=dws", "krypto", "bitcoin",
                   "=gold", "investment"]),
        (.mobilitaet, ["kfz", "auto", "tanken", "tankstelle", "sprit", "benzin", "diesel", "=shell", "=aral",
                       "=esso", "=jet", "adac", "leasing", "stellplatz", "garage", "parken", "parkhaus",
                       "parkplatz", "ladestrom", "wallbox", "ladekarte", "ionity",
                       "deutschlandticket", "d-ticket", "jobticket", "semesterticket", "monatskarte",
                       "bahn", "=db", "öpnv", "bvg", "mvg", "hvv", "rmv", "vrr", "vrs", "kvb", "vbb", "vgn",
                       "vvs", "kvv", "dvb", "lvb", "vvo", "rnv", "üstra", "flixbus", "flixtrain",
                       "tüv", "dekra", "hauptuntersuchung", "werkstatt", "inspektion", "reifen",
                       "fahrschule", "führerschein", "maut", "vignette", "bußgeld", "strafzettel",
                       "carsharing", "share now", "free2move", "sixt", "europcar", "mietwagen", "=miles",
                       "=uber", "taxi", "=lime", "=voi", "fahrrad", "jobrad", "bikeleasing", "e-bike",
                       "motorrad", "=roller",
                       "=vw", "volkswagen", "=bmw", "mercedes", "=audi", "skoda", "=seat", "cupra", "opel",
                       "=ford", "toyota", "hyundai", "=kia", "tesla", "renault", "peugeot", "citroën",
                       "dacia", "nissan", "mazda", "volvo", "porsche", "=fiat", "stellantis", "mobilize", "ayvens",
                       "leaseplan", "ald automotive", "bank11"]),
        (.gebuehren, ["gez", "rundfunk", "beitragsservice", "ard zdf", "*steuer", "steuerberat",
                      "steuervorauszahlung", "steuernachzahlung", "kontoführung", "gebühr", "kreditkarte",
                      "=visa", "mastercard", "=amex", "american express", "schufa", "=ihk", "anwalt",
                      "notar"]),
        (.versicherungen, ["versicherung", "versicherer", "haftpflicht", "hausrat", "wohngebäude",
                           "rechtsschutz", "berufsunfähig", "=bu", "zahnzusatz", "unfallschutz",
                           "krankenkasse", "krankenzusatz", "=pkv", "=aok", "barmer", "=dak", "=ikk", "=bkk",
                           "=kkh", "=hek", "=hkk", "techniker",
                           "allianz", "huk", "=ergo", "axa", "generali", "debeka", "signal iduna", "r+v",
                           "devk", "vhv", "lvm", "wgv", "gothaer", "zurich", "zürich", "barmenia",
                           "continentale", "provinzial", "nürnberger", "alte leipziger", "hallesche",
                           "hansemerkur", "=arag", "roland", "cosmosdirekt", "cosmos direkt", "hannoversche",
                           "württembergische", "concordia", "helvetia", "baloise", "itzehoer", "getsafe",
                           "=verti", "da direkt", "allsecur", "adam riese", "swiss life", "asstel",
                           "mecklenburgische", "die bayerische", "versicherungskammer", "andsafe", "wefox", "ottonova",
                           "neodigital", "interrisk", "janitos", "rhion", "bavaria direkt", "deurag", "auxilia",
                           "örag", "uelzener", "ammerländer", "grundeigentümer", "squarelife", "domcura"]),
        // Abos vor Handy & Internet, damit „MagentaTV“ oder „GigaTV“ als Abo zählt.
        (.abos, [
            // Streaming & Musik
            "netflix", "disney", "prime", "dazn", "=sky", "=wow", "=rtl", "joyn", "paramount", "magentatv",
            "magenta tv", "gigatv", "waipu", "zattoo", "crunchyroll", "=mubi", "apple tv", "youtube",
            "spotify", "deezer", "tidal", "apple music", "amazon music", "soundcloud", "qobuz", "napster",
            "audible", "storytel", "bookbeat", "nextory", "kindle", "skoobe", "readly", "blinkist",
            "twitch", "patreon", "steady",
            // KI-Dienste
            "claude", "anthropic", "chatgpt", "openai", "=gpt", "gemini", "copilot", "perplexity",
            "midjourney", "mistral", "=grok", "deepl", "grammarly", "elevenlabs", "=suno", "cursor", "=poe",
            // Apple, Google, Microsoft & Software
            "apple one", "icloud", "applecare", "apple arcade", "apple news", "itunes", "google one",
            "google drive", "google workspace", "google play", "microsoft", "office 365", "m365", "onedrive",
            "adobe", "creative cloud", "dropbox", "1password", "lastpass", "bitwarden", "=vpn", "nordvpn",
            "expressvpn", "surfshark", "cyberghost", "proton", "notion", "evernote", "todoist", "canva",
            "figma", "github", "jetbrains", "setapp", "cleanmymac", "backblaze", "linkedin", "xing",
            // Spiele
            "xbox", "game pass", "playstation", "ps plus", "=psn", "nintendo", "=steam", "ea play",
            "ubisoft", "geforce now",
            // Lernen, Fitness-Apps, Dating
            "duolingo", "babbel", "headspace", "=calm", "strava", "komoot", "tinder", "parship",
            "elitepartner", "bumble",
            // Zeitung & Zeitschriften
            "zeitung", "zeitschrift", "magazin", "=spiegel", "die zeit", "zeit online", "=faz", "süddeutsche",
            "sz plus", "handelsblatt", "bild plus", "welt plus", "tagesspiegel", "=stern", "kicker", "heise",
            "=taz", "=geo",
            // Kochboxen
            "hellofresh", "hello fresh", "cookidoo", "marley spoon", "kochbox",
            // Allgemein
            "*abo", "abonnement", "mitglied", "membership", "subscription", "gewerkschaft",
        ]),
        (.kommunikation, ["handy", "mobilfunk", "telekom", "magenta", "vodafone", "o2", "telefonica",
                          "1&1", "1und1", "congstar", "freenet", "mobilcom", "debitel", "klarmobil", "fraenk",
                          "=blau", "simyo", "winsim", "drillisch", "netzclub", "premiumsim", "smartmobil",
                          "ay yildiz", "ortel", "lebara", "lyca", "netcologne", "m-net", "pyur",
                          "tele columbus", "unitymedia", "kabel deutschland", "deutsche glasfaser", "=htp",
                          "wilhelm.tel", "starlink", "internet", "dsl", "festnetz", "glasfaser", "kabelanschluss",
                          "telefon", "router", "=sim", "simkarte", "sim-karte", "prepaid", "datenvolumen",
                          "=lte", "=5g"]),
        (.freizeit, ["fitx", "mcfit", "clever fit", "john reed", "fitstar", "kieser", "injoy", "elixia",
                     "wellpass", "egym", "hansefit", "urban sports", "bodystreet", "fitness", "gym",
                     "verein", "=sport", "sportverein", "sportstudio", "sportclub", "sportkurs",
                     "klettern", "boulder", "schwimm", "tennis", "yoga", "pilates", "=tanz", "tanzschule",
                     "tanzkurs", "musikschule", "musikunterricht", "reiten", "reitbeteiligung", "golfclub",
                     "segeln", "angelschein", "kino", "konzert", "theater", "museum", "festival", "hobby",
                     "urlaub", "=reise", "=reisen", "ferien", "hotel", "airbnb", "lotto", "eurojackpot",
                     "dauerkarte", "freizeitpark"]),
        (.wohnen, wohnenBegriffe),
        (.lebenshaltung, ["lebensmittel", "einkauf", "supermarkt", "rewe", "edeka", "aldi", "lidl",
                          "kaufland", "penny", "=netto", "=norma", "tegut", "globus", "denns", "alnatura",
                          "=bio", "picnic", "flink", "knuspr", "drogerie", "=dm", "rossmann", "budni",
                          "friseur", "barber", "kosmetik", "lieferando", "=essen", "mittagessen", "kantine",
                          "restaurant", "bäcker", "metzger", "apotheke", "medikament", "arzt", "physio",
                          "kita", "kindergarten", "schulgeld", "nachhilfe", "babysitter", "taschengeld",
                          "kleidung", "schuhe", "haushalt", "tierfutter", "futter", "tierarzt", "haustier",
                          "hund", "katze", "brille", "kontaktlinse", "zigaretten", "tabak"]),
    ]

    /// Vorbereitete Begriffe (einmal vereinheitlicht).
    private enum Art { case wort, wortende, irgendwo }
    private static let vorbereitet: [(Kategorie, [(Art, String)])] = regeln.map { kategorie, begriffe in
        (kategorie, begriffe.map(vorbereite))
    }
    private static let energieVorbereitet: [(Art, String)] = energieBegriffe.map(vorbereite)

    private static func vorbereite(_ begriff: String) -> (Art, String) {
        if begriff.hasPrefix("=") { return (.wort, vereinheitlicht(String(begriff.dropFirst()))) }
        if begriff.hasPrefix("*") { return (.wortende, kompakt(vereinheitlicht(String(begriff.dropFirst())))) }
        let v = vereinheitlicht(begriff)
        return kompakt(v).count <= 3 ? (.wort, v) : (.irgendwo, kompakt(v))
    }

    /// Kleinbuchstaben, Umlaute und Akzente gleich behandelt, Wörter durch genau ein Leerzeichen getrennt.
    static func vereinheitlicht(_ text: String) -> String {
        var t = text.lowercased().replacingOccurrences(of: "ß", with: "ss")
        // „claude.ai“, „blau.de“ → ohne Endung
        t = t.replacingOccurrences(of: #"\.(de|com|net|org|io|ai|tv|eu|app)\b"#, with: "", options: .regularExpression)
        // „E.ON“ → „eon“, „C’t“ → „ct“
        t = t.replacingOccurrences(of: #"[.'’´`]"#, with: "", options: .regularExpression)
        t = t.replacingOccurrences(of: "+", with: " plus ")
        // „ä“, „ae“ und „a“ gleich behandeln (Tippen ohne Umlaute).
        t = t.folding(options: .diacriticInsensitive, locale: Locale(identifier: "de_DE"))
        for (a, b) in [("ae", "a"), ("oe", "o"), ("ue", "u")] { t = t.replacingOccurrences(of: a, with: b) }
        return t.split(whereSeparator: { !$0.isLetter && !$0.isNumber && $0 != "&" }).joined(separator: " ")
    }

    private static func kompakt(_ v: String) -> String { v.replacingOccurrences(of: " ", with: "") }

    private static func trifft(_ begriffe: [(Art, String)], text v: String) -> Bool {
        let gepolstert = " \(v) "
        let zusammen = kompakt(v)
        let woerter = v.split(separator: " ")
        return begriffe.contains { art, b in
            switch art {
            case .wort: return gepolstert.contains(" \(b) ")
            case .wortende: return woerter.contains { $0.hasSuffix(b) }
            case .irgendwo: return zusammen.contains(b)
            }
        }
    }

    static func vorschlag(fuer name: String) -> Kategorie? {
        let v = vereinheitlicht(name)
        guard kompakt(v).count >= 2 else { return nil }
        return vorbereitet.first { trifft($0.1, text: v) }?.0
    }

    /// Strom-, Gas- oder Wärmevertrag („E.ON“, „Stadtwerke“, „Gas-Abschlag“ …).
    static func istEnergie(_ name: String) -> Bool {
        trifft(energieVorbereitet, text: vereinheitlicht(name))
    }
}

// MARK: - Anbieter mit mehreren Produkten

/// Anbieter wie „ADAC“ oder „Allianz“ verkaufen mehreres. Gebraucht wird das noch, um „ADAC Kfz-Versicherung“ in
/// Bezeichnung + Anbieter zu trennen und um Posten der früheren Form (Zweck in der Notiz) umzustellen.
/// Die Rückfrage „Wofür?“ im Editor gibt es seit v2.0.28 nicht mehr (Timo: Bezeichnung kommt zuerst).
enum ZweckErkennung {
    struct Zweck: Hashable {
        let text: String
        let kategorie: Kategorie
    }

    private static func z(_ text: String, _ k: Kategorie) -> Zweck { Zweck(text: text, kategorie: k) }

    private static let versicherer: [Zweck] = [z("Kfz-Versicherung", .mobilitaet), z("Haftpflicht", .versicherungen),
        z("Hausrat", .versicherungen), z("Rechtsschutz", .versicherungen), z("Zahnzusatz", .versicherungen)]
    private static let energie: [Zweck] = [z("Strom", .wohnen), z("Gas", .wohnen)]
    private static let telefon: [Zweck] = [z("Mobilfunk", .kommunikation), z("Internet", .kommunikation),
        z("TV", .abos)]
    private static let bank: [Zweck] = [z("Kredit", .sonstiges), z("Finanzierung", .sonstiges),
        z("Kontoführung", .gebuehren), z("Kreditkarte", .gebuehren)]

    /// Längere Namen zuerst („huk coburg“ vor „huk“). Allgemeine Firmennamen, keine persönlichen Daten.
    private static let anbieter: [([String], [Zweck])] = [
        (["adac"], [z("Mitgliedschaft", .mobilitaet), z("Kfz-Versicherung", .mobilitaet),
                    z("Rechtsschutz", .versicherungen), z("Auslandskrankenschutz", .versicherungen)]),
        (["huk coburg", "huk24", "huk", "allianz", "axa", "ergo", "generali", "devk", "r+v", "vhv", "lvm", "wgv",
          "gothaer", "zurich", "provinzial", "wurttembergische", "signal iduna", "debeka", "barmenia",
          "continentale", "hansemerkur", "arag", "cosmosdirekt", "nurnberger", "alte leipziger", "hallesche",
          "concordia", "helvetia", "baloise", "itzehoer", "verti", "da direkt", "allsecur", "getsafe", "andsafe",
          "wefox", "interrisk", "janitos", "rhion", "deurag", "ammerlander"], versicherer),
        (["stadtwerke", "swm", "enbw", "eon", "e on", "vattenfall", "rwe", "ewe", "yello", "entega", "mainova"],
         energie + [z("Wasser", .wohnen), z("Internet", .kommunikation)]),
        (["telekom", "vodafone", "o2", "telefonica", "1&1", "1und1"], telefon),
        (["amazon"], [z("Prime", .abos), z("Music", .abos), z("Kindle", .abos)]),
        (["apple"], [z("iCloud", .abos), z("Apple One", .abos), z("Music", .abos), z("AppleCare", .versicherungen)]),
        (["google"], [z("Google One", .abos), z("YouTube Premium", .abos)]),
        (["microsoft"], [z("Microsoft 365", .abos), z("Xbox Game Pass", .abos)]),
        // Automarken und ihre Banken („Toyota Financial Services“, „VW Bank“, „Mercedes-Benz Bank“ …)
        (["volkswagen", "vw", "bmw", "mercedes", "audi", "skoda", "seat", "cupra", "opel", "ford", "toyota",
          "hyundai", "kia", "tesla", "renault", "peugeot", "citroen", "dacia", "nissan", "mazda", "volvo",
          "porsche", "fiat", "stellantis", "mobilize", "rci", "ayvens", "leaseplan", "ald automotive", "bank11"],
         [z("Finanzierung", .mobilitaet), z("Leasing", .mobilitaet), z("Kfz-Versicherung", .mobilitaet),
          z("Werkstatt", .mobilitaet)]),
        (["deutsche bahn", "db"], [z("BahnCard", .mobilitaet), z("Deutschlandticket", .mobilitaet)]),
        (["finanzamt", "hauptzollamt", "zoll"], [z("Einkommensteuer", .gebuehren), z("Kfz-Steuer", .mobilitaet)]),
        (["stadtkasse", "gemeinde", "stadtverwaltung"], [z("Grundsteuer", .gebuehren), z("Hundesteuer", .gebuehren),
                                                          z("Müllgebühren", .wohnen)]),
        (["sparkasse", "volksbank", "raiffeisenbank", "ing", "dkb", "comdirect", "commerzbank", "deutsche bank",
          "postbank", "n26", "consorsbank", "targobank", "hypovereinsbank", "santander"], bank),
    ]

    /// Wörter, die nichts über den Zweck verraten („Allianz Versicherung AG“).
    private static let fuellwoerter: Set<String> = ["ag", "se", "gmbh", "kg", "eg", "de", "online", "direkt",
        "versicherung", "versicherungen", "versicherer", "bank", "gruppe", "group", "deutschland", "vertrag", "beitrag",
        "financial", "services", "service", "finance", "capital", "benz", "automotive", "mobility"]

    /// Wörter, die schon sagen, wofür gezahlt wird („Hausratversicherung“, „Strom“, „Handyvertrag“).
    private static let zweckWoerter: [String] = ["kfz", "auto", "motorrad", "haftpflicht", "hausrat", "wohngebäude",
        "gebäude", "rechtsschutz", "zahn", "kranken", "pflege", "unfall", "berufsunf", "=bu", "leben", "risiko",
        "reise", "ausland", "tier", "hund", "pferd", "handy", "glas", "fahrrad", "e-bike", "elektronik", "cyber",
        "sterbegeld", "rente", "bauherren", "photovoltaik", "schutzbrief", "strom", "=gas", "wasser", "internet",
        "dsl", "telefon", "mobilfunk", "festnetz", "mitglied", "konto", "kreditkarte", "kredit", "sparplan", "steuer"]
        + anbieter.flatMap { $0.1.map(\.text) }

    /// Vorbereitet: (nur als ganzes Wort?, vereinheitlichter Begriff).
    private static let zweckVorbereitet: [(Bool, String)] = zweckWoerter.map { w in
        let wort = w.hasPrefix("=")
        let b = KategorieErkennung.vereinheitlicht(wort ? String(w.dropFirst()) : w)
        return wort || b.count <= 3 ? (true, b) : (false, b.replacingOccurrences(of: " ", with: ""))
    }

    /// Der Name nennt schon einen Zweck – dann braucht es kein „Wofür?“.
    /// Auch jedes zusammengesetzte Wort auf „-versicherung“ („Brillenversicherung“) zählt als Zweck.
    static func nenntZweck(_ name: String) -> Bool {
        let v = KategorieErkennung.vereinheitlicht(name)
        let gepolstert = " \(v) ", zusammen = v.replacingOccurrences(of: " ", with: "")
        if v.split(separator: " ").contains(where: { $0.count > 12 && $0.hasSuffix("versicherung") }) { return true }
        return zweckVorbereitet.contains { wort, b in
            wort ? gepolstert.contains(" \(b) ") : zusammen.contains(b)
        }
    }

    /// Passende Zwecke, wenn der Text nur aus einem mehrdeutigen Anbieter besteht – sonst leer.
    /// „ADAC“ → Mitgliedschaft, Kfz-Versicherung …; „ADAC Kfz-Versicherung“ → leer (Zweck steht schon drin).
    /// Unbekannte Versicherer („Musterversicherer“) erkennt die App an der Kategorie Versicherungen – oder daran,
    /// dass schon ein Versicherungs-Zweck `gewaehlt` ist (die Kfz-Versicherung zählt zur Mobilität).
    static func zwecke(fuer name: String, kategorie: Kategorie? = nil, gewaehlt: String = "") -> [Zweck] {
        let v = KategorieErkennung.vereinheitlicht(name)
        guard !v.isEmpty else { return [] }
        let gepolstert = " \(v) "
        for (namen, zwecke) in anbieter {
            guard let treffer = namen.map(KategorieErkennung.vereinheitlicht)
                .first(where: { gepolstert.contains(" \($0) ") }) else { continue }
            let rest = gepolstert.replacingOccurrences(of: " \(treffer) ", with: " ")
                .split(separator: " ").map(String.init)
                .filter { !fuellwoerter.contains($0) && $0.count > 1 }
            // Zweck schon genannt („Telekom Internet“) → nicht fragen; Ortsname o. Ä. („Stadtwerke Bonn“) → fragen.
            if !rest.isEmpty, KategorieErkennung.vorschlag(fuer: rest.joined(separator: " ")) != nil { return [] }
            return zwecke
        }
        // Unbekannte Bank („Sparda-Bank“, „Kreissparkasse …“) → Bank-Knöpfe
        let istBank = v.split(separator: " ").contains { $0.hasSuffix("bank") || $0.hasSuffix("sparkasse") }
        if istBank, !nenntZweck(name) { return bank }
        let istVersicherung = kategorie == .versicherungen
            || versicherer.contains { $0.text == gewaehlt.trimmingCharacters(in: .whitespaces) }
        if istVersicherung, !nenntZweck(name) { return versicherer }
        return []
    }

    /// Trennt Anbieter und Zweck, wenn beides im Namen steht: „ADAC Kfz-Versicherung“ → („Kfz-Versicherung“, „ADAC“).
    /// Nur bekannte mehrdeutige Anbieter und keine Abo-Produktnamen; sonst `nil`.
    static func aufteilen(_ name: String) -> (zweck: String, anbieter: String)? {
        let woerter = name.split(separator: " ").map(String.init)
        // Produktnamen wie „Amazon Prime“ oder „Apple Music“ bleiben, wie sie sind.
        guard woerter.count >= 2, KategorieErkennung.vorschlag(fuer: name) != .abos else { return nil }
        let bekannte = Set(anbieter.flatMap { $0.0.map(KategorieErkennung.vereinheitlicht) })
        // Anbieter steht vorne oder hinten (bis zu drei Wörter, z. B. „Alte Leipziger“).
        for laenge in stride(from: min(3, woerter.count - 1), through: 1, by: -1) {
            for vorne in [true, false] {
                let teil = vorne ? Array(woerter.prefix(laenge)) : Array(woerter.suffix(laenge))
                let rest = vorne ? Array(woerter.dropFirst(laenge)) : Array(woerter.dropLast(laenge))
                let anbieterText = teil.joined(separator: " ")
                guard bekannte.contains(KategorieErkennung.vereinheitlicht(anbieterText)) else { continue }
                let zweck = rest.filter { !fuellwoerter.contains(KategorieErkennung.vereinheitlicht($0)) }
                    .joined(separator: " ")
                    .trimmingCharacters(in: CharacterSet(charactersIn: " ,;:-–·"))
                guard !zweck.isEmpty, nenntZweck(zweck) || KategorieErkennung.vorschlag(fuer: zweck) != nil else { continue }
                return (zweck, anbieterText)
            }
        }
        return nil
    }
}

extension Posten {
    /// Name mit Anbieter: „Kfz-Versicherung · ADAC“. Steht der Anbieter schon im Namen, nur der Name.
    var anzeigeName: String {
        let a = anbieter.trimmingCharacters(in: .whitespacesAndNewlines)
        let n = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !a.isEmpty else { return n }
        guard !n.isEmpty else { return a }
        let vn = KategorieErkennung.vereinheitlicht(n), va = KategorieErkennung.vereinheitlicht(a)
        if " \(vn) ".contains(" \(va) ") { return n }
        return "\(n) · \(a)"
    }

    /// Frühere Form (bis Version 2.0.26): Bezeichnung „ADAC“, Zweck in der Notiz („Kfz-Versicherung“).
    /// Jetzt steht der Zweck in der Bezeichnung und der Anbieter in einem eigenen Feld.
    var mitAnbieterFeld: Posten {
        guard art == .ausgabe, anbieter.isEmpty, gehoertZu == nil else { return self }
        let zusatz = notiz.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !zusatz.isEmpty, zusatz.count <= 30, !zusatz.contains("\n"),
              !ZweckErkennung.zwecke(fuer: name, kategorie: kategorie, gewaehlt: zusatz).isEmpty else { return self }
        var p = self
        p.anbieter = name
        p.name = zusatz
        p.notiz = ""
        return p
    }
}

extension AppDaten {
    /// Stellt Posten der früheren Form einmalig um (siehe `Posten.mitAnbieterFeld`). Gibt zurück, ob sich etwas geändert hat.
    @discardableResult
    mutating func anbieterUmstellen() -> Bool {
        var geaendert = false
        for i in posten.indices {
            let alt = posten[i]
            let neu = alt.mitAnbieterFeld
            guard neu != alt else { continue }
            posten[i] = neu
            geaendert = true
            // Automatisch verwaltete Posten (Schlussrate, Anschluss) heißen wie ihr Hauptposten.
            for j in posten.indices where posten[j].gehoertZu == alt.id {
                posten[j].name = posten[j].name.replacingOccurrences(of: alt.name, with: neu.name)
                posten[j].notiz = posten[j].notiz.replacingOccurrences(of: "„\(alt.name)“", with: "„\(neu.name)“")
                posten[j].anbieter = neu.anbieter
            }
        }
        return geaendert
    }
}

// MARK: - Anbieter vorschlagen

/// Zur Bezeichnung passende Anbieter als Knöpfe unter dem Feld „Anbieter“: „Strom“ → E.ON, Vattenfall, EnBW …
/// Eigene Anbieter (aus anderen Posten) stehen vorne. Nur allgemeine Firmennamen, keine persönlichen Daten.
enum AnbieterVorschlag {
    private static let energie = ["E.ON", "Vattenfall", "EnBW", "Stadtwerke", "Octopus Energy", "Tibber", "LichtBlick",
        "Yello", "E wie einfach", "eprimo", "Polarstern", "Naturstrom", "Ostrom", "Rabot Energy", "RWE", "EWE",
        "Mainova", "N-ERGIE", "SWM", "enercity", "GASAG", "Grünwelt", "ENTEGA", "badenova"]
    private static let versicherer = ["HUK-COBURG", "Allianz", "AXA", "ERGO", "Generali", "DEVK", "R+V", "VHV",
        "LVM", "WGV", "Gothaer", "Zurich", "Provinzial", "Württembergische", "Signal Iduna", "Debeka", "Barmenia",
        "Continentale", "HanseMerkur", "ARAG", "Roland", "CosmosDirekt", "Nürnberger", "Alte Leipziger",
        "Hallesche", "Concordia", "Helvetia", "Baloise", "Itzehoer", "Getsafe", "andsafe", "wefox", "Adam Riese"]
    private static let kfz = ["HUK-COBURG", "ADAC", "Allianz", "HUK24", "DEVK", "Verti", "VHV", "R+V", "AXA",
        "CosmosDirekt", "DA Direkt", "Allsecur", "WGV", "LVM", "Generali", "Itzehoer"]
    private static let krankenkassen = ["Techniker", "AOK", "Barmer", "DAK", "IKK classic", "KKH", "hkk", "HEK",
        "Debeka", "Allianz", "Signal Iduna"]
    private static let telefon = ["Telekom", "Vodafone", "O2", "1&1", "congstar", "freenet", "fraenk", "Aldi Talk",
        "blau", "winSIM", "Lidl Connect", "PYUR", "NetCologne", "M-net", "Deutsche Glasfaser", "Starlink"]
    private static let banken = ["Sparkasse", "Volksbank", "ING", "DKB", "Commerzbank", "comdirect", "Deutsche Bank",
        "Postbank", "N26", "Consorsbank", "Targobank", "Santander", "HypoVereinsbank", "C24"]
    private static let autobanken = ["VW Bank", "BMW Bank", "Mercedes-Benz Bank", "Toyota Financial Services",
        "Santander", "Bank11", "Audi Bank", "Ayvens", "Hyundai Capital", "Renault Bank"]
    private static let fitness = ["FitX", "McFit", "clever fit", "Urban Sports Club", "EGYM Wellpass", "John Reed",
        "Fitness First", "Kieser"]

    /// Reihenfolge zählt: spezifische Zwecke zuerst („Kfz-Versicherung“ vor „Versicherung“).
    private static let gruppen: [([String], [String])] = [
        (["kfzversicherung", "kfzhaftpflicht", "autoversicherung", "motorradversicherung", "teilkasko", "vollkasko"], kfz),
        (["krankenkasse", "krankenversicherung", "pflegeversicherung", "zahnzusatz", "krankenzusatz"], krankenkassen),
        (["versicherung", "haftpflicht", "hausrat", "rechtsschutz", "unfall", "berufsunf", "wohngebäude"], versicherer),
        (["strom", "=gas", "gasvertrag", "erdgas", "energie", "fernwärme", "abschlag"], energie),
        (["handy", "mobilfunk", "internet", "=dsl", "festnetz", "telefon", "glasfaser", "router", "=sim"], telefon),
        (["leasing", "autofinanzierung", "autokredit", "fahrzeugfinanzierung"], autobanken),
        (["kredit", "darlehen", "finanzierung", "konto", "kreditkarte", "dispo"], banken),
        (["fitness", "=gym", "studio"], fitness),
    ]

    private static func passt(_ begriff: String, _ v: String) -> Bool {
        if begriff.hasPrefix("=") {
            return " \(v) ".contains(" \(KategorieErkennung.vereinheitlicht(String(begriff.dropFirst()))) ")
        }
        return v.replacingOccurrences(of: " ", with: "").contains(KategorieErkennung.vereinheitlicht(begriff)
            .replacingOccurrences(of: " ", with: ""))
    }

    /// Bekannte Anbieter für diese Bezeichnung (leer, wenn nichts passt).
    static func bekannte(fuer name: String) -> [String] {
        let v = KategorieErkennung.vereinheitlicht(name)
        guard !v.isEmpty else { return [] }
        return gruppen.first { gruppe in gruppe.0.contains { passt($0, v) } }?.1 ?? []
    }

    /// Knöpfe unter „Anbieter“: eigene Anbieter mit gleicher Kategorie bzw. gleichem Zweck zuerst, dann bekannte.
    /// Beim Tippen (`eingabe`) nur passende – ist der Anbieter schon vollständig eingetragen, keine.
    static func knoepfe(name: String, kategorie: Kategorie, eingabe: String, posten: [Posten],
                        ohne id: UUID? = nil, anzahl: Int = 5) -> [String] {
        let e = KategorieErkennung.vereinheitlicht(eingabe)
        guard !e.isEmpty || !KategorieErkennung.vereinheitlicht(name).isEmpty else { return [] }
        let bekannt = bekannte(fuer: name)
        let eigene = posten
            .filter { $0.id != id && !$0.anbieter.isEmpty && $0.art == .ausgabe }
            .filter { p in
                let a = KategorieErkennung.vereinheitlicht(p.anbieter)
                return (p.kategorie == kategorie && kategorie != .sonstiges) || bekannt.contains { KategorieErkennung.vereinheitlicht($0) == a }
            }
            .map(\.anbieter)
        var liste: [String] = []
        var gesehen = Set<String>()
        for a in eigene + bekannt {
            let key = KategorieErkennung.vereinheitlicht(a)
            if gesehen.insert(key).inserted { liste.append(a) }
        }
        guard !e.isEmpty else { return Array(liste.prefix(anzahl)) }
        let kompakt = e.replacingOccurrences(of: " ", with: "")
        let beginnt: (String) -> Bool = {
            KategorieErkennung.vereinheitlicht($0).replacingOccurrences(of: " ", with: "").hasPrefix(kompakt)
        }
        // Passt nichts zur Bezeichnung, in allen bekannten Anbietern suchen.
        var treffer = liste.filter(beginnt)
        if treffer.isEmpty {
            let alle = posten.map(\.anbieter).filter { !$0.isEmpty } + gruppen.flatMap { $0.1 }
            for a in alle where beginnt(a) && !treffer.contains(a) { treffer.append(a) }
        }
        if treffer.contains(where: { KategorieErkennung.vereinheitlicht($0) == e }) { return [] }
        return Array(treffer.prefix(anzahl))
    }
}

// MARK: - Wechsel-Wecker

extension Posten {
    /// Typische Verträge, bei denen sich ein Anbietervergleich lohnt.
    var istTypischWechselbar: Bool {
        guard art == .ausgabe, !istEinmalig else { return false }
        if kategorie == .kommunikation || kategorie == .versicherungen { return true }
        if KategorieErkennung.istEnergie(name) || KategorieErkennung.istEnergie(anbieter) { return true }
        let n = (name + " " + anbieter).lowercased()
        return ["internet", "dsl", "handy", "mobilfunk", "versicherung", "kfz-vers"]
            .contains { n.contains($0) }
    }

    /// Verträge mit typischer Mindestlaufzeit (Handy, Internet, Strom, Gas). Versicherungen verlängern sich jährlich –
    /// bei ihnen fragt die Checkliste nicht nach einer Mindestlaufzeit.
    var hatTypischeMindestlaufzeit: Bool {
        guard art == .ausgabe, !istEinmalig, kategorie != .versicherungen else { return false }
        if kategorie == .kommunikation || KategorieErkennung.istEnergie(name) || KategorieErkennung.istEnergie(anbieter) {
            return true
        }
        let n = (name + " " + anbieter).lowercased()
        return !n.contains("versicherung") && ["internet", "dsl", "handy", "mobilfunk"].contains { n.contains($0) }
    }

    var bindungIndex: Int? { bindungBis.flatMap { Monate.index(schluessel: $0) } }

    var wechselWeckerAktiv: Bool {
        wechselWecker ?? (istTypischWechselbar || bindungBis != nil || kuendigungsfrist != nil)
    }

    /// Nächster Monat (Index), in dem ein nicht-monatlicher Posten fällig wird.
    func naechsteFaelligkeit(ab jetzt: Int) -> Int? {
        guard !faelligeMonate.isEmpty else { return nil }
        return (jetzt...(jetzt + 24)).first { i in
            let t = Monate.ausIndex(i)
            return istFaellig(jahr: t.jahr, monat: t.monat)
        }
    }

    /// Grund für einen Vergleich jetzt – oder `nil`, wenn gerade nichts zu tun ist.
    /// Jahresverträge: in den zwei Monaten vor der Verlängerung (dann gilt oft noch die Kündigungsfrist).
    /// Monatliche Verträge: wenn seit über 12 Monaten nicht verglichen.
    func wechselGrund(jetzt: Int) -> String? {
        guard wechselWeckerAktiv, aktiv, ersetztDurch == nil, !istAbgelaufen(jahr: Monate.ausIndex(jetzt).jahr,
                                                                                monat: Monate.ausIndex(jetzt).monat) else { return nil }
        let geprueft = geprueftAm.flatMap { Monate.index(schluessel: $0) }
        // Kündigungsfrist bekannt: in den zwei Monaten vor dem letzten Kündigungstag erinnern.
        if kuendigungsfrist != nil, rhythmus != .monatlich || (bindungIndex ?? Int.min) >= jetzt {
            guard let k = kuendigungsTermin(ab: jetzt), k.stichtag - jetzt <= 2 else { return nil }
            if let g = geprueft, g > k.stichtag - 6 { return nil }
            let bis = k.stichtag == jetzt ? "Nur noch diesen Monat: kündigen bis \(Monate.monatsende(index: k.stichtag))"
                                          : "Kündigen bis \(Monate.monatsende(index: k.stichtag))"
            if let b = bindungIndex, b >= jetzt {
                return "Mindestlaufzeit endet im \(Monate.titel(index: b)). \(bis) – oder vorher vergleichen und neu verhandeln."
            }
            return "Verlängert sich im \(Monate.titel(index: k.letzterMonat + 1)). \(bis), sonst läuft der Vertrag weiter."
        }
        // Vertragsbindung: kurz vor dem Ende erinnern – vorher bringt ein Vergleich nichts.
        if let b = bindungIndex, b >= jetzt {
            guard b - jetzt <= 2 else { return nil }
            if let g = geprueft, g > b - 6 { return nil }
            return "Vertragsbindung endet im \(Monate.titel(index: b)) – jetzt vergleichen oder neu verhandeln. Danach ist der Vertrag meist monatlich kündbar."
        }
        if rhythmus != .monatlich {
            guard let naechste = naechsteFaelligkeit(ab: jetzt) else { return nil }
            guard naechste - jetzt <= 2 else { return nil }
            if let g = geprueft, g > naechste - 6 { return nil }
            return "Verlängert sich im \(Monate.name(Monate.ausIndex(naechste).monat)) – jetzt vergleichen, solange du noch kündigen kannst."
        }
        let basis = geprueft ?? bindungIndex ?? seitIndex
        guard let b = basis else { return "Noch nie verglichen – Bestandskunden zahlen oft mehr als Neukunden." }
        guard jetzt - b >= 12 else { return nil }
        return "Seit über einem Jahr nicht verglichen."
    }
}

// MARK: - Kündigungsfrist

extension Posten {
    /// Nächster Kündigungstermin ab `jetzt`: `stichtag` = Monat, an dessen Ende die Kündigung beim Anbieter
    /// sein muss; `letzterMonat` = letzter bezahlter Monat, wenn dann gekündigt wird.
    /// Nur mit Kündigungsfrist und bei Verträgen, die sich verlängern (Bindung oder nicht-monatlicher Rhythmus).
    func kuendigungsTermin(ab jetzt: Int) -> (stichtag: Int, letzterMonat: Int)? {
        guard let frist = kuendigungsfrist, frist > 0, art == .ausgabe, endetAm == nil, !istEinmalig else { return nil }
        if let b = bindungIndex, b >= jetzt {
            return b - frist >= jetzt ? (b - frist, b) : nil
        }
        // Verlängerung = nächste Zahlung, deren Frist noch nicht verstrichen ist.
        guard rhythmus != .monatlich, let naechste = naechsteFaelligkeit(ab: jetzt + frist + 1) else { return nil }
        return (naechste - 1 - frist, naechste - 1)
    }

    /// Letzter bezahlter Monat, wenn jetzt gekündigt wird: zum nächsten möglichen Termin,
    /// bei Bindung zu deren Ende, bei Jahreszahlungen vor der nächsten Zahlung, sonst ab sofort.
    func letzterMonatNachKuendigung(ab jetzt: Int) -> Int {
        if let k = kuendigungsTermin(ab: jetzt) { return k.letzterMonat }
        // Frist schon verpasst: läuft nach der Bindung noch so lange weiter, wie die Frist dauert.
        if let b = bindungIndex, b >= jetzt { return max(b, jetzt + (kuendigungsfrist ?? 0)) }
        if rhythmus != .monatlich, let naechste = naechsteFaelligkeit(ab: jetzt + 1) { return naechste - 1 }
        return jetzt
    }
}

// MARK: - Abo-Check

extension Posten {
    /// Abos und Mitgliedschaften, die man einmal im Jahr hinterfragen sollte.
    var istAbo: Bool {
        art == .ausgabe && !istEinmalig && gehoertZu == nil && (kategorie == .abos || kategorie == .freizeit)
    }

    var jahresbetrag: Double { Zahl.cent(monatsbetrag * 12) }
}

extension Array where Element == Posten {
    /// Abos, die gerade laufen und noch nicht gekündigt sind – teuerste zuerst.
    func laufendeAbos(jetzt: Int) -> [Posten] {
        let t = Monate.ausIndex(jetzt)
        return filter { $0.istAbo && $0.endetAm == nil && $0.zaehlt(jahr: t.jahr, monat: t.monat) }
            .sorted { $0.jahresbetrag > $1.jahresbetrag }
    }
}

enum AboCheck {
    /// Einmal im Jahr, sobald es mindestens zwei Abos gibt.
    static func faellig(letzterCheck: String?, jetzt: Int, anzahlAbos: Int) -> Bool {
        guard anzahlAbos >= 2 else { return false }
        guard let l = letzterCheck.flatMap({ Monate.index(schluessel: $0) }) else { return true }
        return jetzt - l >= 12
    }
}

// MARK: - Betrag ändert sich ab …

extension Array where Element == Posten {
    /// Lässt den Posten bis zum Vormonat von `abIndex` laufen und legt ab dann einen Nachfolger
    /// mit dem neuen Betrag an. Beginnt der Posten erst zu diesem Zeitpunkt, wird nur der Betrag geändert.
    func mitBetragsaenderung(_ id: UUID, neuerBetrag: Double, abIndex: Int) -> [Posten] {
        guard let i = firstIndex(where: { $0.id == id }) else { return self }
        var liste = self
        var alt = liste[i]
        if let s = alt.seitIndex, s >= abIndex {
            liste[i].betrag = neuerBetrag
            return liste
        }
        var neu = alt
        neu.id = UUID()
        neu.betrag = neuerBetrag
        let t = Monate.ausIndex(abIndex)
        neu.seit = Monate.schluessel(jahr: t.jahr, monat: t.monat)
        neu.ersetztDurch = nil
        neu.gehoertZu = nil
        let v = Monate.ausIndex(abIndex - 1)
        alt.endetAm = Monate.schluessel(jahr: v.jahr, monat: v.monat)
        alt.ersetztDurch = neu.id
        alt.schlussrate = nil
        liste[i] = alt
        liste.insert(neu, at: i + 1)
        // Eine angesparte Schlussrate gehört jetzt zum Nachfolger.
        for j in liste.indices where liste[j].gehoertZu == alt.id {
            liste[j].gehoertZu = neu.id
        }
        return liste
    }
}

struct WechselKandidat: Identifiable {
    var id: UUID { posten.id }
    let posten: Posten
    let grund: String
    /// Erinnerung wegen eines Kündigungstermins (statt nur „mal vergleichen“).
    var kuendigung: Bool { posten.kuendigungsTermin(ab: Monate.aktuellerIndex()) != nil }
}

// MARK: - Einrichtungs-Checkliste

/// Ein offener Punkt, damit alle Berechnungen stimmen.
struct EinrichtungsPunkt: Identifiable {
    enum Aktion {
        case posten(UUID)
        case bereich(Bereich)
        case postenListe(PostenArt)
        case abschluss
    }
    let id: String
    let titel: String
    let text: String
    let knopf: String
    let aktion: Aktion
    /// Darf übersprungen werden (z. B. „hat kein Enddatum“).
    let ueberspringbar: Bool
}

extension Store {
    static let laufzeitHinweise = ["finanz", "financ", "kredit", "leasing", "darlehen", "raten", "ratenkauf"]
    /// Enthalten zwar „finanz“ oder „kredit“, haben aber keine letzte Rate.
    static let keineLaufzeit = ["finanzamt", "kreditkarte", "versicherung", "steuer", "kontoführung"]
        .map(KategorieErkennung.vereinheitlicht)

    func einrichtungsPunkte(ruecklagenkontoAn: Bool, kontoName: String, uebersprungen: Set<String>) -> [EinrichtungsPunkt] {
        var punkte: [EinrichtungsPunkt] = []

        let ohneMonat = daten.posten.ohneFaelligkeitsmonat
        if let erster = ohneMonat.first {
            punkte.append(EinrichtungsPunkt(
                id: "faelligkeit",
                titel: ohneMonat.count == 1 ? "1 Zahlung ohne Fälligkeitsmonat" : "\(ohneMonat.count) Zahlungen ohne Fälligkeitsmonat",
                text: "Als Nächstes: \(erster.anzeigeName). Ohne Monat fehlen sie bei den Fälligkeiten und im Rücklagen-Check.",
                knopf: "Ergänzen",
                aktion: .posten(erster.id),
                ueberspringbar: false))
        }

        for p in daten.posten where p.aktiv && p.art == .ausgabe && p.endetAm == nil && !p.istEinmalig && p.gehoertZu == nil {
            guard p.deutetAufLaufzeit else { continue }
            let id = "laufzeit-\(p.id.uuidString)"
            guard !uebersprungen.contains(id) else { continue }
            punkte.append(EinrichtungsPunkt(
                id: id,
                titel: "„\(p.anzeigeName)“: Wann ist die letzte Rate – und bleibt eine Schlussrate?",
                text: "Mit Enddatum und Schlussrate zeigt dir die App, was am Ende wirklich frei wird.",
                knopf: "Eintragen",
                aktion: .posten(p.id),
                ueberspringbar: true))
        }

        for p in daten.posten where p.aktiv && p.hatTypischeMindestlaufzeit && p.rhythmus == .monatlich
            && p.bindungBis == nil && p.endetAm == nil && p.geprueftAm == nil {
            let id = "bindung-\(p.id.uuidString)"
            guard !uebersprungen.contains(id) else { continue }
            punkte.append(EinrichtungsPunkt(
                id: id,
                titel: "„\(p.anzeigeName)“: Gibt es eine Mindestlaufzeit?",
                text: "Dann erinnert dich der Wechsel-Wecker rechtzeitig vor dem Ende. Keine Bindung? Einfach überspringen.",
                knopf: "Eintragen",
                aktion: .posten(p.id),
                ueberspringbar: true))
        }

        let sparpostenAktiv = daten.posten.filter { $0.aktiv && $0.art == .sparen && !$0.istAbgelaufenHeute }
        // Erreichte Ziele brauchen keine Sparrate mehr.
        if !sparpostenAktiv.isEmpty,
           let z = daten.ziele.first(where: { $0.postenID == nil && $0.anteil(bei: kennzahlen) < 1 }),
           !uebersprungen.contains("ziel-\(z.id.uuidString)") {
            punkte.append(EinrichtungsPunkt(
                id: "ziel-\(z.id.uuidString)",
                titel: "Sparziel „\(z.name)“ mit einem Sparposten verknüpfen",
                text: "Dann wächst der Stand jeden Monat von selbst – kein Nachtragen mehr.",
                knopf: "Ziele öffnen",
                aktion: .bereich(.ziele),
                ueberspringbar: true))
        }

        if ruecklagenkontoAn {
            let sparposten = daten.posten.filter { $0.aktiv && $0.art == .sparen }
            if !sparposten.isEmpty, !sparposten.contains(where: { $0.aufRuecklagenkonto }), !uebersprungen.contains("ruecklagen") {
                punkte.append(EinrichtungsPunkt(
                    id: "ruecklagen",
                    titel: "Welche Sparposten fließen aufs \(kontoName)?",
                    text: "Öffne den Posten und schalte „Fließt aufs \(kontoName)“ ein.",
                    knopf: "Sparen öffnen",
                    aktion: .postenListe(.sparen),
                    ueberspringbar: true))
            }
            if letzterTagesgeldStand() == nil, !uebersprungen.contains("tagesgeld") {
                punkte.append(EinrichtungsPunkt(
                    id: "tagesgeld",
                    titel: "Ersten \(kontoName)-Stand eintragen",
                    text: "Einmal beim Monatsabschluss – danach rechnet die App selbst weiter.",
                    knopf: "Zum Abschluss",
                    aktion: .abschluss,
                    ueberspringbar: true))
            }
        }
        return punkte
    }

    /// Verträge, bei denen jetzt ein Vergleich ansteht. Solange die Checkliste noch nach der
    /// Mindestlaufzeit eines Vertrags fragt, wartet der Wechsel-Check (keine Doppel-Hinweise).
    func wechselKandidaten(uebersprungen: Set<String> = []) -> [WechselKandidat] {
        let jetzt = Monate.aktuellerIndex()
        return daten.posten.compactMap { p in
            let frageOffen = p.hatTypischeMindestlaufzeit && p.rhythmus == .monatlich && p.bindungBis == nil
                && p.endetAm == nil && p.geprueftAm == nil && !uebersprungen.contains("bindung-\(p.id.uuidString)")
            guard !frageOffen else { return nil }
            return p.wechselGrund(jetzt: jetzt).map { WechselKandidat(posten: p, grund: $0) }
        }
    }
}

// MARK: - Schlussrate bei Finanzierungen

/// Wie die Schlussrate einer Finanzierung bezahlt wird.
enum SchlussrateZahlung: Hashable {
    /// Noch nicht eingeplant – die Übersicht warnt.
    case offen
    /// Wird bis zur Fälligkeit über die Rücklagen angespart (verknüpfte einmalige Ausgabe).
    case ansparen
    /// Wird weiterfinanziert: ab dem Fälligkeitsmonat läuft eine neue Monatsrate (verknüpfter Monatsposten).
    case anschluss
}

extension Posten {
    /// Monat, in dem die Schlussrate fällig wird: der Monat nach der letzten Rate.
    var schlussrateIndex: Int? {
        guard schlussrate != nil, let e = endeIndex else { return nil }
        return e + 1
    }

    /// Wie viel man ab `jetzt` monatlich zurücklegen müsste, um die Schlussrate pünktlich zu haben.
    func schlussrateProMonat(ab jetzt: Int) -> Double? {
        guard let betrag = schlussrate, let f = schlussrateIndex else { return nil }
        return Zahl.cent(betrag / Double(max(f - jetzt, 1)))
    }

    /// Die Schlussrate als einmalige Ausgabe, die bis zur Fälligkeit angespart wird.
    func schlussratenPosten(seit: String) -> Posten? {
        guard let betrag = schlussrate, betrag > 0, let f = schlussrateIndex else { return nil }
        let t = Monate.ausIndex(f)
        return Posten(name: "Schlussrate \(name)", art: .ausgabe, kategorie: kategorie, betrag: betrag,
                      rhythmus: .einmalig, tag: tag, monat: t.monat,
                      notiz: "Wird automatisch aus „\(name)“ verwaltet.",
                      aktiv: aktiv, jahr: t.jahr, seit: seit, gehoertZu: id, anbieter: anbieter)
    }

    /// Anschlussfinanzierung: ab dem Monat, in dem die Schlussrate fällig wäre, läuft eine neue Monatsrate.
    /// Dadurch wird nach der letzten Rate nichts „frei“ und die Schlussrate fehlt nicht in der Planung.
    func anschlussPosten(rate: Double) -> Posten? {
        guard let betrag = schlussrate, betrag > 0, rate > 0, let f = schlussrateIndex else { return nil }
        let t = Monate.ausIndex(f)
        return Posten(name: "Anschlussfinanzierung \(name)", art: .ausgabe, kategorie: kategorie, betrag: rate,
                      rhythmus: .monatlich, tag: tag,
                      notiz: "Wird automatisch aus „\(name)“ verwaltet. Sobald die Konditionen feststehen, Rate und letzte Zahlung hier eintragen.",
                      aktiv: aktiv, seit: Monate.schluessel(jahr: t.jahr, monat: t.monat), gehoertZu: id,
                      anbieter: anbieter)
    }
}

// MARK: - Umbuchungen und Girokonto-Vorschau

/// Was in einem Monat zwischen Girokonto und Rücklagenkonto bewegt werden sollte.
struct Umbuchung {
    /// Rücklagen + markierte Sparposten, die aufs Rücklagenkonto gehen.
    let aufsRuecklagenkonto: Double
    /// Fällige Jahres-/Quartals-/Einmalzahlungen, die zurück aufs Girokonto müssen.
    let zurueck: Double
    let zahlungen: [Buchung]

    func text(kontoName: String) -> String {
        var teile: [String] = []
        if aufsRuecklagenkonto > 0 { teile.append("\(aufsRuecklagenkonto.euro) aufs \(kontoName)") }
        if zurueck > 0 {
            let namen = zahlungen.prefix(2)
                .map { b in b.tag.map { "\(b.posten.anzeigeName) am \($0)." } ?? b.posten.anzeigeName }
                .joined(separator: ", ")
            teile.append("\(zurueck.euro) zurück aufs Girokonto (\(namen)\(zahlungen.count > 2 ? " …" : ""))")
        }
        return teile.joined(separator: " · ")
    }
}

/// Hinweis zum Umbuchen, abgestimmt auf einen Dauerauftrag aufs Rücklagenkonto.
struct UmbuchungsHinweis: Equatable {
    enum Dauerauftrag: Equatable {
        /// Läuft und passt (oder es fließt nichts aufs Rücklagenkonto).
        case passt
        /// Noch kein Dauerauftrag – die App schlägt einen vor.
        case einrichten(Double)
        /// Betrag hat sich geändert; `auf` 0 heißt: Dauerauftrag löschen.
        case aendern(von: Double, auf: Double)
    }

    let monatIndex: Int
    let dauerauftrag: Dauerauftrag
    /// Fällige Jahres-/Quartals-/Einmalzahlungen, die zurück aufs Girokonto müssen.
    let zurueck: Double
    let zahlungen: [Buchung]

    static func == (a: Self, b: Self) -> Bool {
        a.monatIndex == b.monatIndex && a.dauerauftrag == b.dauerauftrag && a.zurueck == b.zurueck
    }

    /// Betrag, den der Dauerauftrag nach „Erledigt“ hat (0 = keiner).
    var neuerDauerauftrag: Double? {
        switch dauerauftrag {
        case .passt: return nil
        case .einrichten(let b): return b
        case .aendern(_, let auf): return auf
        }
    }

    func titel(kontoName: String) -> String {
        let monat = Monate.titel(index: monatIndex)
        switch dauerauftrag {
        case .einrichten: return "Umbuchen im \(Monate.name(Monate.ausIndex(monatIndex).monat))"
        case .aendern(_, let auf) where auf < 0.01: return "Dauerauftrag aufs \(kontoName) löschen"
        case .aendern: return "Dauerauftrag ab \(monat) anpassen"
        case .passt: return "Vom \(kontoName) zurückholen"
        }
    }

    func text(kontoName: String) -> String {
        var teile: [String] = []
        switch dauerauftrag {
        case .einrichten(let b):
            teile.append("\(b.euro) im Monat aufs \(kontoName) – am besten als Dauerauftrag zum 1. Läuft er schon mit genau diesem Betrag, sag „Läuft schon“: Dann meldet sich die App nur noch, wenn sich etwas ändert.")
        case .aendern(let von, let auf) where auf < 0.01:
            teile.append("Es fließt nichts mehr aufs \(kontoName) (bisher \(von.euro)).")
        case .aendern(let von, let auf):
            teile.append("Neu \(auf.euro) statt \(von.euro) im Monat aufs \(kontoName).")
        case .passt:
            break
        }
        if zurueck > 0 {
            let namen = zahlungen.prefix(2)
                .map { b in b.tag.map { "\(b.posten.anzeigeName) am \($0)." } ?? b.posten.anzeigeName }
                .joined(separator: ", ")
            let klammer = namen.isEmpty ? "" : " (\(namen)\(zahlungen.count > 2 ? " …" : ""))"
            teile.append("\(zurueck.euro) zurück aufs Girokonto\(klammer).")
        }
        return teile.joined(separator: " ")
    }

    /// Kurzform für die Mitteilung am Monatsersten.
    func kurztext(kontoName: String) -> String {
        var teile: [String] = []
        switch dauerauftrag {
        case .einrichten(let b): teile.append("\(b.euro) aufs \(kontoName)")
        case .aendern(_, let auf) where auf < 0.01: teile.append("Dauerauftrag aufs \(kontoName) löschen")
        case .aendern(_, let auf): teile.append("Dauerauftrag auf \(auf.euro) ändern")
        case .passt: break
        }
        if zurueck > 0 { teile.append("\(zurueck.euro) zurück aufs Girokonto") }
        return teile.joined(separator: " · ")
    }
}

extension Array where Element == Posten {
    func umbuchung(jahr: Int, monat: Int) -> Umbuchung? {
        let auf = ruecklagenZufluss(jahr: jahr, monat: monat)
        let zurueck = ruecklagenAbfluss(jahr: jahr, monat: monat)
        guard auf > 0 || zurueck > 0 else { return nil }
        let faellig = buchungen(jahr: jahr, monat: monat)
            .filter { $0.posten.art == .ausgabe && $0.posten.rhythmus != .monatlich }
        return Umbuchung(aufsRuecklagenkonto: auf, zurueck: zurueck, zahlungen: faellig)
    }

    /// Was beim Umbuchen wirklich zu tun ist. Läuft ein Dauerauftrag aufs Rücklagenkonto (`dauerauftrag` > 0),
    /// meldet sich die App nur noch, wenn Geld zurück aufs Girokonto muss oder der Dauerauftrag nicht mehr passt.
    /// Bis zum 10. geht es um diesen Monat, danach nur noch um eine Änderung zum nächsten Monatsersten.
    func umbuchungsHinweis(jahr: Int, monat: Int, tag: Int, dauerauftrag: Double) -> UmbuchungsHinweis? {
        let jetzt = Monate.index(jahr: jahr, monat: monat)
        let laeuft = dauerauftrag >= 0.01
        if tag > 10 {
            guard laeuft else { return nil }
            let n = Monate.ausIndex(jetzt + 1)
            let neu = ruecklagenZufluss(jahr: n.jahr, monat: n.monat)
            guard abs(neu - dauerauftrag) >= 0.01 else { return nil }
            return UmbuchungsHinweis(monatIndex: jetzt + 1, dauerauftrag: .aendern(von: dauerauftrag, auf: neu),
                                     zurueck: 0, zahlungen: [])
        }
        guard let u = umbuchung(jahr: jahr, monat: monat) else {
            guard laeuft else { return nil }
            return UmbuchungsHinweis(monatIndex: jetzt, dauerauftrag: .aendern(von: dauerauftrag, auf: 0),
                                     zurueck: 0, zahlungen: [])
        }
        let auf = u.aufsRuecklagenkonto
        let da: UmbuchungsHinweis.Dauerauftrag
        if !laeuft {
            da = auf > 0 ? .einrichten(auf) : .passt
        } else {
            da = abs(auf - dauerauftrag) < 0.01 ? .passt : .aendern(von: dauerauftrag, auf: auf)
        }
        if da == .passt && u.zurueck <= 0 { return nil }
        return UmbuchungsHinweis(monatIndex: jetzt, dauerauftrag: da, zurueck: u.zurueck, zahlungen: u.zahlungen)
    }

    /// Voraussichtlicher Girokonto-Stand am Ende jedes Tages (Element 0 = Tag 1).
    /// Annahmen: Umbuchung aufs Rücklagenkonto am 1., fällige Jahreszahlungen werden zurückgeholt,
    /// Zahlungen ohne Tag am 1. bzw. Einnahmen ohne Tag am Monatsende, das frei verfügbare Geld
    /// wird gleichmäßig ausgegeben (vorsichtig gerechnet).
    func girokontoVerlauf(jahr: Int, monat: Int, startStand: Double, mitRuecklagenkonto: Bool) -> [Double] {
        let tage = Monate.anzahlTage(jahr: jahr, monat: monat)
        var proTag = [Double](repeating: 0, count: tage + 1)
        for b in buchungen(jahr: jahr, monat: monat) {
            let p = b.posten
            if mitRuecklagenkonto {
                if p.art == .ausgabe && p.rhythmus != .monatlich { continue }
                if p.art == .sparen && p.aufRuecklagenkonto { continue }
            }
            if p.art == .einnahme {
                proTag[b.tag ?? tage] += b.betrag
            } else {
                proTag[b.tag ?? 1] -= b.betrag
            }
        }
        if mitRuecklagenkonto { proTag[1] -= ruecklagenZufluss(jahr: jahr, monat: monat) }
        let alltag = Swift.max(Kennzahlen(posten: self, jahr: jahr, monat: monat).frei, 0) / Double(tage)
        var stand = startStand
        var verlauf: [Double] = []
        for t in 1...tage {
            stand += proTag[t] - alltag
            verlauf.append(Zahl.cent(stand))
        }
        return verlauf
    }
}

/// Tag, an dem das Girokonto laut Plan ins Minus rutscht (tiefster Punkt ab heute).
struct GirokontoEngpass {
    let jahr: Int
    let monat: Int
    let tag: Int
    let stand: Double
    var datumText: String { "\(tag). \(Monate.name(monat))" }
}

extension Store {
    /// Rechnet vom letzten eingetragenen Girokonto-Stand (höchstens 3 Monate alt) bis Ende nächsten Monats
    /// vorwärts und meldet den tiefsten Punkt, falls das Konto ab heute ins Minus rutschen würde.
    func girokontoEngpass(mitRuecklagenkonto: Bool) -> GirokontoEngpass? {
        let jetzt = Monate.aktuellerIndex()
        guard let start = daten.verlauf
            .filter({ $0.kontostand != nil && $0.index < jetzt && $0.index >= jetzt - 3 })
            .max(by: { $0.index < $1.index }) else { return nil }
        let heute = Monate.heute()
        var stand = start.kontostand ?? 0
        var tiefster: GirokontoEngpass?
        for i in (start.index + 1)...(jetzt + 1) {
            let t = Monate.ausIndex(i)
            let verlauf = daten.posten.girokontoVerlauf(jahr: t.jahr, monat: t.monat, startStand: stand,
                                                        mitRuecklagenkonto: mitRuecklagenkonto)
            for (n, s) in verlauf.enumerated() where i >= jetzt && s < 0 {
                if i == jetzt && n + 1 < heute.tag { continue }
                if s < (tiefster?.stand ?? 0) {
                    tiefster = GirokontoEngpass(jahr: t.jahr, monat: t.monat, tag: n + 1, stand: s)
                }
            }
            if tiefster != nil { return tiefster }
            stand = verlauf.last ?? stand
        }
        return nil
    }
}

extension Posten {
    /// Name (oder Notiz) klingt nach Finanzierung, Kredit oder Ratenkauf – dann ist die Laufzeit wichtig.
    var deutetAufLaufzeit: Bool {
        guard art == .ausgabe else { return false }
        let n = KategorieErkennung.vereinheitlicht(name + " " + notiz)
        if Store.keineLaufzeit.contains(where: { n.contains($0) }) { return false }
        return Store.laufzeitHinweise.contains { n.contains($0) }
    }
}

extension Store {
    /// Vorschläge mit Ein-Klick-Annahme für „Gerade wichtig“.
    func vorschlaege(ruecklagenkontoAn: Bool, kontoName: String, uebersprungen: Set<String>) -> [Vorschlag] {
        daten.vorschlaege(jetzt: Monate.aktuellerIndex(),
                          ruecklagenStart: ruecklagenkontoAn ? letzterTagesgeldStand() : nil,
                          kontoName: kontoName, uebersprungen: uebersprungen,
                          mitRuecklagenkonto: ruecklagenkontoAn)
    }
}

// MARK: - Sparziele, die sich selbst fortschreiben

extension Sparziel {
    /// Stand und Rate, wie sie heute sind: Bei verknüpftem Sparposten kommt dessen Rate für jeden Monat
    /// seit `standAm` dazu (Monate, in denen der Posten nicht zählt, bleiben außen vor).
    func aktualisiert(posten: [Posten], jetzt: Int) -> Sparziel {
        guard let pid = postenID, let p = posten.first(where: { $0.id == pid }) else { return self }
        var z = self
        let t = Monate.ausIndex(jetzt)
        z.monatlich = p.zaehlt(jahr: t.jahr, monat: t.monat) ? Zahl.cent(p.monatsbetrag) : 0
        if let s = standAm.flatMap({ Monate.index(schluessel: $0) }), jetzt > s {
            for i in (s + 1)...jetzt {
                let m = Monate.ausIndex(i)
                if p.zaehlt(jahr: m.jahr, monat: m.monat) { z.stand += p.monatsbetrag }
            }
        }
        z.stand = Zahl.cent(z.stand)
        z.standAm = Monate.schluessel(jahr: t.jahr, monat: t.monat)
        return z
    }
}

extension Store {
    /// Ziel mit heutigem Stand (für Anzeige und Editor).
    func aktuell(_ ziel: Sparziel) -> Sparziel {
        ziel.aktualisiert(posten: daten.posten, jetzt: Monate.aktuellerIndex())
    }
}
