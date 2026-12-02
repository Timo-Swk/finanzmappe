import Foundation

// MARK: - Kontoauszug einlesen (CSV aus dem Online-Banking)
//
// Gedacht für den Sparkassen-Export „Excel (CSV-CAMT V2)“ – V8 und „CSV-MT940“ gehen genauso, weil die Spalten
// über ihre Überschrift gefunden werden (auch die meisten anderen Banken). Eingelesen werden nur gebuchte Umsätze.
// Die Umsätze bleiben lokal in der Finanzmappe-Datei; die App gleicht sie mit den Posten ab:
// bezahlte Posten wiederfinden, neue Beträge und fehlende Abbuchungen melden, nicht eingetragene
// regelmäßige Zahlungen vorschlagen – und beim Monatsabschluss den Kontostand exakt zurückrechnen.

/// Fortlaufende Tagesnummer (Tage seit 1.1.1970) – zum Rechnen mit Daten ohne Zeitzonen.
enum Tage {
    static func nummer(_ jahr: Int, _ monat: Int, _ tag: Int) -> Int {
        let y = monat <= 2 ? jahr - 1 : jahr
        let era = (y >= 0 ? y : y - 399) / 400
        let yoe = y - era * 400
        let mp = (monat + 9) % 12
        let doy = (153 * mp + 2) / 5 + tag - 1
        let doe = yoe * 365 + yoe / 4 - yoe / 100 + doy
        return era * 146097 + doe - 719468
    }

    static func heute() -> Int {
        let h = Monate.heute()
        return nummer(h.jahr, h.monat, h.tag)
    }

    /// Letzter Tag eines Monats (Monatsindex).
    static func monatsende(_ index: Int) -> Int {
        let t = Monate.ausIndex(index)
        return nummer(t.jahr, t.monat, Monate.anzahlTage(jahr: t.jahr, monat: t.monat))
    }

    static func monatsanfang(_ index: Int) -> Int {
        let t = Monate.ausIndex(index)
        return nummer(t.jahr, t.monat, 1)
    }

    /// „15.10.“ bzw. „15.10.2026“.
    static func text(_ n: Int, mitJahr: Bool = false) -> String {
        let t = teile(n)
        let basis = "\(t.tag).\(t.monat)."
        return mitJahr ? basis + String(t.jahr) : basis
    }

    static func teile(_ n: Int) -> (jahr: Int, monat: Int, tag: Int) {
        let z = n + 719468
        let era = (z >= 0 ? z : z - 146096) / 146097
        let doe = z - era * 146097
        let yoe = (doe - doe / 1460 + doe / 36524 - doe / 146096) / 365
        let doy = doe - (365 * yoe + yoe / 4 - yoe / 100)
        let mp = (5 * doy + 2) / 153
        let d = doy - (153 * mp + 2) / 5 + 1
        let m = mp < 10 ? mp + 3 : mp - 9
        return (yoe + era * 400 + (m <= 2 ? 1 : 0), m, d)
    }
}

/// Ein gebuchter Umsatz vom Girokonto.
struct Umsatz: Identifiable, Codable, Hashable {
    /// Fingerabdruck aus Datum, Betrag, Name und Zweck (doppelte Zeilen bekommen „#2“ …).
    var id: String
    /// Buchungstag „2026-10-15“.
    var datum: String
    /// Positiv = Eingang, negativ = Abgang.
    var betrag: Double
    /// Begünstigter bzw. Zahlungspflichtiger.
    var name: String
    var zweck: String
    var buchungstext: String
    var iban: String
    var glaeubigerID: String
    var mandat: String

    init(id: String = "", datum: String, betrag: Double, name: String, zweck: String = "", buchungstext: String = "",
         iban: String = "", glaeubigerID: String = "", mandat: String = "") {
        self.id = id
        self.datum = datum
        self.betrag = betrag
        self.name = name
        self.zweck = zweck
        self.buchungstext = buchungstext
        self.iban = iban
        self.glaeubigerID = glaeubigerID
        self.mandat = mandat
        if id.isEmpty { self.id = fingerabdruck }
    }

    enum CodingKeys: String, CodingKey {
        case id, datum, betrag, name, zweck, buchungstext, iban, glaeubigerID, mandat
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        datum = try c.decodeIfPresent(String.self, forKey: .datum) ?? "2000-01-01"
        betrag = try c.decodeIfPresent(Double.self, forKey: .betrag) ?? 0
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? ""
        zweck = try c.decodeIfPresent(String.self, forKey: .zweck) ?? ""
        buchungstext = try c.decodeIfPresent(String.self, forKey: .buchungstext) ?? ""
        iban = try c.decodeIfPresent(String.self, forKey: .iban) ?? ""
        glaeubigerID = try c.decodeIfPresent(String.self, forKey: .glaeubigerID) ?? ""
        mandat = try c.decodeIfPresent(String.self, forKey: .mandat) ?? ""
        id = try c.decodeIfPresent(String.self, forKey: .id) ?? ""
        if id.isEmpty { id = fingerabdruck }
    }

    var fingerabdruck: String {
        let cent = Int((betrag * 100).rounded())
        return "\(datum)|\(cent)|\(name.prefix(40))|\(zweck.prefix(60))"
    }

    // MARK: Datum

    var teile: (jahr: Int, monat: Int, tag: Int) {
        let t = datum.split(separator: "-").compactMap { Int($0) }
        guard t.count == 3 else { return (2000, 1, 1) }
        return (t[0], t[1], t[2])
    }

    var tagNummer: Int {
        let t = teile
        return Tage.nummer(t.jahr, t.monat, t.tag)
    }

    var monatIndex: Int {
        let t = teile
        return Monate.index(jahr: t.jahr, monat: t.monat)
    }

    static func datum(jahr: Int, monat: Int, tag: Int) -> String {
        Monate.schluessel(jahr: jahr, monat: monat) + (tag < 10 ? "-0\(tag)" : "-\(tag)")
    }

    // MARK: Wer steckt dahinter?

    private static let vermittler = ["paypal", "klarna"]

    /// Zahlung über PayPal & Co. – dann zählt der Händler aus dem Verwendungszweck.
    var ueberVermittler: Bool {
        let n = name.lowercased()
        return Umsatz.vermittler.contains { n.contains($0) }
    }

    /// Der eigentliche Zahlungspartner: bei PayPal der Händler („Ihr Einkauf bei …“), sonst der Name.
    var haendler: String {
        if ueberVermittler,
           let r = zweck.range(of: #"(?i)(einkauf|bestellung|zahlung) bei ([^,]+)"#, options: .regularExpression) {
            let teil = String(zweck[r])
            if let bei = teil.range(of: " bei ", options: .caseInsensitive) {
                let h = teil[bei.upperBound...].trimmingCharacters(in: .whitespaces)
                if !h.isEmpty { return h }
            }
        }
        let n = name.trimmingCharacters(in: .whitespaces)
        if !n.isEmpty { return n }
        return buchungstext.trimmingCharacters(in: .whitespaces)
    }

