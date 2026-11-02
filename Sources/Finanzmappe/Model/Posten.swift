import Foundation

/// Eine regelmäßige oder einmalige Einnahme, Ausgabe oder Sparrate.
struct Posten: Identifiable, Codable, Hashable {
    var id: UUID
    /// Wofür gezahlt wird („Kfz-Versicherung“, „Strom“) – bei eindeutigen Namen auch der Anbieter („Netflix“).
    var name: String
    /// Vertragspartner, nur bei Ausgaben und optional („ADAC“, „E.ON“). Leer = keiner angegeben.
    var anbieter: String
    var art: PostenArt
    var kategorie: Kategorie
    /// Betrag pro Zahlung (bei jährlichen Posten also der Jahresbetrag).
    var betrag: Double
    var rhythmus: Rhythmus
    /// Tag im Monat (1–31). `nil` = kein fester Tag.
    var tag: Int?
    /// Fälligkeitsmonat (1–12) bei nicht-monatlichen Posten; bei Quartal/Halbjahr der erste Monat.
    var monat: Int?
    var notiz: String
    /// Inaktive Posten (z. B. pausierte Abos) zählen nicht in die Summen.
    var aktiv: Bool
    /// Nur bei einmaligen Posten: Jahr der Fälligkeit.
    var jahr: Int?
    /// Ab diesem Monat ("2026-10") zählt der Posten. Bei einmaligen Posten: Beginn des Ansparens.
    var seit: String?
    /// Letzter Monat ("2028-03"), in dem gezahlt wird. `nil` = unbefristet.
    var endetAm: String?
    /// Nur bei Sparposten: Das Geld fließt aufs Rücklagenkonto (z. B. Tagesgeld).
    var aufRuecklagenkonto: Bool
    /// Wurde durch eine Betragsänderung abgelöst (Nachfolger-Posten mit neuem Betrag).
    var ersetztDurch: UUID?
    /// Wann zuletzt ein Anbietervergleich gemacht wurde ("2026-10").
    var geprueftAm: String?
    /// Wechsel-Wecker: `nil` = automatisch je nach Art des Vertrags, sonst ein/aus.
    var wechselWecker: Bool?
    /// Bei Finanzierungen: Restbetrag, der nach der letzten Rate fällig wird.
    var schlussrate: Double?
    /// Mindestlaufzeit/Vertragsbindung bis ("2027-03"). Der Vertrag läuft danach weiter –
    /// es wird nur nicht mehr gebunden (z. B. Handy, Internet, Strom).
    var bindungBis: String?
    /// Automatisch verwalteter Posten (z. B. angesparte Schlussrate) gehört zu diesem Posten.
    var gehoertZu: UUID?
    /// Kündigungsfrist in Monaten vor Ablauf der Bindung bzw. vor der Verlängerung. `nil` = unbekannt.
    var kuendigungsfrist: Int?
    /// Woran die App den Posten im Kontoauszug erkennt (Mandat, IBAN oder Name des Zahlungspartners).
    var umsatzKennung: String?

    init(id: UUID = UUID(),
         name: String,
         art: PostenArt,
         kategorie: Kategorie,
         betrag: Double,
         rhythmus: Rhythmus = .monatlich,
         tag: Int? = nil,
         monat: Int? = nil,
         notiz: String = "",
         aktiv: Bool = true,
         jahr: Int? = nil,
         seit: String? = nil,
         endetAm: String? = nil,
         aufRuecklagenkonto: Bool = false,
         ersetztDurch: UUID? = nil,
         geprueftAm: String? = nil,
         wechselWecker: Bool? = nil,
         schlussrate: Double? = nil,
         gehoertZu: UUID? = nil,
         bindungBis: String? = nil,
         kuendigungsfrist: Int? = nil,
         anbieter: String = "",
         umsatzKennung: String? = nil) {
        self.id = id
        self.name = name
        self.anbieter = anbieter
        self.art = art
        self.kategorie = kategorie
        self.betrag = betrag
        self.rhythmus = rhythmus
        self.tag = tag
        self.monat = monat
        self.notiz = notiz
        self.aktiv = aktiv
        self.jahr = jahr
        self.seit = seit
        self.endetAm = endetAm
        self.aufRuecklagenkonto = aufRuecklagenkonto
        self.ersetztDurch = ersetztDurch
        self.geprueftAm = geprueftAm
        self.wechselWecker = wechselWecker
        self.schlussrate = schlussrate
        self.gehoertZu = gehoertZu
        self.bindungBis = bindungBis
        self.kuendigungsfrist = kuendigungsfrist
        self.umsatzKennung = umsatzKennung
    }

