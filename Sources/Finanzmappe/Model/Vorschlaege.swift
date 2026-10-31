import Foundation

// MARK: - Mitdenkende Vorschläge mit Ein-Klick-Annahme

/// Ein Vorschlag, den die App von sich aus macht und der sich mit einem Klick übernehmen lässt
/// (und mit ⌘Z zurücknehmen). Erscheint in „Gerade wichtig“; „Nein danke“ blendet ihn dauerhaft aus.
struct Vorschlag: Identifiable {
    let id: String
    let symbol: String
    let titel: String
    let text: String
    let knopf: String
    /// Text für die Hinweisleiste nach dem Übernehmen.
    let erledigt: String
    /// Erklärung am Knopf (sonst die allgemeine).
    var hilfe: String? = nil
    let anwenden: (AppDaten) -> AppDaten
}

extension AppDaten {
    /// Kleinere Beträge sind keinen Hinweis wert.
    static let vorschlagMindestbetrag = 20.0

    /// Alle Vorschläge, die gerade passen – nach Dringlichkeit.
    /// `ruecklagenStart`: letzter bekannter Stand des Rücklagenkontos (`nil` = Rücklagenkonto aus oder unbekannt).
    func vorschlaege(jetzt: Int, ruecklagenStart: (index: Int, stand: Double)?, kontoName: String,
                     uebersprungen: Set<String>, mitRuecklagenkonto: Bool = true,
                     puffer: Double = 0, tag: Int = 1) -> [Vorschlag] {
        var liste: [Vorschlag] = []
        if let start = ruecklagenStart, let v = ruecklageAuffuellen(jetzt: jetzt, start: start, kontoName: kontoName) {
            liste.append(v)
        }
        // Wird das Girokonto knapp, nimmt der Autopilot kein zusätzliches freies Geld – er schichtet nur um.
        let knapp = girokontoEngpass(jetzt: jetzt, tag: tag, mitRuecklagenkonto: mitRuecklagenkonto, puffer: puffer) != nil
        if let v = zielAutopilot(jetzt: jetzt, freiesGeld: !knapp) { liste.append(v) }
        liste += freiwerdendesGeld(jetzt: jetzt)
        liste += sparrateUmleiten(jetzt: jetzt)
        if let v = uebrigesGeld(jetzt: jetzt, mitRuecklagenkonto: mitRuecklagenkonto) { liste.append(v) }
        if let v = pufferRest(jetzt: jetzt, tag: tag, mitRuecklagenkonto: mitRuecklagenkonto, puffer: puffer) {
            liste.append(v)
        }
        return liste.filter { !uebersprungen.contains($0.id) }
    }

    // MARK: Rücklagenkonto reicht nicht

    /// Fehlt laut Prognose Geld für Jahreszahlungen, schlägt die App eine befristete Extra-Sparrate
    /// aufs Rücklagenkonto vor – gerade so hoch, dass jeder Monat im Plus bleibt, und nur so lange wie nötig.
    func ruecklageAuffuellen(jetzt: Int, start: (index: Int, stand: Double), kontoName: String) -> Vorschlag? {
        let prognose = posten.ruecklagenPrognose(startIndex: start.index, startStand: start.stand, bisIndex: jetzt + 12)
        let minus = prognose.monate.filter { $0.stand < 0 && $0.index >= jetzt }
        guard let erster = minus.first, let letzter = minus.last else { return nil }
        // Ab nächstem Monat, passend zur Umbuchung am Monatsanfang – außer es fehlt schon diesen Monat.
        let ab = erster.index > jetzt ? jetzt + 1 : jetzt
        let rate = minus.map { -$0.stand / Double(max($0.index - ab + 1, 1)) }.max() ?? 0
        let gerundet = rate.rounded(.up)
        guard gerundet >= 1 else { return nil }
        let t = Monate.ausIndex(jetzt)
        guard Kennzahlen(posten: posten, jahr: t.jahr, monat: t.monat).frei >= gerundet else { return nil }
        let neu = Posten(name: "Extra-Rücklage", art: .sparen, kategorie: .sparen, betrag: gerundet, tag: 1,
                         notiz: "Von der App vorgeschlagen, damit die Rücklagen für alle Jahreszahlungen reichen.",
                         seit: Monate.schluessel(index: ab),
                         endetAm: Monate.schluessel(index: letzter.index),
                         aufRuecklagenkonto: true)
        let luecke = -(minus.map { $0.stand }.min() ?? 0)
        let dauer = letzter.index == ab ? "im \(Monate.titel(index: ab))" : "von \(Monate.titel(index: ab)) bis \(Monate.titel(index: letzter.index))"
        return Vorschlag(
            id: "vorschlag-ruecklage-\(Monate.schluessel(index: erster.index))",
            symbol: "banknote",
            titel: "\(kontoName) reicht im \(Monate.titel(index: erster.index)) nicht",
            text: "Es fehlen voraussichtlich \(luecke.euroGerundet). Vorschlag: \(dauer) \(gerundet.euroGerundet) im Monat extra aufs \(kontoName).",
            knopf: "Einplanen",
            erledigt: "Extra-Rücklage von \(gerundet.euroGerundet) im Monat eingeplant",
            anwenden: { d in
                var d = d
                d.posten.append(neu)
                return d
            })
    }

