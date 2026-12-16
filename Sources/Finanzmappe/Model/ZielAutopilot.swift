import Foundation

// MARK: - Ziel-Autopilot

/// Ziele mit Termin („Bis wann?“) bekommen die Rate, die sie brauchen, um pünktlich voll zu sein.
/// Die App rechnet das jeden Monat neu und schlägt eine geänderte Verteilung in „Gerade wichtig“ vor:
/// zuerst wird zwischen Zielen umgeschichtet (was ein Ziel zu viel bekommt), erst dann freies Geld genommen.
/// Ziele ohne Termin bleiben, wie sie sind. Übernehmen ist ein Klick, ⌘Z nimmt es zurück.

extension Sparziel {
    /// Monatsrate ab dem Monat nach `jetzt`, mit der das Ziel bis zum Termin (einschließlich) voll ist –
    /// auf 5 € aufgerundet. `nil` ohne Termin, wenn der Termin schon da ist oder das Ziel erreicht ist.
    /// Erwartet den heutigen Stand (`aktualisiert`).
    func noetigeRate(bei k: Kennzahlen, jetzt: Int) -> Double? {
        guard !freiwillig, let b = bisIndex, b > jetzt else { return nil }
        let rest = ziel(bei: k) - stand
        guard rest > 0.5 else { return nil }
        return AppDaten.aufFuenfAufgerundet(rest / Double(b - jetzt))
    }

    /// Termin ohne Pflicht: was beim Monatsabschluss im Schnitt dazukommen müsste, damit das Ziel bis zum Termin
    /// (einschließlich dieses Monats) voll ist – auf ganze Euro aufgerundet. Bleibt mal nichts übrig, wächst der Anteil
    /// in den nächsten Monaten von selbst. `nil` bei anderen Zielen, nach dem Termin oder wenn das Ziel voll ist.
    func kursRate(bei k: Kennzahlen, jetzt: Int) -> Double? {
        guard freiwillig, let b = bisIndex, b >= jetzt else { return nil }
        let rest = ziel(bei: k) - stand
        guard rest > 0.5 else { return nil }
        return (rest / Double(b - jetzt + 1)).rounded(.up)
    }

    /// Automatisches Ziel aus drei Monatsausgaben.
    var istNotgroschen: Bool { zielbetrag == nil }

    /// Wunsch: ohne Termin, ohne Sparposten und ohne eigene Rate. Er wird nur aus dem gefüllt,
    /// was beim Monatsabschluss über dem Puffer übrig bleibt (`verteileMehr`, einmalig).
    var istWunsch: Bool { bisIndex == nil && postenID == nil && monatlich < 0.01 }
}

/// Eine geplante Änderung des Autopiloten für ein Ziel.
struct ZielRate: Equatable {
    let zielID: UUID
    let name: String
    /// Verknüpfter Sparposten (`nil` = wird neu angelegt).
    let postenID: UUID?
    let alt: Double
    let neu: Double
    let bisIndex: Int
    /// Monat, in dem das Ziel mit der neuen Rate voll ist, wenn das freie Geld nicht für den Termin reicht.
    let verspaetet: Int?
}

extension AppDaten {
    /// Kleinere Abweichungen sind keine Änderung wert.
    static let autopilotMindestaenderung = 10.0

    static func aufFuenfAufgerundet(_ x: Double) -> Double {
        (Zahl.cent(x) / 5).rounded(.up) * 5
    }

    /// Noch nicht erreichte Ziele mit heutigem Stand, nach Dringlichkeit:
    /// Ziele mit Termin (frühester zuerst), dann der Notgroschen, dann Ziele mit Termin ohne Pflicht,
    /// dann Ziele ohne Termin.
    func offeneZiele(jetzt: Int) -> [Sparziel] {
        let h = Monate.ausIndex(jetzt)
        let k = Kennzahlen(posten: posten, jahr: h.jahr, monat: h.monat)
        func rang(_ z: Sparziel) -> (Int, Int) {
            if let b = z.bisIndex { return (z.freiwillig ? 2 : 0, b) }
            return (z.istNotgroschen ? 1 : 3, 0)
        }
        return ziele.enumerated()
            .map { ($0.offset, $0.element.aktualisiert(posten: posten, jetzt: jetzt)) }
            .filter { $0.1.ziel(bei: k) > 0 && $0.1.anteil(bei: k) < 1 }
            .sorted { a, b in
                let ra = rang(a.1), rb = rang(b.1)
                return ra != rb ? ra < rb : a.0 < b.0
            }
            .map { $0.1 }
    }

