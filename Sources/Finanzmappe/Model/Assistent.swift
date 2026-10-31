import Foundation

// MARK: - Kategorie automatisch erkennen

/// Schlägt anhand des Namens eine Kategorie vor („Netflix“ → Abos, „Stadtwerke“ → Wohnen …).
enum KategorieErkennung {
    /// Reihenfolge ist wichtig: spezifischere Begriffe zuerst (z. B. „KFZ-Versicherung“ → Mobilität).
    private static let regeln: [(Kategorie, [String])] = [
        (.gehalt, ["gehalt", "lohn", "bonus", "weihnachtsgeld", "urlaubsgeld", "rente", "kindergeld"]),
        (.sparen, ["sparplan", "etf", "depot", "bauspar", "lbs", "tagesgeld", "rücklage", "ruecklage",
                   "notgroschen", "smartvermögen", "vermögenswirksam", "vwl", "altersvorsorge"]),
        (.mobilitaet, ["kfz", "auto", "tanken", "sprit", "adac", "leasing", "stellplatz", "garage", "parken",
                       "deutschlandticket", "bahn", "öpnv", "bvg", "mvg", "hvv", "tüv", "werkstatt", "reifen"]),
        (.gebuehren, ["gez", "rundfunk", "grundsteuer", "hundesteuer", "kontoführung", "kontofuehrung", "gebühr"]),
        (.versicherungen, ["versicherung", "haftpflicht", "hausrat", "allianz", "huk", "ergo", "axa", "generali",
                           "debeka", "signal iduna", "rechtsschutz", "berufsunfähigkeit", "zahnzusatz"]),
        (.kommunikation, ["handy", "mobilfunk", "telekom", "vodafone", "o2", "1&1", "congstar", "internet",
                          "dsl", "festnetz", "glasfaser", "telefon"]),
        (.abos, ["netflix", "spotify", "disney", "prime", "apple one", "apple music", "icloud", "youtube",
                 "dazn", "sky", "audible", "cookidoo", "chatgpt", "adobe", "microsoft", "xbox", "playstation",
                 "nintendo", "zeitung", "zeitschrift", "abo", "mitgliedschaft"]),
        (.freizeit, ["fitx", "mcfit", "fitness", "gym", "verein", "urban sports", "sport", "kino", "hobby"]),
        (.wohnen, ["miete", "strom", "gas", "stadtwerke", "nebenkosten", "wasser", "heizung", "hausgeld", "wohnung"]),
        (.lebenshaltung, ["lebensmittel", "einkauf", "rewe", "edeka", "aldi", "lidl", "drogerie", "friseur"]),
    ]

    static func vorschlag(fuer name: String) -> Kategorie? {
        let n = name.lowercased()
        guard n.count >= 2 else { return nil }
        // Kurze Begriffe (ETF, GEZ, O2 …) nur als ganzes Wort – sonst wäre „Netflix“ ein ETF.
        let woerterImNamen = Set(n.split(whereSeparator: { !$0.isLetter && !$0.isNumber && $0 != "&" }).map(String.init))
        func passt(_ begriff: String) -> Bool {
            begriff.count <= 3 ? woerterImNamen.contains(begriff) : n.contains(begriff)
        }
        for (kategorie, begriffe) in regeln where begriffe.contains(where: passt) {
            return kategorie
        }
        return nil
    }
}

// MARK: - Wechsel-Wecker