    // MARK: Frei werdendes Geld verplanen

    /// Endet eine Zahlung (Finanzierung abbezahlt, Abo gekündigt …), schlägt die App vor, das frei werdende
    /// Geld in die Sparrate zu stecken – bevor es unbemerkt im Alltag verschwindet.
    /// Erscheint im letzten Zahlungsmonat und in den beiden Monaten danach.
    func freiwerdendesGeld(jetzt: Int) -> [Vorschlag] {
        return posten.compactMap { p -> Vorschlag? in
            guard p.aktiv, p.art == .ausgabe, !p.istEinmalig, p.gehoertZu == nil, p.ersetztDurch == nil,
                  let e = p.endeIndex else { return nil }
            let frei = e + 1
            guard frei >= jetzt - 1, frei <= jetzt + 1 else { return nil }
            // Offene Schlussrate oder Anschlussfinanzierung: Hier wird nichts frei (die Übersicht warnt dort).
            if p.schlussrate != nil, !posten.contains(where: { $0.gehoertZu == p.id && $0.istEinmalig }) { return nil }
            if posten.contains(where: { $0.gehoertZu == p.id && !$0.istEinmalig }) { return nil }
            let ab = max(frei, jetzt)
            let t = Monate.ausIndex(ab)
            let verfuegbar = Kennzahlen(posten: posten, jahr: t.jahr, monat: t.monat).frei
            let betrag = min(p.monatsbetrag, verfuegbar).rounded(.down)
            guard betrag >= AppDaten.vorschlagMindestbetrag else { return nil }

            let wann = ab > jetzt ? "ab \(Monate.titel(index: ab))" : "ab sofort"
            let titel = ab > jetzt ? "Ab \(Monate.titel(index: ab)) sind \(betrag.euroGerundet) im Monat frei"
                                   : "\(betrag.euroGerundet) im Monat sind frei geworden"
            let grund = "„\(p.anzeigeName)“ \(ab > jetzt ? "endet" : "ist vorbei")."
            let id = "vorschlag-frei-\(p.id.uuidString)"
            let teile = verteileMehr(betrag, ab: ab, jetzt: jetzt)
            if !teile.isEmpty {
                return mehrSparen(id: id, symbol: "arrow.up.forward.circle", titel: titel, grund: grund, wann: wann,
                                  teile: teile, ab: ab, ohneZiel: ", statt es nebenbei auszugeben", zusatz: "")
            }
            let neu = Posten(name: "Sparen statt \(p.anzeigeName)", art: .sparen, kategorie: .sparen, betrag: betrag,
                             tag: p.tag, seit: Monate.schluessel(jahr: t.jahr, monat: t.monat))
            return Vorschlag(
                id: id, symbol: "arrow.up.forward.circle", titel: titel,
                text: "\(grund) Vorschlag: \(wann) \(betrag.euroGerundet) im Monat sparen, statt es nebenbei auszugeben.",
                knopf: "Sparen",
                erledigt: "Sparrate „\(neu.name)“ angelegt",
                anwenden: { d in
                    var d = d
                    d.posten.append(neu)
                    return d
                })
        }
    }

    // MARK: Übrig gebliebenes Geld