    /// Sparposten, über den der Autopilot die Rate eines Ziels steuern darf: monatlich, unbefristet,
    /// läuft ab `ab` und gehört nur zu diesem Ziel. `.some(nil)` = Ziel hat keinen (gültigen) Sparposten.
    private func steuerbarerPosten(fuer z: Sparziel, ab: Int) -> Posten?? {
        guard let pid = z.postenID, let p = posten.first(where: { $0.id == pid }) else { return .some(nil) }
        let t = Monate.ausIndex(ab)
        guard p.art == .sparen, p.rhythmus == .monatlich, p.ersetztDurch == nil, p.gehoertZu == nil,
              p.endetAm == nil, p.zaehlt(jahr: t.jahr, monat: t.monat),
              ziele.filter({ $0.postenID == pid }).count == 1 else { return nil }
        return .some(p)
    }

    /// Die neue Verteilung auf die Ziele mit Termin, falls eines sonst zu spät voll würde.
    /// `freiesGeld: false` = nur zwischen Zielen umschichten (z. B. wenn das Girokonto knapp wird).
    func zielVerteilung(jetzt: Int, freiesGeld: Bool = true) -> [ZielRate] {
        let ab = jetzt + 1
        let h = Monate.ausIndex(jetzt)
        let k = Kennzahlen(posten: posten, jahr: h.jahr, monat: h.monat)
        let t = Monate.ausIndex(ab)
        let frei = freiesGeld ? max(Kennzahlen(posten: posten, jahr: t.jahr, monat: t.monat).frei, 0) : 0
        let mindest = AppDaten.autopilotMindestaenderung

        struct Kandidat { let ziel: Sparziel; let posten: Posten?; let alt: Double; let bedarf: Double; let bis: Int }
        var kandidaten: [Kandidat] = []
        for z in offeneZiele(jetzt: jetzt) {
            guard let b = z.bisIndex, let bedarf = z.noetigeRate(bei: k, jetzt: jetzt),
                  let p = steuerbarerPosten(fuer: z, ab: ab) else { continue }
            kandidaten.append(Kandidat(ziel: z, posten: p, alt: Zahl.cent(p?.monatsbetrag ?? 0), bedarf: bedarf, bis: b))
        }

        // Was Ziele mehr bekommen, als sie bis zum Termin brauchen, darf zu anderen wandern.
        let ueberschuss = kandidaten.filter { $0.posten != nil && $0.alt - $0.bedarf >= mindest }
        var topf = ueberschuss.reduce(0.0) { $0 + $1.alt - $1.bedarf }
        var freiRest = frei
        var aenderungen: [ZielRate] = []
        var ausTopf = 0.0

        for c in kandidaten where c.bedarf - c.alt >= mindest {
            let fehlt = c.bedarf - c.alt
            var gib = min(fehlt, topf + freiRest)
            if gib < fehlt { gib = gib.rounded(.down) }
            guard gib >= mindest else { break }
            let vomTopf = min(gib, topf)
            topf -= vomTopf
            ausTopf += vomTopf
            freiRest -= gib - vomTopf
            let neu = Zahl.cent(c.alt + gib)
            var spaeter: Int?
            if gib < fehlt {
                let rest = c.ziel.ziel(bei: k) - c.ziel.stand
                spaeter = jetzt + Int((rest / neu).rounded(.up))
            }
            aenderungen.append(ZielRate(zielID: c.ziel.id, name: c.ziel.name, postenID: c.posten?.id,
                                        alt: c.alt, neu: neu, bisIndex: c.bis, verspaetet: spaeter))
        }
        guard !aenderungen.isEmpty else { return [] }

        // Umgeschichtet wird von den Zielen mit dem spätesten Termin zuerst.
        for c in ueberschuss.reversed() where ausTopf > 0.005 {
            let weniger = min(c.alt - c.bedarf, ausTopf)
            ausTopf -= weniger
            aenderungen.append(ZielRate(zielID: c.ziel.id, name: c.ziel.name, postenID: c.posten?.id,
                                        alt: c.alt, neu: Zahl.cent(c.alt - weniger), bisIndex: c.bis, verspaetet: nil))
        }
        return aenderungen
    }