    /// Woran die App denselben Zahlungspartner wiedererkennt: Mandat (Lastschrift), sonst IBAN, sonst Name.
    var kennung: String {
        if ueberVermittler { return "n:" + KategorieErkennung.vereinheitlicht(haendler) }
        if !mandat.isEmpty { return "m:" + glaeubigerID + "/" + mandat }
        let i = iban.replacingOccurrences(of: " ", with: "").uppercased()
        if i.count >= 15 { return "i:" + i }
        return "n:" + KategorieErkennung.vereinheitlicht(haendler)
    }

    /// Mandat oder IBAN – verlässlich genug, um es sich ohne Namensgleichheit zu merken.
    var hatFesteKennung: Bool { kennung.hasPrefix("m:") || kennung.hasPrefix("i:") }

    /// Lastschrift oder Dauerauftrag (regelmäßig gemeint), keine Kartenzahlung.
    var istLastschriftOderDauerauftrag: Bool {
        let t = buchungstext.lowercased()
        return t.contains("lastschrift") || t.contains("dauerauftrag") || !mandat.isEmpty
    }

    /// Bargeld am Automaten.
    var istBargeld: Bool {
        let t = (buchungstext + " " + name).lowercased()
        return t.contains("bargeld") || t.contains("geldautomat") || t.contains("auszahlung")
    }

    /// Lesbarer Name für einen neuen Posten: „SPOTIFY AB“ → „Spotify“, „Stadtwerke Musterstadt GmbH“ → „Stadtwerke Musterstadt“.
    var schoenerName: String {
        var woerter = haendler
            .replacingOccurrences(of: "//", with: " ")
            .split(separator: " ")
            .map(String.init)
        let zusaetze: Set<String> = ["gmbh", "ag", "ab", "bv", "b.v.", "sa", "s.a.", "se", "kg", "co", "co.", "&", "ltd", "ltd.",
                                     "inc", "inc.", "llc", "sarl", "s.a.r.l.", "gmbh&co", "kgaa", "ev", "e.v.", "e.v", "b.v", "s.a", "s.a.r.l", "mbh", "europe",
                                     "international", "germany", "deutschland", "de", "services"]
        while woerter.count > 1, let letztes = woerter.last,
              zusaetze.contains(letztes.lowercased()) || zusaetze.contains(letztes.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: ",."))) {
            woerter.removeLast()
        }
        woerter = Array(woerter.prefix(4))
        let text = woerter.joined(separator: " ").trimmingCharacters(in: CharacterSet(charactersIn: " ,.-"))
        // Nur Großbuchstaben → normal schreiben (kurze Abkürzungen wie „ADAC“ bleiben).
        if text == text.uppercased(), text.count > 4 {
            return text.lowercased().split(separator: " ").map { w in
                w.count <= 3 ? w.uppercased() : w.prefix(1).uppercased() + w.dropFirst()
            }.joined(separator: " ")
        }
        return text.isEmpty ? "Regelmäßige Zahlung" : text
    }
}

/// Zeitraum, den ein eingelesener Kontoauszug abdeckt (Tagesnummern, einschließlich).
struct AuszugZeitraum: Codable, Hashable {
    var von: Int
    var bis: Int
}

/// Ergebnis des Einlesens einer Datei.
struct Kontoauszug {
    var umsaetze: [Umsatz]
    /// Übersprungen, weil nur vorgemerkt (kommen mit dem nächsten Auszug gebucht).
    var vorgemerkt: Int
    var von: Int
    var bis: Int
}

enum KontoauszugFehler: LocalizedError {
    case unlesbar, keineSpalten, keineUmsaetze

    var errorDescription: String? {
        switch self {
        case .unlesbar: return "Die Datei ließ sich nicht lesen."
        case .keineSpalten: return "In der Datei fehlen Spalten für Buchungstag und Betrag. Nimm im Online-Banking „Exportieren → Excel (CSV-CAMT V2)“."
        case .keineUmsaetze: return "In der Datei stehen keine gebuchten Umsätze."
        }
    }
}

// MARK: - CSV lesen

enum KontoauszugLeser {
    static func lese(_ data: Data) throws -> Kontoauszug {
        guard let text = dekodiere(data) else { throw KontoauszugFehler.unlesbar }
        return try lese(text: text)
    }

    /// UTF-8 (mit oder ohne BOM), sonst Windows-1252/Latin-1 wie bei den Sparkassen.
    static func dekodiere(_ data: Data) -> String? {
        var d = data
        if d.starts(with: [0xEF, 0xBB, 0xBF]) { d = d.dropFirst(3) }
        if let s = String(data: d, encoding: .utf8) { return s }
        if let s = String(data: d, encoding: .windowsCP1252) { return s }
        return String(data: d, encoding: .isoLatin1)
    }