    /// Wächst das Girokonto drei Monate hintereinander, obwohl laut Plan alles verplant ist, bleibt offenbar
    /// regelmäßig Geld übrig. Dann schlägt die App vor, ab nächstem Monat entsprechend mehr zu sparen.
    /// Grundlage sind die Kontostände vom Monatsabschluss. Gerechnet wird gegen den Plan, wie er ab nächstem
    /// Monat gilt – eine schon eingeplante Erhöhung (auch ein übernommener Vorschlag) zählt also schon mit.
    /// „Nein danke“ gilt für das laufende Quartal.
    func uebrigesGeld(jetzt: Int, mitRuecklagenkonto: Bool) -> Vorschlag? {
        var staende: [Int: Double] = [:]
        var umgebucht: [Int: Double] = [:]
        for e in verlauf {
            if let k = e.kontostand { staende[e.index] = k }
            umgebucht[e.index] = e.umgebucht
        }
        let ab = jetzt + 1
        let t = Monate.ausIndex(ab)
        let freiAb = Kennzahlen(posten: posten, jahr: t.jahr, monat: t.monat).frei
        var uebrig: [Double] = []
        for m in (jetzt - 3)...(jetzt - 1) {
            guard let vorher = staende[m - 1], let nachher = staende[m] else { return nil }
            let tm = Monate.ausIndex(m)
            // Ohne Rücklagenkonto sammeln sich die Rücklagen fürs Jahr auf dem Girokonto – das ist kein Überschuss.
            let erwartet = mitRuecklagenkonto ? 0
                : posten.ruecklagenZufluss(jahr: tm.jahr, monat: tm.monat) - posten.ruecklagenAbfluss(jahr: tm.jahr, monat: tm.monat)
            let freiDamals = Kennzahlen(posten: posten, jahr: tm.jahr, monat: tm.monat).frei
            // In Ziele umgebuchte Reste zählen als gewachsen (das Geld war ja übrig).
            uebrig.append(nachher - (vorher - (umgebucht[m - 1] ?? 0)) - erwartet - (freiDamals - freiAb))
        }
        guard let kleinster = uebrig.min() else { return nil }
        let betrag = (kleinster / 10).rounded(.down) * 10
        guard betrag >= AppDaten.vorschlagMindestbetrag, freiAb >= betrag else { return nil }

        let id = "vorschlag-uebrig-\(t.jahr)-q\((t.monat - 1) / 3 + 1)"
        let titel = "Dir bleiben jeden Monat rund \(betrag.euroGerundet) übrig"
        let grund = "Dein Girokonto ist drei Monate in Folge gewachsen, obwohl alles verplant war."
        let wann = "ab \(Monate.titel(index: ab))"
        let teile = verteileMehr(betrag, ab: ab, jetzt: jetzt)
        if !teile.isEmpty {
            return mehrSparen(id: id, symbol: "chart.line.uptrend.xyaxis", titel: titel, grund: grund, wann: wann,
                              teile: teile, ab: ab, ohneZiel: "", zusatz: " Den Dauerauftrag bei der Bank mit anpassen.")
        }
        let neu = Posten(name: "Mehr sparen", art: .sparen, kategorie: .sparen, betrag: betrag, tag: 1,
                         notiz: "Von der App vorgeschlagen: Geld, das laut Kontostand jeden Monat übrig blieb.",
                         seit: Monate.schluessel(index: ab))
        return Vorschlag(
            id: id, symbol: "chart.line.uptrend.xyaxis", titel: titel,
            text: "\(grund) Vorschlag: \(wann) \(betrag.euroGerundet) im Monat fest sparen.",
            knopf: "Sparen",
            erledigt: "Sparrate „\(neu.name)“ angelegt",
            anwenden: { d in
                var d = d
                d.posten.append(neu)
                return d
            })
    }

    // MARK: Rest über dem Girokonto-Puffer

    /// Kleinere Reste lohnen keine Überweisung.
    static let pufferRestMindestbetrag = 50.0