    /// Vorschlag für „Gerade wichtig“. Die ID enthält Quartal, Ziele und Termine:
    /// „Nein danke“ gilt fürs Quartal – außer ein Ziel oder Termin kommt neu dazu.
    func zielAutopilot(jetzt: Int, freiesGeld: Bool = true) -> Vorschlag? {
        let plan = zielVerteilung(jetzt: jetzt, freiesGeld: freiesGeld)
        let mehr = plan.filter { $0.neu > $0.alt }
        guard let erste = mehr.first else { return nil }
        let ab = jetzt + 1
        let t = Monate.ausIndex(ab)
        let frei = Kennzahlen(posten: posten, jahr: t.jahr, monat: t.monat).frei
        let netto = plan.reduce(0.0) { $0 + $1.neu - $1.alt }
        let quartal = "\(t.jahr)-q\((t.monat - 1) / 3 + 1)"
        let teile = mehr.map { "\($0.zielID.uuidString.prefix(8))\($0.bisIndex)" }
        let id = "vorschlag-autopilot-\(quartal)-" + teile.joined(separator: "-")

        func betrag(_ x: Double) -> String { x == x.rounded() ? x.euroGerundet : x.euro }
        func zeile(_ r: ZielRate) -> String {
            r.postenID == nil ? "„\(r.name)“ \(betrag(r.neu)) (neuer Sparposten)"
                              : "„\(r.name)“ \(betrag(r.neu)) statt \(betrag(r.alt))"
        }
        let wann = "ab \(Monate.titel(index: ab))"
        let titel: String
        var text: String
        if plan.count == 1 {
            titel = "„\(erste.name)“ bis \(Monate.titel(index: erste.bisIndex)) schaffen"
            text = erste.postenID == nil
                ? "Dafür \(wann) \(betrag(erste.neu)) im Monat zurücklegen (neuer Sparposten)."
                : "Dafür braucht es \(wann) \(betrag(erste.neu)) statt \(betrag(erste.alt)) im Monat."
        } else {
            titel = "Neue Verteilung für deine Ziele"
            text = "Damit alles pünktlich klappt, \(wann): " + plan.map(zeile).joined(separator: ", ") + "."
        }
        for r in mehr {
            if let s = r.verspaetet {
                text += " Für „\(r.name)“ reicht das freie Geld nicht ganz – voll im \(Monate.titel(index: s)) statt im \(Monate.titel(index: r.bisIndex))."
            }
        }
        text += " Danach bleiben dir \(Zahl.cent(frei - netto).euroGerundet) im Monat frei."
        if plan.contains(where: { $0.postenID != nil }) { text += " Den Dauerauftrag bei der Bank mit anpassen." }

        return Vorschlag(
            id: id, symbol: "target", titel: titel, text: text,
            knopf: plan.count == 1 && erste.postenID == nil ? "Einplanen" : "Anpassen",
            erledigt: plan.count == 1 ? "Sparrate für „\(erste.name)“ angepasst" : "Sparraten für deine Ziele angepasst",
            anwenden: { d in
                var d = d
                d.wendeAn(plan, jetzt: jetzt)
                return d
            })
    }

    mutating func wendeAn(_ plan: [ZielRate], jetzt: Int) {
        let ab = jetzt + 1
        for r in plan {
            if let pid = r.postenID {
                erhoeheSparrate(pid, um: r.neu - r.alt, abIndex: ab)
                continue
            }
            guard let i = ziele.firstIndex(where: { $0.id == r.zielID }) else { continue }
            let neu = Posten(name: r.name, art: .sparen, kategorie: .sparen, betrag: r.neu, tag: 1,
                             notiz: "Vom Ziel-Autopiloten angelegt, damit „\(r.name)“ bis \(Monate.titel(index: r.bisIndex)) voll ist.",
                             seit: Monate.schluessel(index: ab))
            posten.append(neu)
            var z = ziele[i].aktualisiert(posten: posten, jetzt: jetzt)
            z.postenID = neu.id
            z.monatlich = r.neu
            z.standAm = Monate.schluessel(index: jetzt)
            ziele[i] = z
        }
    }

    // MARK: Wohin mehr Sparen fließt

