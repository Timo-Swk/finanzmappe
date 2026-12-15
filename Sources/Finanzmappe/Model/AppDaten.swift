import Foundation

/// Ein Monat im Verlauf: geplante Werte, bestätigte Buchungen und der echte Kontostand.
struct MonatsEintrag: Identifiable, Codable, Hashable {
    /// Schlüssel im Format "2026-09".
    var id: String
    var einnahmen = 0.0
    var fixkosten = 0.0
    var ruecklagen = 0.0
    var sparen = 0.0
    /// Tatsächlicher Kontostand (Girokonto) am Monatsende (optional, manuell).
    var kontostand: Double? = nil
    /// Stand des Rücklagenkontos (z. B. Tagesgeld) am Monatsende.
    var tagesgeld: Double? = nil
    var notiz = ""
    /// Früher abgehakte Buchungen (Abhaken gibt es nicht mehr) – bleibt nur für ältere Dateien erhalten.
    var bestaetigt: [UUID] = []
    var abgeschlossen = false
    /// Von der App automatisch abgeschlossen (nicht von Hand).
    var automatisch = false
    /// Was beim Monatsabschluss gerechnet und umgebucht wurde – nur zum Nachlesen im Verlauf.
    var abschlussInfo: AbschlussInfo? = nil

    init(id: String) {
        self.id = id
    }

    enum CodingKeys: String, CodingKey {
        case id, einnahmen, fixkosten, ruecklagen, sparen, kontostand, tagesgeld, notiz, bestaetigt, abgeschlossen, automatisch
        case abschlussInfo
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        einnahmen = try c.decodeIfPresent(Double.self, forKey: .einnahmen) ?? 0
        fixkosten = try c.decodeIfPresent(Double.self, forKey: .fixkosten) ?? 0
        ruecklagen = try c.decodeIfPresent(Double.self, forKey: .ruecklagen) ?? 0
        sparen = try c.decodeIfPresent(Double.self, forKey: .sparen) ?? 0
        kontostand = try c.decodeIfPresent(Double.self, forKey: .kontostand)
        tagesgeld = try c.decodeIfPresent(Double.self, forKey: .tagesgeld)
        notiz = try c.decodeIfPresent(String.self, forKey: .notiz) ?? ""
        bestaetigt = try c.decodeIfPresent([UUID].self, forKey: .bestaetigt) ?? []
        abgeschlossen = try c.decodeIfPresent(Bool.self, forKey: .abgeschlossen) ?? false
        automatisch = try c.decodeIfPresent(Bool.self, forKey: .automatisch) ?? false
        abschlussInfo = try? c.decodeIfPresent(AbschlussInfo.self, forKey: .abschlussInfo)
    }

    mutating func uebernehme(_ k: Kennzahlen) {
        einnahmen = k.einnahmen
        fixkosten = k.fixkosten
        ruecklagen = k.ruecklagen
        sparen = k.sparen
    }

    var ausgaben: Double { fixkosten + ruecklagen }
    var frei: Double { Zahl.cent(einnahmen - fixkosten - ruecklagen - sparen) }

    var index: Int { Monate.index(jahr: jahr, monat: monat) }
    var jahr: Int { teile.jahr }
    var monat: Int { teile.monat }

    private var teile: (jahr: Int, monat: Int) {
        let t = id.split(separator: "-").compactMap { Int($0) }
        let jahr = t.first ?? 2026
        let monat = t.count > 1 ? t[1] : 1
        return (jahr, monat)
    }

    var datum: Date { Monate.datum(jahr: jahr, monat: monat) }
    var titel: String { Monate.titel(jahr: jahr, monat: monat) }

    static func schluessel(jahr: Int, monat: Int) -> String {
        "\(jahr)-" + (monat < 10 ? "0\(monat)" : "\(monat)")
    }

    static func schluessel(fuer datum: Date) -> String {
        let c = Monate.kalender.dateComponents([.year, .month], from: datum)
        return schluessel(jahr: c.year ?? 2026, monat: c.month ?? 1)
    }
}

/// Was beim Monatsabschluss passiert ist: eingetragener Stand, herausgerechnetes Gehalt, Umbuchungen auf Ziele.
/// Wird nur angezeigt (Verlauf → Monat), nie neu verrechnet – so kann nichts doppelt umgebucht werden.
struct AbschlussInfo: Codable, Hashable {
    struct Teil: Codable, Hashable {
        var name: String
        var betrag: Double
    }

    /// Tag des Abschlusses (`Tage`-Nummer).
    var tag: Int
    /// Girokonto-Stand laut Banking-App, wenn die App daraus aufs Monatsende umgerechnet hat.
    var jetzt: Double?
    /// Genau aus dem Kontoauszug zurückgerechnet (sonst nach Plan geschätzt).
    var genau = false
    /// Laut Kontoauszug schon eingegangenes Gehalt, das herausgerechnet wurde.
    var gehalt: Double?
    /// Auf Ziele bzw. Sparposten umgebuchter Rest über dem Puffer.
    var umgebucht: [Teil] = []

    var summeUmgebucht: Double { umgebucht.reduce(0.0) { $0 + $1.betrag } }
}