    static func lese(text: String) throws -> Kontoauszug {
        let ersteZeile = text.prefix(4000).split(whereSeparator: { $0 == "\n" || $0 == "\r\n" || $0 == "\r" }).first.map(String.init) ?? ""
        let moeglich: [Character] = [";", "\t", ","]
        let trenner: Character = moeglich.max { a, b in
            ersteZeile.filter { $0 == a }.count < ersteZeile.filter { $0 == b }.count
        } ?? ";"
        let zeilen = zerlege(text, trenner: trenner)

        // Kopfzeile suchen (manche Banken schreiben ein paar Zeilen davor).
        var kopfIndex: Int?
        var spalten = Spalten()
        for (i, z) in zeilen.prefix(30).enumerated() {
            let s = Spalten(kopf: z)
            if s.datum != nil && s.betrag != nil { kopfIndex = i; spalten = s; break }
        }
        guard let kopf = kopfIndex, let sDatum = spalten.datum, let sBetrag = spalten.betrag else {
            throw KontoauszugFehler.keineSpalten
        }

        var umsaetze: [Umsatz] = []
        var vorgemerkt = 0
        var gesehen: [String: Int] = [:]
        func feld(_ z: [String], _ i: Int?) -> String {
            guard let i, i < z.count else { return "" }
            return z[i].trimmingCharacters(in: .whitespacesAndNewlines)
        }
        for z in zeilen.dropFirst(kopf + 1) {
            guard let d = Self.datum(feld(z, sDatum)), let betrag = Zahl.wert(feld(z, sBetrag)) else { continue }
            let info = feld(z, spalten.info).lowercased()
            if info.contains("vorgemerkt") || info.contains("nicht gebucht") { vorgemerkt += 1; continue }
            var u = Umsatz(datum: Umsatz.datum(jahr: d.jahr, monat: d.monat, tag: d.tag),
                           betrag: Zahl.cent(betrag),
                           name: feld(z, spalten.name),
                           zweck: feld(z, spalten.zweck).replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression),
                           buchungstext: feld(z, spalten.text),
                           iban: feld(z, spalten.iban),
                           glaeubigerID: feld(z, spalten.glaeubiger),
                           mandat: feld(z, spalten.mandat))
            let n = (gesehen[u.id] ?? 0) + 1
            gesehen[u.id] = n
            if n > 1 { u.id += "#\(n)" }
            umsaetze.append(u)
        }
        guard !umsaetze.isEmpty else { throw KontoauszugFehler.keineUmsaetze }
        umsaetze.sort { $0.datum < $1.datum }
        let tage = umsaetze.map(\.tagNummer)
        return Kontoauszug(umsaetze: umsaetze, vorgemerkt: vorgemerkt, von: tage.min() ?? 0, bis: tage.max() ?? 0)
    }

    /// „30.10.26“, „30.10.2026“ oder „2026-10-30“.
    static func datum(_ text: String) -> (jahr: Int, monat: Int, tag: Int)? {
        let t = text.trimmingCharacters(in: .whitespaces)
        var j = 0, m = 0, d = 0
        if t.contains("-") {
            let teile = t.prefix(10).split(separator: "-").compactMap { Int($0) }
            guard teile.count == 3 else { return nil }
            (j, m, d) = (teile[0], teile[1], teile[2])
        } else {
            let teile = t.split(separator: ".").compactMap { Int($0.prefix(4)) }
            guard teile.count == 3 else { return nil }
            (d, m, j) = (teile[0], teile[1], teile[2])
            if j < 100 { j += 2000 }
        }
        guard (1...12).contains(m), (1...31).contains(d), j > 1990 else { return nil }
        return (j, m, d)
    }

    /// Zerlegt CSV in Zeilen und Felder (Anführungszeichen, verdoppelte "" und Zeilenumbrüche im Feld).
    static func zerlege(_ text: String, trenner: Character) -> [[String]] {
        var zeilen: [[String]] = []
        var zeile: [String] = []
        var feld = ""
        var inAnf = false
        var vorher: Character? = nil
        for c in text {
            if inAnf {
                if c == "\"" {
                    inAnf = false
                } else {
                    feld.append(c)
                }
            } else if c == "\"" {
                // "" innerhalb eines Felds = ein Anführungszeichen
                if vorher == "\"" { feld.append("\"") }
                inAnf = true
            } else if c == trenner {
                zeile.append(feld)
                feld = ""
            } else if c == "\n" || c == "\r\n" || c == "\r" {
                zeile.append(feld)
                feld = ""
                if zeile.contains(where: { !$0.isEmpty }) { zeilen.append(zeile) }
                zeile = []
            } else {
                feld.append(c)
            }
            vorher = c
        }
        zeile.append(feld)
        if zeile.contains(where: { !$0.isEmpty }) { zeilen.append(zeile) }
        return zeilen
    }

    /// Welche Spalte was enthält – über die Überschrift.
    struct Spalten {
        var datum: Int?
        var betrag: Int?
        var name: Int?
        var zweck: Int?
        var text: Int?
        var iban: Int?
        var glaeubiger: Int?
        var mandat: Int?
        var info: Int?

        init() {}

        init(kopf: [String]) {
            let k = kopf.map(Spalten.normiert)
            func finde(_ genau: [String], _ enthaelt: [String] = [], ohne: [String] = []) -> Int? {
                for g in genau { if let i = k.firstIndex(of: g) { return i } }
                for e in enthaelt {
                    if let i = k.firstIndex(where: { s in s.contains(e) && !ohne.contains { s.contains($0) } }) { return i }
                }
                return nil
            }
            datum = finde(["buchungstag", "buchungsdatum", "datum", "buchung"], ["buchungstag", "datum"], ohne: ["valuta", "wert"])
            betrag = finde(["betrag", "betrageur", "betragineur", "umsatz", "umsatzineur"], ["betrag"], ohne: ["ursprung", "auslagen"])
            name = finde(["beguenstigterzahlungspflichtiger", "zahlungsempfaengerin", "name", "empfaenger", "auftraggeber"],
                         ["beguenstigter", "zahlungspflichtig", "empfaenger", "auftraggeber", "name"],
                         ohne: ["iban", "konto", "bic", "blz"])
            zweck = finde(["verwendungszweck"], ["zweck"])
            text = finde(["buchungstext", "umsatzart", "vorgang", "buchungsart", "transaktionstyp"], ["buchungstext", "umsatzart"])
            iban = finde(["kontonummeriban", "iban", "kontonummer"], ["iban"], ohne: ["auftragskonto"])
            glaeubiger = finde([], ["glaeubiger"])
            mandat = finde([], ["mandat"])
            info = finde(["info", "status"])
        }

        static func normiert(_ s: String) -> String {
            var t = s.lowercased()
            for (a, b) in [("ä", "ae"), ("ö", "oe"), ("ü", "ue"), ("ß", "ss")] { t = t.replacingOccurrences(of: a, with: b) }
            return String(t.unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) && $0.isASCII }.map(Character.init))
        }
    }
}

// MARK: - Abgleich mit den Posten

/// Welcher Umsatz zu welchem Posten (und Fälligkeitsmonat) gehört.
struct Abgleich {
    struct Treffer {
        let posten: UUID
        let monat: Int
        /// Sicher genug, um sich den Zahlungspartner am Posten zu merken.
        let lernbar: Bool
    }
    /// Umsatz-ID → Treffer
    var zuordnung: [String: Treffer] = [:]
    /// Posten → Fälligkeitsmonat → Umsatz
    var proPosten: [UUID: [Int: Umsatz]] = [:]
    /// Erkannte Umbuchungen aufs Rücklagenkonto (Umsatz-IDs) – haken die Rücklagenkonto-Sparposten mit ab.
    var umbuchungen: Set<String> = []

    func umsatz(fuer posten: UUID, monat: Int) -> Umsatz? { proPosten[posten]?[monat] }
}

extension Abgleich {
    /// Taucht der Posten überhaupt im Kontoauszug auf? Nur dann sagt sein Fehlen etwas
    /// (bar oder per Kreditkarte Bezahltes steht nie drin).
    func kennt(_ posten: UUID) -> Bool { !(proPosten[posten]?.isEmpty ?? true) }
}

extension AppDaten {
    /// Ist eine geplante Abbuchung schon durch? Steht sie im Kontoauszug, ja. Reicht der Auszug über den geplanten
    /// Tag hinaus und fehlt sie dort (obwohl der Posten sonst drinsteht), ist sie noch offen. Sonst nach Datum.
    /// Fehlt sie nur ganz am Ende des Auszugs (er reicht keine `abbuchungsLuft` Tage über den Termin), kommt sie
    /// meist nur ein paar Tage später (Wochenende, Bankarbeitstag): Dann gilt sie nach dieser Frist wieder nach Datum,
    /// sonst bliebe sie bis zum nächsten Auszug offen (Timo liest ihn einmal im Monat ein, 02.12.2026).
    func istAbgebucht(_ b: Buchung, jahr: Int, monat: Int, abgleich: Abgleich, heute: Int) -> Bool {
        if abgleich.umsatz(fuer: b.posten.id, monat: Monate.index(jahr: jahr, monat: monat)) != nil { return true }
        let tage = Monate.anzahlTage(jahr: jahr, monat: monat)
        let geplant = Tage.nummer(jahr, monat, min(b.tag ?? tage, tage))
        if abgleich.kennt(b.posten.id), abgedeckt(geplant) {
            let luft = AppDaten.abbuchungsLuft(b.posten)
            if abgedeckt(geplant + luft) || heute <= geplant + luft { return false }
        }
        return geplant < heute
    }