    /// Nach dem Monatsabschluss: Bleibt das Girokonto laut Plan bis Ende nächsten Monats an jedem Tag
    /// über dem Puffer, kann der Rest (auf 10 € abgerundet) einmalig in die Ziele – verteilt wie zusätzliches
    /// Sparen (`verteileMehr`). Übernehmen erhöht den Stand der Ziele und merkt sich die Umbuchung am Monat,
    /// damit Girokonto-Vorschau und Überschuss-Erkennung weiter stimmen. Nur mit Puffer (> 0).
    func pufferRest(jetzt: Int, tag: Int, mitRuecklagenkonto: Bool, puffer: Double) -> Vorschlag? {
        guard puffer > 0, let start = girokontoStart(jetzt: jetzt), start.index == jetzt - 1 else { return nil }
        let tage = girokontoTage(jetzt: jetzt, tag: tag, mitRuecklagenkonto: mitRuecklagenkonto)
        guard let tiefster = tage.map({ $0.stand }).min() else { return nil }
        let betrag = ((tiefster - puffer) / 10).rounded(.down) * 10
        guard betrag >= AppDaten.pufferRestMindestbetrag else { return nil }
        let teile = verteileMehr(betrag, ab: jetzt + 1, jetzt: jetzt, einmalig: true)
        guard !teile.isEmpty else { return nil }
        let summe = teile.reduce(0.0) { $0 + $1.betrag }
        let schluessel = Monate.schluessel(index: start.index)
        let wohin = teile.count == 1 ? "in „\(teile[0].name)“"
            : "aufgeteilt: " + teile.map { "„\($0.name)“ \($0.betrag.euroGerundet)" }.joined(separator: ", ")
        return Vorschlag(
            id: "vorschlag-puffer-\(schluessel)",
            symbol: "arrow.down.to.line",
            titel: "\(summe.euroGerundet) liegen über deinem Puffer",
            text: "Laut Plan bleibt dein Girokonto bis Ende \(Monate.titel(index: jetzt + 1)) über \(puffer.euroGerundet). Vorschlag: \(summe.euroGerundet) einmal umbuchen, \(wohin).",
            knopf: "Umgebucht ✓",
            erledigt: "\(summe.euroGerundet) vom Girokonto umgebucht",
            hilfe: "Heißt: Du hast das Geld überwiesen. Die App zählt es bei deinen Zielen dazu und rechnet beim Girokonto ohne es weiter. ⌘Z macht es rückgängig.",
            anwenden: { d in
                var d = d
                for m in teile {
                    guard let z = m.ziel, let i = d.ziele.firstIndex(where: { $0.id == z.id }) else { continue }
                    var neu = d.ziele[i].aktualisiert(posten: d.posten, jetzt: jetzt)
                    neu.stand = Zahl.cent(neu.stand + m.betrag)
                    neu.standAm = Monate.schluessel(index: jetzt)
                    d.ziele[i] = neu
                }
                if let i = d.verlauf.firstIndex(where: { $0.id == schluessel }) {
                    d.verlauf[i].umgebucht = Zahl.cent(d.verlauf[i].umgebucht + summe)
                }
                return d
            })
    }

    /// Vorschlag „mehr sparen“ für eine oder mehrere Sparraten (Verteilung aus `verteileMehr`).
    private func mehrSparen(id: String, symbol: String, titel: String, grund: String, wann: String,
                            teile: [MehrSparen], ab: Int, ohneZiel: String, zusatz: String) -> Vorschlag {
        let text: String
        let erledigt: String
        if teile.count == 1, let m = teile.first {
            let wozu = m.ziel.map { " – so bist du schneller bei „\($0.name)“" } ?? ohneZiel
            text = "\(grund) Vorschlag: „\(m.posten.anzeigeName)“ \(wann) um \(m.betrag.euroGerundet) erhöhen\(wozu).\(zusatz)"
            erledigt = "„\(m.posten.anzeigeName)“ \(wann) um \(m.betrag.euroGerundet) erhöht"
        } else {
            let liste = teile.map { "„\($0.name)“ +\($0.betrag.euroGerundet)" }.joined(separator: ", ")
            text = "\(grund) Vorschlag: \(wann) mehr sparen – \(liste).\(zusatz)"
            erledigt = "\(teile.count) Sparraten \(wann) erhöht"
        }
        return Vorschlag(
            id: id, symbol: symbol, titel: titel, text: text, knopf: "Mehr sparen", erledigt: erledigt,
            anwenden: { d in
                var d = d
                for m in teile { d.erhoeheSparrate(m.posten.id, um: m.betrag, abIndex: ab) }
                return d
            })
    }

    // MARK: Ziel erreicht → Sparrate umleiten