    /// Verteilt zusätzliches Geld (frei werdend, übrig geblieben) auf die Sparposten – wie ein Wasserfall:
    /// 1. Ziele mit Termin, die sonst zu spät voll würden, bekommen, was ihnen fehlt.
    /// 2. Ein noch nicht voller Notgroschen bekommt den Rest.
    /// 3. Sonst teilen sich die Ziele ohne Termin und die größte Sparrate ohne Ziel (z. B. eine Geldanlage)
    ///    den Rest – im Verhältnis ihrer heutigen Raten, ohne dass man Prozente einstellen muss.
    /// Nur Sparposten, die ab `ab` laufen. Beträge auf ganze Euro, der Rundungsrest geht an den größten Anteil.
    /// `einmalig`: ein einmaliger Betrag statt einer Monatsrate (Rest über dem Puffer) – dann bekommen Ziele mit
    /// Termin höchstens ihre ganze Lücke und der Notgroschen höchstens, was ihm fehlt.
    func verteileMehr(_ betrag: Double, ab: Int, jetzt: Int, einmalig: Bool = false) -> [MehrSparen] {
        let t = Monate.ausIndex(ab)
        let h = Monate.ausIndex(jetzt)
        let k = Kennzahlen(posten: posten, jahr: h.jahr, monat: h.monat)
        func laeuft(_ p: Posten) -> Bool {
            p.art == .sparen && !p.istEinmalig && p.ersetztDurch == nil && p.gehoertZu == nil
                && p.zaehlt(jahr: t.jahr, monat: t.monat)
        }
        func sparposten(_ z: Sparziel) -> Posten? {
            guard let pid = z.postenID, let p = posten.first(where: { $0.id == pid }), laeuft(p) else { return nil }
            return p
        }
        var rest = betrag.rounded(.down)
        guard rest >= 1 else { return [] }
        var ergebnis: [MehrSparen] = []
        let offen = offeneZiele(jetzt: jetzt)

        // 1. Ziele mit Termin, die hinterherhängen
        for z in offen where z.bisIndex != nil && !z.freiwillig && rest >= 1 {
            guard let p = sparposten(z), let b = z.bisIndex, let bedarf = z.noetigeRate(bei: k, jetzt: jetzt) else { continue }
            let luecke = z.ziel(bei: k) - z.stand - p.monatsbetrag * Double(b - jetzt)
            let fehlt = (einmalig ? luecke : bedarf - p.monatsbetrag).rounded(.up)
            guard fehlt >= 1 else { continue }
            let gib = min(fehlt, rest)
            ergebnis.append(MehrSparen(posten: p, ziel: z, betrag: gib))
            rest -= gib
        }
        guard rest >= 1 else { return ergebnis }

        // 2. Notgroschen zuerst auffüllen
        if let z = offen.first(where: { $0.istNotgroschen && $0.bisIndex == nil }), let p = sparposten(z),
           !ergebnis.contains(where: { $0.posten?.id == p.id }) {
            guard einmalig else { return ergebnis + [MehrSparen(posten: p, ziel: z, betrag: rest)] }
            let gib = min(rest, (z.ziel(bei: k) - z.stand).rounded(.up))
            ergebnis.append(MehrSparen(posten: p, ziel: z, betrag: gib))
            rest -= gib
            guard rest >= 1 else { return ergebnis }
        } else if einmalig, let z = offen.first(where: { $0.istNotgroschen && $0.istWunsch }) {
            // Notgroschen ohne Sparrate: ebenfalls zuerst auffüllen.
            let gib = min(rest, (z.ziel(bei: k) - z.stand).rounded(.up))
            if gib >= 1 {
                ergebnis.append(MehrSparen(posten: nil, ziel: z, betrag: gib))
                rest -= gib
            }
            guard rest >= 1 else { return ergebnis }
        }

        // Empfänger von Stufe 3 (Ziele ohne Termin + größte Sparrate ohne Ziel) – schon hier, damit Stufe 2b weiß,
        // ob nach ihr noch jemand etwas bekommt.
        var empfaenger: [(Posten, Sparziel?)] = []
        for z in offen where z.bisIndex == nil {
            if let p = sparposten(z), !empfaenger.contains(where: { $0.0.id == p.id }),
               !ergebnis.contains(where: { $0.posten?.id == p.id }) {
                empfaenger.append((p, z))
            }
        }
        let mitZiel = Set(ziele.compactMap { $0.postenID })
        if let p = posten.filter({ laeuft($0) && !mitZiel.contains($0.id) && $0.endetAm == nil && !$0.aufRuecklagenkonto })
            .max(by: { $0.monatsbetrag < $1.monatsbetrag }) {
            empfaenger.append((p, nil))
        }

        // 2b. Ziele mit Termin ohne Pflicht (z. B. Sondertilgung, Timo 15.12.2026): nach den Pflicht-Zielen und dem
        //     Notgroschen, vor allem ohne Termin – aber höchstens ihren Monatsanteil bis zum Termin und zusammen höchstens
        //     zwei Drittel des Rests (Timo, 16.12.2026), damit Wünsche und Geldanlage auch etwas bekommen. Gibt es
        //     sonst niemanden, der etwas bekommen könnte, gilt nur der Monatsanteil.
        if einmalig {
            let wuenscheOffen = offen.contains { z in
                z.istWunsch && !ergebnis.contains(where: { $0.ziel?.id == z.id }) && z.ziel(bei: k) - z.stand >= 1
            }
            let notloesung = !ergebnis.contains(where: { $0.posten != nil }) && posten.contains(where: laeuft)
            let andere = !empfaenger.isEmpty || wuenscheOffen || notloesung
            let topf = andere ? (rest * 2 / 3).rounded(.down) : rest
            // Mehrere solche Ziele teilen sich die Grenze im Verhältnis ihrer Monatsanteile.
            let freiwillige = offen.compactMap { z -> (Sparziel, Double)? in
                guard z.freiwillig, let anteil = z.kursRate(bei: k, jetzt: jetzt), anteil >= 1 else { return nil }
                return (z, anteil)
            }
            let bedarf = freiwillige.reduce(0.0) { $0 + $1.1 }
            if bedarf >= 1, topf >= 1 {
                var teile = freiwillige.map { f in
                    MehrSparen(posten: nil, ziel: f.0, betrag: bedarf <= topf ? f.1 : (topf * f.1 / bedarf).rounded(.down))
                }
                if bedarf > topf, let g = teile.indices.max(by: { teile[$0].betrag < teile[$1].betrag }) {
                    teile[g].betrag += topf - teile.reduce(0.0) { $0 + $1.betrag }
                }
                for t in teile where t.betrag >= 1 {
                    ergebnis.append(t)
                    rest -= t.betrag
                }
            }
            guard rest >= 1 else { return ergebnis }
        }

        // 3a. Wünsche (ohne Termin, ohne Rate) bekommen vom Rest eines Monats die Hälfte, der Reihe nach
        //     (Timo, 04.11.2026). Gibt es sonst keinen Empfänger, alles; was sie nicht brauchen, geht weiter.
        if einmalig {
            var topf = empfaenger.isEmpty ? rest : (rest / 2).rounded(.down)
            for z in offen where z.istWunsch && topf >= 1 && !ergebnis.contains(where: { $0.ziel?.id == z.id }) {
                let gib = min(topf, (z.ziel(bei: k) - z.stand).rounded(.up))
                guard gib >= 1 else { continue }
                ergebnis.append(MehrSparen(posten: nil, ziel: z, betrag: gib))
                topf -= gib
                rest -= gib
            }
            guard rest >= 1 else { return ergebnis }
        }

        // 3b. Ziele ohne Termin + größte Sparrate ohne Ziel, im Verhältnis der Raten
        if empfaenger.isEmpty {
            // Notlösung: größte laufende Sparrate überhaupt.
            guard !ergebnis.contains(where: { $0.posten != nil }),
                  let p = posten.filter(laeuft).max(by: { $0.monatsbetrag < $1.monatsbetrag }) else { return ergebnis }
            return ergebnis + [MehrSparen(posten: p, ziel: nil, betrag: rest)]
        }
        let summe = empfaenger.reduce(0.0) { $0 + $1.0.monatsbetrag }
        var anteile = empfaenger.map { e -> MehrSparen in
            let quote = summe > 0 ? e.0.monatsbetrag / summe : 1 / Double(empfaenger.count)
            return MehrSparen(posten: e.0, ziel: e.1, betrag: (rest * quote).rounded(.down))
        }
        let verteilt = anteile.reduce(0.0) { $0 + $1.betrag }
        if let g = anteile.indices.max(by: { anteile[$0].betrag < anteile[$1].betrag }) {
            anteile[g].betrag += rest - verteilt
        }
        return ergebnis + anteile.filter { $0.betrag >= 1 }
    }
}

/// Ein Teil von zusätzlichem Sparen: Sparposten (ggf. mit Ziel) und Betrag pro Monat.
/// Ohne Sparposten nur bei einem Wunsch-Ziel oder Termin ohne Pflicht und einmaligem Rest.
struct MehrSparen {
    let posten: Posten?
    let ziel: Sparziel?
    var betrag: Double

    /// Name in Vorschlagstexten: das Ziel, sonst der Sparposten.
    var name: String { ziel?.name ?? posten?.anzeigeName ?? "" }
}