/// Ein Sparziel, z. B. Notgroschen oder Urlaub.
struct Sparziel: Identifiable, Codable, Hashable {
    var id: UUID
    var name: String
    var symbol: String
    /// Zielbetrag. `nil` = automatisch drei Monatsausgaben (Notgroschen).
    var zielbetrag: Double?
    /// Bereits angespart.
    var stand: Double
    /// Geplante monatliche Sparrate für dieses Ziel.
    var monatlich: Double
    /// Verknüpfter Sparposten: Dessen Rate wächst jeden Monat automatisch auf den Stand.
    var postenID: UUID?
    /// Monat („JJJJ-MM“), zu dem `stand` zuletzt gesetzt bzw. fortgeschrieben wurde (inkl. dessen Rate).
    var standAm: String?
    /// Bis wann das Geld da sein soll („JJJJ-MM“, einschließlich). `nil` = ohne Termin.
    /// Mit Termin rechnet der Ziel-Autopilot die nötige Rate aus.
    var bis: String?
    /// Termin ohne Pflicht (z. B. Sondertilgung): keine feste Sparrate, der Autopilot rührt das Ziel nicht an.
    /// Es bekommt beim Monatsabschluss seinen Monatsanteil bis zum Termin aus dem Übrigen (`verteileMehr`).
    var freiwillig: Bool

    init(id: UUID = UUID(), name: String, symbol: String = "target", zielbetrag: Double?, stand: Double = 0,
         monatlich: Double = 0, postenID: UUID? = nil, standAm: String? = nil, bis: String? = nil,
         freiwillig: Bool = false) {
        self.id = id
        self.name = name
        self.symbol = symbol
        self.zielbetrag = zielbetrag
        self.stand = stand
        self.monatlich = monatlich
        self.postenID = postenID
        self.standAm = standAm
        self.bis = bis
        self.freiwillig = freiwillig
    }

    enum CodingKeys: String, CodingKey {
        case id, name, symbol, zielbetrag, stand, monatlich, postenID, standAm, bis, freiwillig
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? "Ziel"
        symbol = try c.decodeIfPresent(String.self, forKey: .symbol) ?? "target"
        zielbetrag = try c.decodeIfPresent(Double.self, forKey: .zielbetrag)
        stand = try c.decodeIfPresent(Double.self, forKey: .stand) ?? 0
        monatlich = try c.decodeIfPresent(Double.self, forKey: .monatlich) ?? 0
        postenID = try c.decodeIfPresent(UUID.self, forKey: .postenID)
        standAm = try c.decodeIfPresent(String.self, forKey: .standAm)
        bis = try c.decodeIfPresent(String.self, forKey: .bis)
        freiwillig = try c.decodeIfPresent(Bool.self, forKey: .freiwillig) ?? false
    }

    var bisIndex: Int? { bis.flatMap { Monate.index(schluessel: $0) } }

    static func notgroschen() -> Sparziel {
        Sparziel(name: "Notgroschen", symbol: "shield.lefthalf.filled", zielbetrag: nil)
    }

    /// Zielbetrag; beim automatischen Ziel drei Monatsausgaben.
    func ziel(bei k: Kennzahlen) -> Double {
        zielbetrag ?? Zahl.cent(k.ausgaben * 3)
    }

    func anteil(bei k: Kennzahlen) -> Double {
        let z = ziel(bei: k)
        guard z > 0 else { return 0 }
        return min(max(stand / z, 0), 1)
    }

    /// Monate bis zum Ziel bei gegebener Rate; `nil`, wenn ohne Rate nicht erreichbar.
    func monateBisZiel(bei k: Kennzahlen) -> Int? {
        let rest = ziel(bei: k) - stand
        if rest <= 0 { return 0 }
        guard monatlich > 0 else { return nil }
        return Int((rest / monatlich).rounded(.up))
    }
}

/// Alles, was die App speichert.
struct AppDaten: Codable, Equatable {
    var version: Int
    var posten: [Posten]
    var verlauf: [MonatsEintrag]
    var ziele: [Sparziel]
    /// Zeitpunkt der letzten Änderung.
    var geaendert: Date
    /// Eingelesene Umsätze vom Girokonto (Kontoauszug, nur lokal gespeichert, höchstens 18 Monate).
    var umsaetze: [Umsatz] = []
    /// Welche Zeiträume die eingelesenen Kontoauszüge abdecken.
    var auszuege: [AuszugZeitraum] = []

    init(posten: [Posten] = [], verlauf: [MonatsEintrag] = [], ziele: [Sparziel] = [], geaendert: Date = Date()) {
        self.version = 2
        self.posten = posten
        self.verlauf = verlauf
        self.ziele = ziele
        self.geaendert = geaendert
    }

    enum CodingKeys: String, CodingKey {
        case version, posten, verlauf, ziele, geaendert, umsaetze, auszuege
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        version = try c.decodeIfPresent(Int.self, forKey: .version) ?? 1
        posten = try c.decodeIfPresent([Posten].self, forKey: .posten) ?? []
        verlauf = try c.decodeIfPresent([MonatsEintrag].self, forKey: .verlauf) ?? []
        ziele = try c.decodeIfPresent([Sparziel].self, forKey: .ziele) ?? []
        geaendert = try c.decodeIfPresent(Date.self, forKey: .geaendert) ?? .distantPast
        umsaetze = try c.decodeIfPresent([Umsatz].self, forKey: .umsaetze) ?? []
        auszuege = try c.decodeIfPresent([AuszugZeitraum].self, forKey: .auszuege) ?? []
    }
}