    /// So viele Tage darf sich eine Abbuchung verspäten, bevor sie im Kontoauszug als fehlend gilt
    /// (wie bei „Abbuchung fehlt“ in Gerade wichtig).
    static func abbuchungsLuft(_ p: Posten) -> Int { p.rhythmus == .monatlich ? 5 : 10 }
}

extension AppDaten {
    /// Abdeckung aller eingelesenen Auszüge: Ist dieser Tag drin?
    func abgedeckt(_ tag: Int) -> Bool {
        auszuege.contains { $0.von <= tag && tag <= $0.bis }
    }

    /// Letzter Tag, bis zu dem Umsätze eingelesen sind.
    var umsaetzeBis: Int? { auszuege.map(\.bis).max() }

    /// Übernimmt einen eingelesenen Auszug: Was im selben Zeitraum schon da war, wird ersetzt (so zählt nichts doppelt).
    /// Ältere Umsätze als 18 Monate fallen weg. Danach merkt sich jeder sicher gefundene Posten seinen Zahlungspartner.
    mutating func uebernimm(_ a: Kontoauszug) {
        umsaetze.removeAll { u in let n = u.tagNummer; return n >= a.von && n <= a.bis }
        umsaetze += a.umsaetze
        umsaetze.sort { $0.datum < $1.datum }

        // Zeiträume zusammenführen.
        var liste = (auszuege + [AuszugZeitraum(von: a.von, bis: a.bis)]).sorted { $0.von < $1.von }
        var zusammen: [AuszugZeitraum] = []
        for z in liste {
            if let l = zusammen.last, z.von <= l.bis + 1 {
                zusammen[zusammen.count - 1].bis = max(l.bis, z.bis)
            } else {
                zusammen.append(z)
            }
        }
        liste = zusammen
        if let neuestes = liste.map(\.bis).max() {
            let grenze = neuestes - 548
            umsaetze.removeAll { $0.tagNummer < grenze }
            liste = liste.compactMap { z in
                z.bis < grenze ? nil : AuszugZeitraum(von: max(z.von, grenze), bis: z.bis)
            }
        }
        auszuege = liste
        lerneKennungen()
    }