extension Posten {
    /// Typische Verträge, bei denen sich ein Anbietervergleich lohnt.
    var istTypischWechselbar: Bool {
        guard art == .ausgabe, !istEinmalig else { return false }
        if kategorie == .kommunikation || kategorie == .versicherungen { return true }
        let n = name.lowercased()
        return ["strom", "gas", "energie", "internet", "dsl", "handy", "mobilfunk", "versicherung", "kfz-vers"]
            .contains { n.contains($0) }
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
    static let laufzeitHinweise = ["finanz", "kredit", "leasing", "darlehen", "raten", "ratenkauf"]

    func einrichtungsPunkte(ruecklagenkontoAn: Bool, kontoName: String, uebersprungen: Set<String>) -> [EinrichtungsPunkt] {
        var punkte: [EinrichtungsPunkt] = []

        let ohneMonat = daten.posten.ohneFaelligkeitsmonat
        if let erster = ohneMonat.first {
            punkte.append(EinrichtungsPunkt(
                id: "faelligkeit",
                titel: ohneMonat.count == 1 ? "1 Zahlung ohne Fälligkeitsmonat" : "\(ohneMonat.count) Zahlungen ohne Fälligkeitsmonat",
                text: "Als Nächstes: \(erster.name). Ohne Monat fehlen sie im Kalender und im Rücklagen-Check.",
                knopf: "Ergänzen",
                aktion: .posten(erster.id),
                ueberspringbar: false))
        }

        for p in daten.posten where p.aktiv && p.art == .ausgabe && p.endetAm == nil && !p.istEinmalig && p.gehoertZu == nil {
            let n = p.name.lowercased()
            guard Store.laufzeitHinweise.contains(where: { n.contains($0) }) else { continue }
            let id = "laufzeit-\(p.id.uuidString)"
            guard !uebersprungen.contains(id) else { continue }
            punkte.append(EinrichtungsPunkt(
                id: id,
                titel: "„\(p.name)“: Wann ist die letzte Rate – und bleibt eine Schlussrate?",
                text: "Mit Enddatum und Schlussrate zeigt dir die App, was am Ende wirklich frei wird.",
                knopf: "Eintragen",
                aktion: .posten(p.id),
                ueberspringbar: true))
        }

        for p in daten.posten where p.aktiv && p.istTypischWechselbar && p.rhythmus == .monatlich
            && p.bindungBis == nil && p.endetAm == nil && p.geprueftAm == nil {
            let id = "bindung-\(p.id.uuidString)"
            guard !uebersprungen.contains(id) else { continue }
            punkte.append(EinrichtungsPunkt(
                id: id,
                titel: "„\(p.name)“: Gibt es eine Mindestlaufzeit?",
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
            let frageOffen = p.istTypischWechselbar && p.rhythmus == .monatlich && p.bindungBis == nil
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
                      aktiv: aktiv, jahr: t.jahr, seit: seit, gehoertZu: id)
    }

    /// Anschlussfinanzierung: ab dem Monat, in dem die Schlussrate fällig wäre, läuft eine neue Monatsrate.
    /// Dadurch wird nach der letzten Rate nichts „frei“ und die Schlussrate fehlt nicht in der Planung.
    func anschlussPosten(rate: Double) -> Posten? {
        guard let betrag = schlussrate, betrag > 0, rate > 0, let f = schlussrateIndex else { return nil }
        let t = Monate.ausIndex(f)
        return Posten(name: "Anschlussfinanzierung \(name)", art: .ausgabe, kategorie: kategorie, betrag: rate,
                      rhythmus: .monatlich, tag: tag,
                      notiz: "Wird automatisch aus „\(name)“ verwaltet. Sobald die Konditionen feststehen, Rate und letzte Zahlung hier eintragen.",
                      aktiv: aktiv, seit: Monate.schluessel(jahr: t.jahr, monat: t.monat), gehoertZu: id)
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
                .map { b in b.tag.map { "\(b.posten.name) am \($0)." } ?? b.posten.name }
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
                .map { b in b.tag.map { "\(b.posten.name) am \($0)." } ?? b.posten.name }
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
    /// Name klingt nach Finanzierung, Kredit oder Ratenkauf – dann ist die Laufzeit wichtig.
    var deutetAufLaufzeit: Bool {
        guard art == .ausgabe else { return false }
        let n = name.lowercased()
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