    enum CodingKeys: String, CodingKey {
        case id, name, art, kategorie, betrag, rhythmus, tag, monat, notiz, aktiv, jahr, seit, endetAm, aufRuecklagenkonto
        case ersetztDurch, geprueftAm, wechselWecker, schlussrate, gehoertZu, bindungBis, kuendigungsfrist, anbieter, umsatzKennung
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? ""
        art = (try? c.decode(PostenArt.self, forKey: .art)) ?? .ausgabe
        kategorie = (try? c.decode(Kategorie.self, forKey: .kategorie)) ?? .sonstiges
        betrag = try c.decodeIfPresent(Double.self, forKey: .betrag) ?? 0
        rhythmus = (try? c.decode(Rhythmus.self, forKey: .rhythmus)) ?? .monatlich
        tag = try c.decodeIfPresent(Int.self, forKey: .tag)
        monat = try c.decodeIfPresent(Int.self, forKey: .monat)
        notiz = try c.decodeIfPresent(String.self, forKey: .notiz) ?? ""
        aktiv = try c.decodeIfPresent(Bool.self, forKey: .aktiv) ?? true
        jahr = try c.decodeIfPresent(Int.self, forKey: .jahr)
        seit = try c.decodeIfPresent(String.self, forKey: .seit)
        endetAm = try c.decodeIfPresent(String.self, forKey: .endetAm)
        aufRuecklagenkonto = try c.decodeIfPresent(Bool.self, forKey: .aufRuecklagenkonto) ?? false
        ersetztDurch = try c.decodeIfPresent(UUID.self, forKey: .ersetztDurch)
        geprueftAm = try c.decodeIfPresent(String.self, forKey: .geprueftAm)
        wechselWecker = try c.decodeIfPresent(Bool.self, forKey: .wechselWecker)
        schlussrate = try c.decodeIfPresent(Double.self, forKey: .schlussrate)
        gehoertZu = try c.decodeIfPresent(UUID.self, forKey: .gehoertZu)
        bindungBis = try c.decodeIfPresent(String.self, forKey: .bindungBis)
        kuendigungsfrist = try c.decodeIfPresent(Int.self, forKey: .kuendigungsfrist)
        anbieter = try c.decodeIfPresent(String.self, forKey: .anbieter) ?? ""
        umsatzKennung = try c.decodeIfPresent(String.self, forKey: .umsatzKennung)
    }

    static func neu(art: PostenArt) -> Posten {
        Posten(name: "", art: art, kategorie: art.standardKategorie, betrag: 0, tag: 1)
    }

    // MARK: Zeitbezug

    var istEinmalig: Bool { rhythmus == .einmalig }

    /// Monatsindex der Fälligkeit eines einmaligen Postens.
    var faelligIndex: Int? {
        guard istEinmalig, let j = jahr, let m = monat else { return nil }
        return Monate.index(jahr: j, monat: m)
    }

    var seitIndex: Int? { seit.flatMap { Monate.index(schluessel: $0) } }
    var endeIndex: Int? { endetAm.flatMap { Monate.index(schluessel: $0) } }

    /// Über wie viele Monate eine einmalige Ausgabe angespart wird
    /// (vom Ansparbeginn bis vor den Fälligkeitsmonat; mindestens 1).
    var ansparMonate: Int {
        guard let f = faelligIndex else { return 1 }
        let s = seitIndex ?? f
        return max(f - s, 1)
    }

    /// Auf einen Monat heruntergerechneter Betrag.
    var monatsbetrag: Double {
        if istEinmalig {
            return art == .einnahme ? betrag : betrag / Double(ansparMonate)
        }
        return betrag / Double(rhythmus.monate)
    }

    /// Zählt der Posten in diesem Monat zu den monatlichen Kennzahlen?
    func zaehlt(jahr j: Int, monat m: Int) -> Bool {
        guard aktiv else { return false }
        let i = Monate.index(jahr: j, monat: m)
        if istEinmalig {
            guard let f = faelligIndex else { return false }
            if art == .einnahme { return i == f }
            let s = min(seitIndex ?? f, f)
            if s == f { return i == f }
            return i >= s && i < f
        }
        if let s = seitIndex, i < s { return false }
        if let e = endeIndex, i > e { return false }
        return true
    }

    /// Wird in diesem Monat tatsächlich gezahlt?
    func istFaellig(jahr j: Int, monat m: Int) -> Bool {
        let i = Monate.index(jahr: j, monat: m)
        if istEinmalig { return faelligIndex == i }
        if let s = seitIndex, i < s { return false }
        if let e = endeIndex, i > e { return false }
        // Alle 2 Jahre: nur in Jahren im Abstand von 2 zum hinterlegten Fälligkeitsjahr.
        if rhythmus == .zweijaehrlich, let j0 = jahr, (j - j0) % 2 != 0 { return false }
        return rhythmus == .monatlich || faelligeMonate.contains(m)
    }