    /// Posten, die sicher wiedergefunden wurden, merken sich den Zahlungspartner (Mandat/IBAN/Name) –
    /// so findet die App sie auch nach einer Preisänderung wieder.
    mutating func lerneKennungen() {
        let a = abgleich()
        var neu: [UUID: (tag: Int, kennung: String)] = [:]
        let nachID = Dictionary(umsaetze.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        for (uid, t) in a.zuordnung where t.lernbar {
            guard let u = nachID[uid] else { continue }
            if let bisher = neu[t.posten], bisher.tag >= u.tagNummer { continue }
            neu[t.posten] = (u.tagNummer, u.kennung)
        }
        for i in posten.indices where posten[i].umsatzKennung == nil {
            if let k = neu[posten[i].id] { posten[i].umsatzKennung = k.kennung }
        }
    }

    /// Bedeutungslose Wörter beim Namensvergleich.
    static let fuellwoerter: Set<String> = [
        "gmbh", "und", "der", "die", "das", "den", "dem", "des", "fur", "von", "mit", "bei", "ein", "eine", "versicherung",
        "beitrag", "rate", "monat", "monatlich", "jahr", "jahrlich", "abo", "kosten", "sparen", "konto", "zahlung", "plus",
        "neu", "alt", "ag", "se", "kg", "ev", "de", "mein", "meine", "online", "service", "gebuhr", "gebuhren", "vertrag",
        "abschlag", "extra", "co", "sonstiges", "statt", "mehr"]

    /// Wörter aus Bezeichnung und Anbieter, an denen sich ein Posten im Kontoauszug erkennen lässt.
    static func suchwoerter(_ p: Posten) -> [String] {
        let v = KategorieErkennung.vereinheitlicht(p.name + " " + p.anbieter)
        var w = v.split(separator: " ").map(String.init).filter { $0.count >= 2 && !fuellwoerter.contains($0) }
        if p.art == .einnahme && p.kategorie == .gehalt { w += ["lohn", "gehalt", "bezuge", "entgelt", "besoldung"] }
        return Array(Set(w))
    }

    /// Bankwörter, die nichts über den Zahlungspartner sagen.
    static let bankwoerter: Set<String> = [
        "lastschrift", "folgelastschrift", "erstlastschrift", "dauerauftrag", "uberweisung", "gutschrift", "kartenzahlung",
        "einkauf", "zahlung", "online", "sepa", "referenz", "mandat", "kunde", "kundennummer", "rechnung", "vertragsnummer"]

    /// Trifft ein Wort aus Bezeichnung/Anbieter den Umsatz? Kurze Wörter nur als ganzes Wort. Außerdem darf ein langes
    /// Wort im Umsatz vorn in einem zusammengesetzten Posten-Wort stecken („Rücklagen“ → „Rücklagenbildung“).
    static func trifft(_ woerter: [String], text: String, kompakt: String) -> Bool {
        let gepolstert = " \(text) "
        if woerter.contains(where: { w in w.count <= 4 ? gepolstert.contains(" \(w) ") : kompakt.contains(w) }) {
            return true
        }
        let lange = woerter.filter { $0.count >= 8 }
        guard !lange.isEmpty else { return false }
        return text.split(separator: " ").contains { u in
            u.count >= 6 && !fuellwoerter.contains(String(u)) && !bankwoerter.contains(String(u))
                && lange.contains { $0.hasPrefix(u) }
        }
    }

    /// Ordnet die eingelesenen Umsätze den Posten zu – je Posten und Fälligkeitsmonat höchstens einer.
    /// Erkannt wird am gemerkten Zahlungspartner, am Namen (Bezeichnung/Anbieter im Umsatz) oder am genauen
    /// Betrag zum geplanten Tag. Rücklagenkonto-Sparposten gelten außerdem als bezahlt, wenn die Umbuchung aufs
    /// Rücklagenkonto im Auszug steht (Betrag wie die Rücklagen des Monats oder wie der bestätigte Dauerauftrag `umbuchung`).
    func abgleich(umbuchung: Double = 0) -> Abgleich {
        guard !umsaetze.isEmpty else { return Abgleich() }
        let kandidaten = posten.filter { $0.aktiv && $0.betrag > 0 }
        let woerter = kandidaten.map { AppDaten.suchwoerter($0) }
        let mitVorgaenger = Set(posten.compactMap(\.ersetztDurch))
        /// Fällig laut Planung – monatliche Ausgaben ohne Vorgänger auch vor `seit`: Meist lief der Vertrag schon,
        /// bevor er in die Finanzmappe kam (sonst würde er im Auszug als „nicht eingeplant“ auftauchen).
        func faellig(_ p: Posten, _ j: Int, _ m: Int) -> Bool {
            if p.istFaellig(jahr: j, monat: m) { return true }
            guard p.art == .ausgabe, p.rhythmus == .monatlich, p.gehoertZu == nil, !mitVorgaenger.contains(p.id),
                  let s = p.seitIndex else { return false }
            return Monate.index(jahr: j, monat: m) < s
        }
        struct Paar { let wert: Double; let u: Int; let p: Int; let monat: Int; let lernbar: Bool }
        var paare: [Paar] = []
        for (ui, u) in umsaetze.enumerated() {
            let t = u.teile
            let mi = Monate.index(jahr: t.jahr, monat: t.monat)
            let un = Tage.nummer(t.jahr, t.monat, t.tag)
            let text = KategorieErkennung.vereinheitlicht(u.haendler + " " + u.zweck + " " + u.buchungstext)
            let kompakt = text.replacingOccurrences(of: " ", with: "")
            let kennung = u.kennung
            let betrag = abs(u.betrag)
            for (pi, p) in kandidaten.enumerated() {
                if (p.art == .einnahme) ? (u.betrag <= 0) : (u.betrag >= 0) { continue }
                var monate = [mi]
                if p.rhythmus != .monatlich || t.tag <= 7 { monate.append(mi - 1) }
                if p.rhythmus != .monatlich || t.tag >= 24 { monate.append(mi + 1) }
                let kenn = p.umsatzKennung != nil && p.umsatzKennung == kennung
                let textTreffer = AppDaten.trifft(woerter[pi], text: text, kompakt: kompakt)
                let abw = abs(betrag - p.betrag) / p.betrag
                let exakt = abs(betrag - p.betrag) < 0.005
                let gehalt = p.art == .einnahme && textTreffer && betrag >= p.betrag * 0.5 && betrag <= p.betrag * 3
                for k in monate {
                    let fm = Monate.ausIndex(k)
                    guard faellig(p, fm.jahr, fm.monat) else { continue }
                    let tage = Monate.anzahlTage(jahr: fm.jahr, monat: fm.monat)
                    let abstand: Int
                    if let tag = p.tag {
                        abstand = abs(un - Tage.nummer(fm.jahr, fm.monat, min(tag, tage)))
                    } else {
                        abstand = k == mi ? 0 : 15
                    }
                    var ok = false
                    var wert = 0.0
                    if kenn { wert += 100; ok = abw <= 1 }
                    if textTreffer && (abw <= 0.5 || gehalt) { wert += 60; ok = true }
                    if exakt && abstand <= 4 { ok = true }
                    // Weit weg vom geplanten Tag nur mit (fast) genauem Betrag – sonst hakt z. B. ein anderer
                    // Apple-Kauf Anfang des Monats schon das Abo vom 23. ab.
                    if abstand > 10 && abw > 0.03 { ok = false }
                    guard ok else { continue }
                    if exakt { wert += 40 } else if abw <= 0.03 { wert += 30 } else if abw <= 0.15 { wert += 15 } else if abw <= 0.5 { wert += 5 }
                    wert -= Double(min(abstand, 20))
                    let lernbar = textTreffer || (exakt && abstand <= 2 && u.hatFesteKennung)
                    paare.append(Paar(wert: wert, u: ui, p: pi, monat: k, lernbar: lernbar))
                }
            }
        }
        paare.sort { $0.wert > $1.wert }
        var ergebnis = Abgleich()
        var belegt = Set<String>()
        for x in paare {
            let u = umsaetze[x.u]
            let p = kandidaten[x.p]
            let schluessel = "\(p.id.uuidString)-\(x.monat)"
            guard ergebnis.zuordnung[u.id] == nil, !belegt.contains(schluessel) else { continue }
            belegt.insert(schluessel)
            ergebnis.zuordnung[u.id] = Abgleich.Treffer(posten: p.id, monat: x.monat, lernbar: x.lernbar)
            ergebnis.proPosten[p.id, default: [:]][x.monat] = u
        }

        // Umbuchung aufs Rücklagenkonto: ein Abgang in Höhe der Rücklagen bzw. des Dauerauftrags – rund eine Woche vor dem Monatsersten
        // (z. B. gleich nach dem Gehalt) bis zum 21. des Monats, am liebsten nah am Monatsersten.
        let rk = posten.filter { $0.aktiv && $0.art == .sparen && $0.aufRuecklagenkonto }
        for k in Set(umsaetze.flatMap { [$0.monatIndex, $0.monatIndex + 1] }).sorted() {
            let t = Monate.ausIndex(k)
            let betraege = [posten.ruecklagenZufluss(jahr: t.jahr, monat: t.monat), umbuchung].filter { $0 >= 1 }
            guard !betraege.isEmpty else { continue }
            let start = Tage.monatsanfang(k)
            let ende = start + 20
            let kandidat = umsaetze.filter { u in
                let n = u.tagNummer
                return u.betrag < 0 && n >= start - 7 && n <= ende && ergebnis.zuordnung[u.id] == nil
                    && !ergebnis.umbuchungen.contains(u.id) && betraege.contains { abs($0 - abs(u.betrag)) <= 1 }
            }.min { abs($0.tagNummer - start) < abs($1.tagNummer - start) }
            guard let u = kandidat else { continue }
            ergebnis.umbuchungen.insert(u.id)
            for p in rk where p.zaehlt(jahr: t.jahr, monat: t.monat) && ergebnis.proPosten[p.id]?[k] == nil {
                ergebnis.proPosten[p.id, default: [:]][k] = u
            }
        }

        // Mehrere Daueraufträge aufs Rücklagenkonto (z. B. einer je Zweck): Was sonst noch an dieselbe IBAN geht,
        // gehört auch zu den Rücklagen.
        var rkKonten = Set(umsaetze.filter { ergebnis.umbuchungen.contains($0.id) && $0.hatFesteKennung }.map(\.kennung))
        for p in rk {
            for u in (ergebnis.proPosten[p.id] ?? [:]).values where u.hatFesteKennung { rkKonten.insert(u.kennung) }
        }
        if !rkKonten.isEmpty {
            for u in umsaetze where u.betrag < 0 && ergebnis.zuordnung[u.id] == nil && rkKonten.contains(u.kennung) {
                ergebnis.umbuchungen.insert(u.id)
            }
        }
        return ergebnis
    }

    /// Vorgänger eines Postens (nach „Neuer Betrag ab …“) samt ihm selbst.
    func kette(_ id: UUID) -> [UUID] {
        var ids = [id]
        var aktuell = id
        while let v = posten.first(where: { $0.ersetztDurch == aktuell }), !ids.contains(v.id) {
            ids.append(v.id)
            aktuell = v.id
        }
        return ids
    }
}

// MARK: - Was der Abgleich findet

/// Ein Posten wurde in einem Monat nicht abgebucht, obwohl er sonst immer im Kontoauszug stand.
struct FehlendeAbbuchung: Identifiable {
    let posten: Posten
    let monat: Int
    /// Letzter Fälligkeitsmonat davor, in dem die Zahlung im Kontoauszug stand.
    var zuletzt: Int? = nil
    var id: String { "auszug-fehlt-\(posten.id.uuidString)-\(Monate.schluessel(index: monat))" }
}

/// Eine Zahlung, die regelmäßig im Kontoauszug steht, aber zu keinem Posten passt.
struct RegelmaessigeZahlung: Identifiable {
    let kennung: String
    let name: String
    /// Vorzeichen wie im Auszug.
    let betrag: Double
    let tag: Int
    /// Monate, in denen sie kam (aufsteigend).
    let monate: [Int]
    var id: String { "auszug-neu-\(kennung)" }
}

extension AppDaten {
    /// Posten, die bisher im Kontoauszug standen, in einem vollständig eingelesenen Monat aber fehlen
    /// (nur der jüngste Fall je Posten, nur in den letzten zwei Monaten). Monatliche ab 5 Tage über dem Tag;
    /// seltene (Quartal, Halbjahr, Jahr) erst, wenn sie beim letzten Mal schon im Auszug standen, mit etwas mehr Luft.
    func fehlendeAbbuchungen(_ a: Abgleich, jetzt: Int) -> [FehlendeAbbuchung] {
        guard let bis = umsaetzeBis else { return [] }
        var liste: [FehlendeAbbuchung] = []
        for p in posten where p.aktiv && p.art != .einnahme && !p.istEinmalig && p.ersetztDurch == nil
            && !(p.art == .sparen && p.aufRuecklagenkonto) {
            let monatlich = p.rhythmus == .monatlich
            let gefunden: [Int] = kette(p.id).flatMap { id -> [Int] in
                guard let t = a.proPosten[id] else { return [] }
                return Array(t.keys)
            }
            guard let erster = gefunden.min() else { continue }
            for k in stride(from: jetzt, through: max(jetzt - 2, erster + 1), by: -1) {
                let t = Monate.ausIndex(k)
                guard p.istFaellig(jahr: t.jahr, monat: t.monat) else { continue }
                let letzterTag = Monate.anzahlTage(jahr: t.jahr, monat: t.monat)
                let tag = min(p.tag ?? (monatlich ? 28 : letzterTag), letzterTag)
                let erwartet = Tage.nummer(t.jahr, t.monat, tag)
                let luft = AppDaten.abbuchungsLuft(p)
                guard erwartet + luft <= bis, abgedeckt(erwartet - 3), abgedeckt(erwartet + luft) else { continue }
                if gefunden.contains(k) { break }
                liste.append(FehlendeAbbuchung(posten: p, monat: k, zuletzt: gefunden.filter { $0 < k }.max()))
                break
            }
        }
        return liste
    }