    /// Ist ein Sparziel mit verknüpftem Sparposten erreicht, schlägt die App vor, die Rate
    /// auf das nächste offene Ziel umzuleiten. Das erreichte Ziel bleibt mit seinem Stand stehen.
    func sparrateUmleiten(jetzt: Int) -> [Vorschlag] {
        let h = Monate.ausIndex(jetzt)
        let k = Kennzahlen(posten: posten, jahr: h.jahr, monat: h.monat)
        let naechster = Monate.ausIndex(jetzt + 1)
        return ziele.compactMap { z -> Vorschlag? in
            let a = z.aktualisiert(posten: posten, jetzt: jetzt)
            guard a.ziel(bei: k) > 0, a.anteil(bei: k) >= 1, let pid = z.postenID,
                  let p = posten.first(where: { $0.id == pid }), p.art == .sparen, !p.istEinmalig,
                  p.ersetztDurch == nil, p.zaehlt(jahr: naechster.jahr, monat: naechster.monat) else { return nil }
            guard let offen = offeneZiele(jetzt: jetzt).first(where: { o in o.id != z.id && o.postenID != pid })
            else { return nil }
            let rate = Zahl.cent(p.monatsbetrag)
            let ab = Monate.titel(index: jetzt + 1)
            let titel = "Ziel „\(z.name)“ erreicht"

            // Das offene Ziel hat schon einen eigenen Sparposten: diesen erhöhen, den alten beenden.
            if let qid = offen.postenID {
                guard let q = posten.first(where: { $0.id == qid }), q.art == .sparen, !q.istEinmalig,
                      q.ersetztDurch == nil, q.zaehlt(jahr: naechster.jahr, monat: naechster.monat) else { return nil }
                return Vorschlag(
                    id: "vorschlag-ziel-\(z.id.uuidString)", symbol: "flag.checkered", titel: titel,
                    text: "Vorschlag: Die \(rate.euro) von „\(p.anzeigeName)“ ab \(ab) zusätzlich in „\(offen.name)“ stecken.",
                    knopf: "Umleiten",
                    erledigt: "Sparrate auf „\(offen.name)“ umgeleitet",
                    anwenden: { d in
                        var d = d
                        d.zielAbschliessen(z.id, jetzt: jetzt)
                        if let i = d.posten.firstIndex(where: { $0.id == pid }) {
                            let t = Monate.ausIndex(jetzt)
                            d.posten[i].endetAm = Monate.schluessel(jahr: t.jahr, monat: t.monat)
                        }
                        d.erhoeheSparrate(qid, um: rate, abIndex: jetzt + 1)
                        return d
                    })
            }
            return Vorschlag(
                id: "vorschlag-ziel-\(z.id.uuidString)", symbol: "flag.checkered", titel: titel,
                text: "Vorschlag: „\(p.anzeigeName)“ (\(rate.euro) im Monat) ab \(ab) für „\(offen.name)“ sparen.",
                knopf: "Umleiten",
                erledigt: "„\(p.anzeigeName)“ spart jetzt für „\(offen.name)“",
                anwenden: { d in
                    var d = d
                    d.zielAbschliessen(z.id, jetzt: jetzt)
                    if let i = d.ziele.firstIndex(where: { $0.id == offen.id }) {
                        d.ziele[i].postenID = pid
                        d.ziele[i].monatlich = rate
                        d.ziele[i].standAm = Monate.schluessel(jahr: h.jahr, monat: h.monat)
                    }
                    return d
                })
        }
    }

    // MARK: Bausteine

    /// Hält den Stand eines Ziels fest (inkl. dieses Monats) und löst die Verknüpfung zum Sparposten.
    mutating func zielAbschliessen(_ id: UUID, jetzt: Int) {
        guard let i = ziele.firstIndex(where: { $0.id == id }) else { return }
        var z = ziele[i].aktualisiert(posten: posten, jetzt: jetzt)
        z.postenID = nil
        z.monatlich = 0
        ziele[i] = z
    }

    /// Erhöht die monatliche Rate eines Sparpostens ab `abIndex` („Neuer Betrag ab …“).
    /// Verknüpfte Ziele werden vorher bis zum Vormonat fortgeschrieben und auf den Nachfolger umgehängt.
    mutating func erhoeheSparrate(_ id: UUID, um mehr: Double, abIndex: Int) {
        guard let p = posten.first(where: { $0.id == id }) else { return }
        for i in ziele.indices where ziele[i].postenID == id {
            let s = ziele[i].standAm.flatMap { Monate.index(schluessel: $0) }
            if s == nil || s! < abIndex - 1 {
                ziele[i] = ziele[i].aktualisiert(posten: posten, jetzt: abIndex - 1)
            }
        }
        let neuerBetrag = Zahl.cent(p.betrag + mehr * Double(p.rhythmus.monate))
        posten = posten.mitBetragsaenderung(id, neuerBetrag: neuerBetrag, abIndex: abIndex)
        guard let nachfolger = posten.first(where: { $0.id == id })?.ersetztDurch else { return }
        for i in ziele.indices where ziele[i].postenID == id {
            ziele[i].postenID = nachfolger
        }
    }
}