    /// Einmalig und bereits fällig gewesen, oder Laufzeit vorbei.
    func istAbgelaufen(jahr j: Int, monat m: Int) -> Bool {
        let i = Monate.index(jahr: j, monat: m)
        if let f = faelligIndex { return i > f }
        if let e = endeIndex { return i > e }
        return false
    }

    var istAbgelaufenHeute: Bool {
        let h = Monate.heute()
        return istAbgelaufen(jahr: h.jahr, monat: h.monat)
    }

    /// Fälligkeit unvollständig (Monat bzw. Jahr fehlt).
    var fehltMonat: Bool {
        if istEinmalig || rhythmus == .zweijaehrlich { return monat == nil || jahr == nil }
        return rhythmus != .monatlich && monat == nil
    }

    /// Monate (1–12), in denen der Posten tatsächlich bezahlt wird.
    var faelligeMonate: [Int] {
        if istEinmalig { return monat.map { [$0] } ?? [] }
        guard rhythmus != .monatlich, let start = monat else { return [] }
        return stride(from: 0, to: 12, by: rhythmus.monate)
            .map { ((start - 1 + $0) % 12) + 1 }
            .sorted()
    }

    // MARK: Texte

    var tagText: String {
        guard let tag else { return "ohne festen Tag" }
        return "am \(tag)."
    }

    var faelligkeitText: String {
        var text: String
        switch rhythmus {
        case .monatlich:
            text = "monatlich · " + tagText
        case .einmalig:
            guard let m = monat, let j = jahr else { return "einmalig · Fälligkeit fehlt" }
            let tagTeil = tag.map { "\($0). " } ?? ""
            if istAbgelaufenHeute { return "einmalig · \(tagTeil)\(Monate.titel(jahr: j, monat: m)) · erledigt" }
            text = "einmalig · \(tagTeil)\(Monate.titel(jahr: j, monat: m))"
            if art != .einnahme && ansparMonate > 1 {
                text += " · ansparen über \(ansparMonate) Monate"
            }
            return text
        case .zweijaehrlich:
            guard let m = monat, jahr != nil else { return "alle 2 Jahre · Fälligkeit fehlt" }
            let tagTeil = tag.map { "\($0). " } ?? ""
            text = "alle 2 Jahre · \(tagTeil)\(Monate.name(m))"
            if let n = naechsteFaelligkeit(ab: Monate.aktuellerIndex()) {
                text += " · nächste \(String(Monate.ausIndex(n).jahr))"
            }
        case .jaehrlich:
            guard let m = monat else { return "jährlich · Fälligkeitsmonat fehlt" }
            let tagTeil = tag.map { "\($0). " } ?? ""
            text = "jährlich · \(tagTeil)\(Monate.name(m))"
        default:
            guard monat != nil else { return "\(rhythmus.titel) · Fälligkeitsmonat fehlt" }
            text = "\(rhythmus.titel) · " + faelligeMonate.map { Monate.kurz($0) }.joined(separator: ", ")
        }
        if let s = seitIndex, s > Monate.aktuellerIndex() {
            text += " · ab \(Monate.titel(index: s))"
        }
        if let b = bindungIndex, endeIndex == nil {
            text += b >= Monate.aktuellerIndex() ? " · Bindung bis \(Monate.titel(index: b))" : " · monatlich kündbar"
        }
        if let e = endeIndex {
            if istAbgelaufenHeute {
                text += ersetztDurch != nil ? " · ersetzt durch neuen Betrag" : " · beendet"
            } else {
                text += " · bis \(Monate.titel(index: e))"
            }
        }
        return text
    }

    /// Aufgeräumte Kopie zum Speichern.
    var bereinigt: Posten {
        var p = self
        p.name = p.name.trimmingCharacters(in: .whitespacesAndNewlines)
        p.notiz = p.notiz.trimmingCharacters(in: .whitespacesAndNewlines)
        p.anbieter = p.art == .ausgabe ? p.anbieter.trimmingCharacters(in: .whitespacesAndNewlines) : ""
        // Bei Einnahmen und Sparposten gibt es keine Auswahl – die Kategorie ergibt sich aus der Art.
        if p.art != .ausgabe { p.kategorie = p.art.standardKategorie }
        if p.rhythmus == .monatlich { p.monat = nil }
        if p.art != .sparen { p.aufRuecklagenkonto = false }
        if p.endetAm == nil || p.istEinmalig { p.schlussrate = nil }
        if p.endetAm != nil || p.istEinmalig { p.bindungBis = nil }
        if p.endetAm != nil || p.istEinmalig || p.art != .ausgabe { p.kuendigungsfrist = nil }
        if p.istEinmalig {
            p.endetAm = nil
            if p.seit == nil {
                let h = Monate.heute()
                p.seit = Monate.schluessel(jahr: h.jahr, monat: h.monat)
            }
        } else if p.rhythmus != .zweijaehrlich {
            p.jahr = nil
        }
        return p
    }
}