    /// Umsätze, die zu keinem Posten gehören und keine eigene Umbuchung sind (z. B. aufs Rücklagenkonto oder an den
    /// Kontoinhaber selbst). Bargeld nur auf Wunsch. `eigenerName`: Name des Kontoinhabers;
    /// `ohneBetraege`: Beträge, die schon als Umbuchung bekannt sind.
    func offeneUmsaetze(_ a: Abgleich, eigenerName: String = "", ohneBetraege: [Double] = [],
                        mitBargeld: Bool = false) -> [Umsatz] {
        let eigene = KategorieErkennung.vereinheitlicht(eigenerName).split(separator: " ").map(String.init).filter { $0.count >= 2 }
        func eigeneUmbuchung(_ u: Umsatz) -> Bool {
            let t = KategorieErkennung.vereinheitlicht(u.buchungstext + " " + u.zweck)
            if t.contains("umbuchung") || t.contains("ubertrag") { return true }
            let n = " " + KategorieErkennung.vereinheitlicht(u.name) + " "
            if eigene.count >= 2, eigene.allSatisfy({ n.contains(" \($0) ") }) { return true }
            if u.betrag < 0, ohneBetraege.contains(where: { $0 > 0 && abs($0 - abs(u.betrag)) <= 1 }) { return true }
            return false
        }
        return umsaetze.filter {
            a.zuordnung[$0.id] == nil && !a.umbuchungen.contains($0.id) && (mitBargeld || !$0.istBargeld)
                && abs($0.betrag) >= 1 && !eigeneUmbuchung($0)
        }
    }

    /// Regelmäßige Zahlungen ohne Posten: gleicher Zahlungspartner, (fast) gleicher Betrag, einmal im Monat –
    /// drei Monate hintereinander (bei Lastschrift/Dauerauftrag reichen zwei) und zuletzt nicht länger als einen
    /// Monat her. Eigene Umbuchungen (z. B. aufs Rücklagenkonto) und Bargeld zählen nicht.
    /// `eigenerName`: Name des Kontoinhabers; `ohneBetraege`: Beträge, die schon als Umbuchung bekannt sind.
    func neueRegelmaessige(_ a: Abgleich, jetzt: Int, eigenerName: String = "", ohneBetraege: [Double] = []) -> [RegelmaessigeZahlung] {
        let offen = offeneUmsaetze(a, eigenerName: eigenerName, ohneBetraege: ohneBetraege)
        let gruppen = Dictionary(grouping: offen) { u in
            (u.betrag > 0 ? "+" : "-") + KategorieErkennung.vereinheitlicht(u.haendler)
        }
        var liste: [RegelmaessigeZahlung] = []
        for (_, g) in gruppen {
            guard let letzter = g.max(by: { $0.datum < $1.datum }) else { continue }
            let b = abs(letzter.betrag)
            let passend = g.filter { abs(abs($0.betrag) - b) <= max(1, b * 0.03) }
            let proMonat = Dictionary(grouping: passend, by: \.monatIndex)
            guard proMonat.values.allSatisfy({ $0.count == 1 }) else { continue }
            let monate = proMonat.keys.sorted()
            guard let neuester = monate.last, neuester >= jetzt - 1 else { continue }
            // Lauf aufeinanderfolgender Monate bis zum neuesten.
            var lauf = [neuester]
            while let l = lauf.first, monate.contains(l - 1) { lauf.insert(l - 1, at: 0) }
            let mindestens = letzter.istLastschriftOderDauerauftrag ? 2 : 3
            guard lauf.count >= mindestens else { continue }
            liste.append(RegelmaessigeZahlung(kennung: letzter.kennung, name: letzter.schoenerName, betrag: letzter.betrag,
                                              tag: letzter.teile.tag, monate: lauf))
        }
        return liste.sorted { abs($0.betrag) > abs($1.betrag) }
    }

    /// Ein Vorschlag je Fund aus dem Kontoauszug: neuer Betrag, unbekannte regelmäßige Zahlung (zuordnen oder aufnehmen).
    func auszugVorschlaege(jetzt: Int, eigenerName: String = "", ohneBetraege: [Double] = [],
                           uebersprungen: Set<String> = [], abgleich vorhanden: Abgleich? = nil) -> [Vorschlag] {
        guard !umsaetze.isEmpty else { return [] }
        let a = vorhanden ?? abgleich()
        var liste = neueBetraege(a, jetzt: jetzt) + neueTage(a, jetzt: jetzt)
        for z in neueRegelmaessige(a, jetzt: jetzt, eigenerName: eigenerName, ohneBetraege: ohneBetraege) {
            let betrag = abs(z.betrag)
            let ab = Monate.titel(index: z.monate.first ?? jetzt)
            // Passt ein Posten, der in diesen Monaten nicht gefunden wurde? Dann zuordnen statt neu anlegen.
            let ohneTreffer = posten.filter { p in
                p.aktiv && p.ersetztDurch == nil && !p.istEinmalig && p.rhythmus == .monatlich
                    && (p.art == .einnahme) == (z.betrag > 0) && !(p.art == .sparen && p.aufRuecklagenkonto)
                    && p.betrag > 0
                    && !z.monate.contains { k in kette(p.id).contains { id in a.umsatz(fuer: id, monat: k) != nil } }
                    && abs(p.betrag - betrag) / p.betrag <= 0.15
            }
            if let p = ohneTreffer.min(by: { abs($0.betrag - betrag) < abs($1.betrag - betrag) }) {
                let id = "auszug-zuordnen-\(z.kennung)-\(p.id.uuidString)"
                if !uebersprungen.contains(id) {
                    let pid = p.id
                    let kennung = z.kennung
                    liste.append(Vorschlag(
                        id: id, symbol: "link",
                        titel: "Ist „\(z.name)“ dein Posten „\(p.anzeigeName)“?",
                        text: "Im Kontoauszug steht seit \(ab) jeden Monat \(betrag.euro) an „\(z.name)“, geplant hast du \(p.betrag.euro).",
                        knopf: "Ja, zuordnen",
                        erledigt: "„\(z.name)“ gehört jetzt zu „\(p.anzeigeName)“",
                        hilfe: "Die App erkennt die Zahlung dann künftig als „\(p.anzeigeName)“ – und meldet, wenn sich der Betrag ändert.",
                        anwenden: { d in
                            var d = d
                            for i in d.posten.indices where d.kette(pid).contains(d.posten[i].id) {
                                d.posten[i].umsatzKennung = kennung
                            }
                            return d
                        }))
                    continue
                }
            }
            let einnahme = z.betrag > 0
            var neu = Posten(name: z.name, art: einnahme ? .einnahme : .ausgabe,
                             kategorie: einnahme ? .gehalt : (KategorieErkennung.vorschlag(fuer: z.name) ?? .sonstiges),
                             betrag: betrag, tag: z.tag,
                             seit: Monate.schluessel(index: z.monate.first ?? jetzt))
            neu.umsatzKennung = z.kennung
            neu = neu.bereinigt
            let neuerPosten = neu
            liste.append(Vorschlag(
                id: z.id, symbol: "plus.magnifyingglass",
                titel: einnahme ? "Regelmäßiger Eingang: \(z.name) · \(betrag.euro) im Monat"
                                : "Nicht eingeplant: \(z.name) · \(betrag.euro) im Monat",
                text: "Laut Kontoauszug seit \(ab) jeden Monat um den \(z.tag). – steht noch nicht in deiner Planung.",
                knopf: "Aufnehmen",
                erledigt: "„\(neuerPosten.anzeigeName)“ aufgenommen",
                hilfe: "Legt einen monatlichen Posten an (Kategorie geraten – im Editor änderbar). ⌘Z macht es rückgängig.",
                anwenden: { d in
                    var d = d
                    d.posten.append(neuerPosten)
                    return d
                }))
        }
        // Vorausschau: seltene wiederkehrende Abbuchungen und teure Monate (Model/Vorausschau.swift).
        let offen = offeneUmsaetze(a, eigenerName: eigenerName, ohneBetraege: ohneBetraege, mitBargeld: true)
        liste += selteneVorschlaege(offen.filter { !$0.istBargeld }, abgleich: a, jetzt: jetzt, uebersprungen: uebersprungen)
        liste += teureMonate(offen, jetzt: jetzt, uebersprungen: uebersprungen)
        return liste.filter { !uebersprungen.contains($0.id) }
    }

    /// Monatliche Posten, die laut Kontoauszug regelmäßig an einem ganz anderen Tag abgehen als eingetragen
    /// (die letzten zwei, drei Buchungen alle mindestens 5 Tage daneben, untereinander höchstens 3 Tage auseinander).
    /// Kleine Verschiebungen übers Wochenende lösen nichts aus.
    func neueTage(_ a: Abgleich, jetzt: Int) -> [Vorschlag] {
        var liste: [Vorschlag] = []
        for p in posten where p.aktiv && p.rhythmus == .monatlich && p.ersetztDurch == nil && p.gehoertZu == nil
            && !(p.art == .sparen && p.aufRuecklagenkonto) {
            guard let tag = p.tag, let treffer = a.proPosten[p.id] else { continue }
            let letzte = treffer.keys.sorted().suffix(3).filter { $0 >= jetzt - 3 }
            guard letzte.count >= 2 else { continue }
            var tage: [Int] = []
            var daneben = true
            for k in letzte {
                guard let u = treffer[k] else { continue }
                let m = Monate.ausIndex(k)
                let geplant = Tage.nummer(m.jahr, m.monat, min(tag, Monate.anzahlTage(jahr: m.jahr, monat: m.monat)))
                if abs(u.tagNummer - geplant) < 5 { daneben = false }
                tage.append(u.teile.tag)
            }
            guard daneben, let min = tage.min(), let max = tage.max(), max - min <= 3 else { continue }
            let neuerTag = tage.sorted()[tage.count / 2]
            guard neuerTag != tag else { continue }
            let pid = p.id
            liste.append(Vorschlag(
                id: "auszug-tag-\(p.id.uuidString)-\(neuerTag)", symbol: "calendar",
                titel: "„\(p.anzeigeName)“ geht meist am \(neuerTag). ab, nicht am \(tag).",
                text: "So steht es in den letzten Monaten im Kontoauszug. Mit dem richtigen Tag stimmen Fälligkeiten und Girokonto-Vorschau.",
                knopf: "Tag ändern",
                erledigt: "„\(p.anzeigeName)“ jetzt am \(neuerTag).",
                hilfe: "Trägt den \(neuerTag). als Abbuchungstag ein. ⌘Z macht es rückgängig.",
                anwenden: { d in
                    var d = d
                    if let i = d.posten.firstIndex(where: { $0.id == pid }) { d.posten[i].tag = neuerTag }
                    return d
                }))
        }
        return liste
    }

    /// Ausgaben, die laut Kontoauszug jetzt dauerhaft anders kosten: bei monatlichen zwei gleiche neue Beträge
    /// hintereinander oder ein sauberer Sprung vom geplanten Betrag; bei seltenen Zahlungen reicht eine.
    func neueBetraege(_ a: Abgleich, jetzt: Int) -> [Vorschlag] {
        var liste: [Vorschlag] = []
        for p in posten where p.aktiv && p.art == .ausgabe && !p.istEinmalig && p.ersetztDurch == nil && p.betrag > 0 {
            guard let treffer = a.proPosten[p.id], !treffer.isEmpty else { continue }
            let monate = treffer.keys.sorted()
            guard let k1 = monate.last, k1 >= jetzt - 2, let u1 = treffer[k1] else { continue }
            let neu = abs(u1.betrag)
            guard abs(neu - p.betrag) >= max(0.5, p.betrag * 0.01) else { continue }
            var ab = k1
            if p.rhythmus == .monatlich {
                guard monate.count >= 2, let u0 = treffer[monate[monate.count - 2]] else { continue }
                let vorher = abs(u0.betrag)
                if abs(vorher - neu) < 0.005 {
                    // Zurück bis zum ersten Monat mit dem neuen Betrag.
                    for k in monate.reversed() {
                        guard let u = treffer[k], abs(abs(u.betrag) - neu) < 0.005 else { break }
                        ab = k
                    }
                } else if abs(vorher - p.betrag) >= 0.005 {
                    continue   // schwankt nur (z. B. Handyrechnung nach Verbrauch)
                }
            }
            let id = "auszug-betrag-\(p.id.uuidString)-\(Int((neu * 100).rounded()))"
            let pid = p.id
            let mehr = neu > p.betrag
            liste.append(Vorschlag(
                id: id, symbol: mehr ? "arrow.up.circle" : "arrow.down.circle",
                titel: "„\(p.anzeigeName)“ kostet jetzt \(neu.euro) statt \(p.betrag.euro)",
                text: "So steht es seit \(Monate.titel(index: ab)) im Kontoauszug. Vorschlag: den Betrag ab dann anpassen, damit deine Planung stimmt.",
                knopf: "Anpassen",
                erledigt: "Betrag von „\(p.anzeigeName)“ angepasst",
                hilfe: "Wie „Neuer Betrag ab …“: Der alte Betrag bleibt für die Monate davor stehen. ⌘Z macht es rückgängig.",
                anwenden: { d in
                    var d = d
                    d.posten = d.posten.mitBetragsaenderung(pid, neuerBetrag: neu, abIndex: ab)
                    return d
                }))
        }
        return liste
    }
}

// MARK: - Kontostand zurückrechnen (Monatsabschluss, vor dem Gehalt)

/// Aus dem Stand, den das Online-Banking jetzt zeigt, und den Umsätzen der frisch eingelesenen Datei
/// lässt sich jeder frühere Stand genau zurückrechnen – auch „kurz vor dem Gehalt“, wenn es schon da ist.
struct AuszugRueckrechnung {
    let auszug: Kontoauszug

    /// Stand am Ende von Tag `tag`. `nil`, wenn die Datei nicht bis dahin zurückreicht.
    func stand(jetzt: Double, amEndeVon tag: Int) -> Double? {
        guard auszug.von <= tag + 1 else { return nil }
        let danach = auszug.umsaetze.filter { $0.tagNummer > tag }.reduce(0.0) { $0 + $1.betrag }
        return Zahl.cent(jetzt - danach)
    }

    /// Stand direkt vor einem Eingang (z. B. dem Gehalt): alles danach und der Eingang selbst heraus.
    func standVor(_ u: Umsatz, jetzt: Double) -> Double? {
        guard let s = stand(jetzt: jetzt, amEndeVon: u.tagNummer) else { return nil }
        return Zahl.cent(s - u.betrag)
    }
}

extension AppDaten {
    /// Der Gehaltseingang in einem Zeitraum (Tagesnummern): größter Eingang, der zum Gehaltsposten passt
    /// (gemerkter Zahlungspartner, „Lohn/Gehalt“ o. ä. im Text oder mindestens halb so hoch wie geplant).
    func gehaltImAuszug(_ umsaetze: [Umsatz], von: Int, bis: Int) -> Umsatz? {
        let kandidaten = umsaetze.filter { $0.betrag > 0 && $0.tagNummer >= von && $0.tagNummer <= bis }
        guard !kandidaten.isEmpty else { return nil }
        let ende = Tage.teile(bis)
        let mi = Monate.index(jahr: ende.jahr, monat: ende.monat)
        guard let g = gehaltsposten(jetzt: mi) ?? gehaltsposten(jetzt: mi - 1) else { return nil }
        let woerter = AppDaten.suchwoerter(g)
        func passt(_ u: Umsatz) -> Bool {
            if let k = g.umsatzKennung, k == u.kennung { return true }
            let t = KategorieErkennung.vereinheitlicht(u.haendler + " " + u.zweck + " " + u.buchungstext)
            return AppDaten.trifft(woerter, text: t, kompakt: t.replacingOccurrences(of: " ", with: ""))
        }
        let sicher = kandidaten.filter { passt($0) && $0.betrag >= g.betrag * 0.5 }
        if let u = sicher.max(by: { $0.betrag < $1.betrag }) { return u }
        return kandidaten.filter { $0.betrag >= g.betrag * 0.8 }.max { $0.betrag < $1.betrag }
    }

    /// Schlüssel des geplanten Gehaltstermins nahe einem Tag – wie `VorDemGehalt.schluessel` („2026-10-30“-Form).
    func gehaltsSchluessel(nahe tag: Int) -> String {
        let t = Tage.teile(tag)
        let mi = Monate.index(jahr: t.jahr, monat: t.monat)
        let g = gehaltsposten(jetzt: mi)
        var beste = (abstand: Int.max, index: mi, tag: t.tag)
        for k in (mi - 1)...(mi + 1) {
            let m = Monate.ausIndex(k)
            let tage = Monate.anzahlTage(jahr: m.jahr, monat: m.monat)
            let d = min(g?.tag ?? tage, tage)
            let abstand = abs(Tage.nummer(m.jahr, m.monat, d) - tag)
            if abstand < beste.abstand { beste = (abstand, k, d) }
        }
        return "\(Monate.schluessel(index: beste.index))-\(beste.tag)"
    }

    /// Liegt ein erledigter Gehaltstermin („2026-10-30“) höchstens eine Woche neben diesem Tag?
    static func schonErledigt(_ schluessel: String, nahe tag: Int) -> Bool {
        let t = schluessel.split(separator: "-").compactMap { Int($0) }
        guard t.count == 3 else { return false }
        return abs(Tage.nummer(t[0], t[1], t[2]) - tag) <= 7
    }
}
