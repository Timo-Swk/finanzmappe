import Foundation

// MARK: - Was kurz vor dem Gehalt übrig ist

/// Das Gehalt vom Monatsende ist fürs nächste Monat da. Kurz bevor das nächste kommt, sind die Ausgaben durch –
/// was dann über dem Puffer liegt, kann in die Ziele. Die App fragt dafür ein paar Tage vorher nach dem
/// echten Girokonto-Stand (schwankende Zulagen sind so automatisch drin), zieht ab, was bis zum Gehalt
/// noch abgeht, und verteilt den Rest wie zusätzliches Sparen (`verteileMehr`, einmalig).
struct VorDemGehalt: Equatable {
    /// Tag, an dem das nächste Gehalt erwartet wird.
    let gehaltIndex: Int
    let gehaltTag: Int
    /// Tage bis dahin (1 = morgen).
    let tageBis: Int
    /// Feste Abbuchungen vom Girokonto ab heute bis vor dem Gehalt (inkl. Umbuchung aufs Rücklagenkonto am 1.).
    let abbuchungen: Double
    /// Freies Geld für den Alltag in diesen Tagen (gleichmäßig verteilt, vorsichtig gerechnet).
    let alltag: Double
    /// Monat, den der eingetragene Stand gleich mit abschließt: der laufende – bei einem Gehalt in den ersten
    /// zehn Tagen der Vormonat (dann liegt „vor dem Gehalt“ schon nach dessen Ende).
    let abschlussIndex: Int
    /// Monat, in dem heute liegt.
    let heuteIndex: Int
    /// Was laut Plan zwischen heute und dem Ende des Abschlussmonats noch dazukommt bzw. abgeht
    /// (rückwärts gerechnet, wenn der Abschlussmonat schon vorbei ist). Gehalt nur mit dem eingetragenen Betrag.
    let bisMonatsende: Double
    /// Eingetragener Gehaltstag (Tagesnummer), falls das Gehalt wegen Wochenende/Feiertag früher kommt.
    /// Der Erledigt-Schlüssel hängt am eingetragenen Tag, damit er sich dadurch nicht ändert.
    var planTag: Int? = nil

    var datumText: String { "\(gehaltTag). \(Monate.name(Monate.ausIndex(gehaltIndex).monat))" }
    /// Für „Diesmal nicht“ / „Umgebucht“: gilt bis zum nächsten Gehalt.
    var schluessel: String {
        if let p = planTag {
            let t = Tage.teile(p)
            return "\(Monate.schluessel(jahr: t.jahr, monat: t.monat))-\(t.tag)"
        }
        return "\(Monate.schluessel(index: gehaltIndex))-\(gehaltTag)"
    }

    /// Girokonto-Stand am Ende des Abschlussmonats für den Verlauf. Was heute umgebucht wird, fehlt dann schon.
    func monatsende(girokonto: Double, umgebucht: Double) -> Double {
        Zahl.cent(girokonto + bisMonatsende - (abschlussIndex == heuteIndex ? umgebucht : 0))
    }

    /// Was über dem Puffer liegt, auf 10 € abgerundet (nie negativ).
    func rest(girokonto: Double, puffer: Double) -> Double {
        max(((girokonto - abbuchungen - alltag - puffer) / 10).rounded(.down) * 10, 0)
    }
}

extension AppDaten {
    /// So viele Tage vor dem Gehalt fragt die App.
    static let restVorlaufTage = 4
    /// Kleinere Reste lohnen keine Überweisung.
    static let restMindestbetrag = 20.0

    /// Das Gehalt: die größte monatliche Einnahme, die gerade läuft.
    func gehaltsposten(jetzt: Int) -> Posten? {
        let t = Monate.ausIndex(jetzt)
        return posten
            .filter { $0.art == .einnahme && $0.rhythmus == .monatlich && $0.zaehlt(jahr: t.jahr, monat: t.monat) }
            .max { $0.monatsbetrag < $1.monatsbetrag }
    }

    /// Kommt das Gehalt in den nächsten Tagen (höchstens `restVorlaufTage`), liefert das, was bis dahin noch abgeht.
    /// Ohne Tag am Gehalt gilt der Monatsletzte.
    func vorDemGehalt(jahr: Int, monat: Int, tag: Int, mitRuecklagenkonto: Bool) -> VorDemGehalt? {
        let jetzt = Monate.index(jahr: jahr, monat: monat)
        guard gehaltsposten(jetzt: jetzt) != nil else { return nil }
        var i = jetzt
        var d = tag
        var abbuchungen = 0.0
        var alltag = 0.0
        for schritt in 0...(AppDaten.restVorlaufTage) {
            let t = Monate.ausIndex(i)
            let tage = Monate.anzahlTage(jahr: t.jahr, monat: t.monat)
            let n = Tage.nummer(t.jahr, t.monat, d)
            // Fällt der Gehaltstag auf ein Wochenende oder einen Feiertag, kommt das Gehalt am Bankarbeitstag davor.
            if let g = gehaltAm(n, index: i) {
                guard schritt > 0 else { return nil }   // Gehalt kommt heute – dann ist es zu spät.
                let tageJetzt = Monate.anzahlTage(jahr: jahr, monat: monat)
                let alltagTag = max(Kennzahlen(posten: posten, jahr: jahr, monat: monat).frei, 0) / Double(tageJetzt)
                let abschluss: Int
                var korrektur = 0.0
                if i == jetzt && d <= 10 {
                    abschluss = jetzt - 1
                    for x in 1..<tag {
                        korrektur -= girokontoBewegung(index: jetzt, tag: x, mitRuecklagenkonto: mitRuecklagenkonto) - alltagTag
                    }
                } else {
                    abschluss = jetzt
                    for x in tag...tageJetzt {
                        korrektur += girokontoBewegung(index: jetzt, tag: x, mitRuecklagenkonto: mitRuecklagenkonto) - alltagTag
                    }
                }
                return VorDemGehalt(gehaltIndex: i, gehaltTag: d, tageBis: schritt,
                                    abbuchungen: Zahl.cent(abbuchungen), alltag: Zahl.cent(alltag),
                                    abschlussIndex: abschluss, heuteIndex: jetzt, bisMonatsende: Zahl.cent(korrektur),
                                    planTag: g.plan == g.eingang ? nil : g.plan)
            }
            // Was am Wochenende oder Feiertag fällig ist, geht erst am nächsten Bankarbeitstag ab.
            for p in Bankarbeitstage.abbuchungsTage(fuer: n) {
                let pt = Tage.teile(p)
                abbuchungen += girokontoAbbuchungen(index: Monate.index(jahr: pt.jahr, monat: pt.monat), tag: pt.tag,
                                                    mitRuecklagenkonto: mitRuecklagenkonto)
            }
            alltag += max(Kennzahlen(posten: posten, jahr: t.jahr, monat: t.monat).frei, 0) / Double(tage)
            d += 1
            if d > tage { d = 1; i += 1 }
        }
        return nil
    }

    /// Was an einem Tag vom Girokonto abgeht – wie in der Girokonto-Vorschau (`girokontoVerlauf`):
    /// Jahreszahlungen und markierte Sparposten laufen übers Rücklagenkonto, dafür geht am 1. die Umbuchung ab.
    func girokontoAbbuchungen(index: Int, tag: Int, mitRuecklagenkonto: Bool) -> Double {
        let t = Monate.ausIndex(index)
        var summe = 0.0
        for b in posten.buchungen(jahr: t.jahr, monat: t.monat) where b.posten.art != .einnahme && (b.tag ?? 1) == tag {
            let p = b.posten
            if mitRuecklagenkonto {
                if p.art == .ausgabe && p.rhythmus != .monatlich { continue }
                if p.art == .sparen && p.aufRuecklagenkonto { continue }
            }
            summe += b.betrag
        }
        if mitRuecklagenkonto && tag == 1 { summe += posten.ruecklagenZufluss(jahr: t.jahr, monat: t.monat) }
        return summe
    }

    /// Eingänge minus Abgänge auf dem Girokonto an einem Tag (Einnahmen ohne Tag am Monatsletzten).
    func girokontoBewegung(index: Int, tag: Int, mitRuecklagenkonto: Bool) -> Double {
        let t = Monate.ausIndex(index)
        let tage = Monate.anzahlTage(jahr: t.jahr, monat: t.monat)
        let ein = posten.buchungen(jahr: t.jahr, monat: t.monat)
            .filter { $0.posten.art == .einnahme && ($0.tag ?? tage) == tag }
            .reduce(0.0) { $0 + $1.betrag }
        return ein - girokontoAbbuchungen(index: index, tag: tag, mitRuecklagenkonto: mitRuecklagenkonto)
    }

    /// Bucht einen Rest in die Ziele: erhöht deren Stand (Teile ohne Ziel, z. B. eine Geldanlage, brauchen nichts).
    mutating func bucheRestUm(_ teile: [MehrSparen], jetzt: Int) {
        for m in teile {
            guard let z = m.ziel, let i = ziele.firstIndex(where: { $0.id == z.id }) else { continue }
            var neu = ziele[i].aktualisiert(posten: posten, jetzt: jetzt)
            neu.stand = Zahl.cent(neu.stand + m.betrag)
            neu.standAm = Monate.schluessel(index: jetzt)
            ziele[i] = neu
        }
    }
}

extension Store {
    /// Kommt das Gehalt in den nächsten Tagen? (Monatsabschluss kurz vor dem Gehalt in „Gerade wichtig“.)
    func vorDemGehalt(mitRuecklagenkonto: Bool) -> VorDemGehalt? {
        let h = Monate.heute()
        return daten.vorDemGehalt(jahr: h.jahr, monat: h.monat, tag: h.tag, mitRuecklagenkonto: mitRuecklagenkonto)
    }
}

// MARK: - Monatsabschluss aus dem Stand von jetzt

/// Was der Monatsabschluss aus dem Girokonto-Stand macht, den das Banking gerade zeigt: aufs Monatsende umrechnen
/// und – mit Puffer – den Rest kurz vor dem Gehalt auf die Ziele verteilen. Ein Blatt für alles
/// (früher getrennt in „Monat abschließen“ und „Was ist übrig?“).
struct AbschlussRechnung {
    let index: Int
    /// Das Gehalt kommt erst in den nächsten Tagen: was bis dahin noch abgeht.
    var bisGehalt: VorDemGehalt?
    /// Laut Kontoauszug schon eingegangenes Gehalt.
    var gehalt: Umsatz?
    /// Stand kurz vor diesem Gehalt.
    var vorGehalt: Double?
    /// Stand am Monatsende – heute Umgebuchtes ist schon abgezogen, wenn es in den Monat fällt.
    var monatsende: Double?
    /// Lässt sich der Stand von jetzt aufs Monatsende umrechnen? Sonst wird der Stand vom Monatsende selbst eingetragen.
    var kannUmrechnen = true
    /// Genau aus dem Kontoauszug zurückgerechnet (sonst nach Plan geschätzt).
    var genau = false
    var rest: Double?
    var teile: [MehrSparen] = []
    /// Gehaltstermin, der damit erledigt ist (`restVorGehaltErledigt`).
    var erledigtSchluessel: String?

    var summe: Double { teile.reduce(0.0) { $0 + $1.betrag } }

    /// Was davon im Verlauf nachzulesen ist. `jetzt` nur, wenn daraus aufs Monatsende umgerechnet wurde;
    /// Umbuchungen nur, wenn sie wirklich gebucht werden (`mitUmbuchung`).
    func info(jetzt: Double?, mitUmbuchung: Bool, heute: Int) -> AbschlussInfo? {
        let umgerechnet = monatsende != nil ? jetzt : nil
        let teile = mitUmbuchung ? self.teile.filter { $0.betrag > 0 }.map { AbschlussInfo.Teil(name: $0.name, betrag: $0.betrag) } : []
        guard umgerechnet != nil || !teile.isEmpty else { return nil }
        return AbschlussInfo(tag: heute, jetzt: umgerechnet, genau: genau && umgerechnet != nil,
                             gehalt: umgerechnet != nil ? gehalt?.betrag : nil, umgebucht: teile)
    }
}

extension AppDaten {
    /// Zurück- bzw. Vorausrechnung nach Plan ohne Kontoauszug: was zwischen heute (Buchungen von heute gelten als
    /// erledigt) und dem Ende des Abschlussmonats aufs Girokonto kommt bzw. abgeht – Alltag gleichmäßig verteilt.
    /// Nur für den laufenden Monat und die ersten zehn Tage danach, sonst wird es zu ungenau (`nil`).
    func planBisMonatsende(abschluss: Int, jetzt: Int, tag: Int, mitRuecklagenkonto: Bool) -> Double? {
        let t = Monate.ausIndex(jetzt)
        let tage = Monate.anzahlTage(jahr: t.jahr, monat: t.monat)
        let alltagTag = max(Kennzahlen(posten: posten, jahr: t.jahr, monat: t.monat).frei, 0) / Double(tage)
        var summe = 0.0
        if abschluss == jetzt {
            guard tag < tage else { return 0 }
            for x in (tag + 1)...tage {
                summe += girokontoBewegung(index: jetzt, tag: x, mitRuecklagenkonto: mitRuecklagenkonto) - alltagTag
            }
        } else if abschluss == jetzt - 1 && tag <= 10 {
            for x in 1...tag {
                summe -= girokontoBewegung(index: jetzt, tag: x, mitRuecklagenkonto: mitRuecklagenkonto) - alltagTag
            }
        } else {
            return nil
        }
        return Zahl.cent(summe)
    }

    /// Monatsabschluss für Monat `m` aus dem Stand von jetzt (optional mit frisch eingelesenem Kontoauszug).
    func abschlussRechnung(index m: Int, jetzt: Double?, auszug: Kontoauszug?, puffer: Double, erledigt: String,
                           mitRuecklagenkonto: Bool, heute h: (jahr: Int, monat: Int, tag: Int)) -> AbschlussRechnung {
        var r = AbschlussRechnung(index: m)
        let hIndex = Monate.index(jahr: h.jahr, monat: h.monat)
        let heuteTag = Tage.nummer(h.jahr, h.monat, h.tag)
        let ende = Tage.monatsende(m)
        let laeuft = ende >= heuteTag
        let rueck = auszug.map { AuszugRueckrechnung(auszug: $0) }
        func verteile(_ vorGehalt: Double) {
            let rest = max(((vorGehalt - puffer) / 10).rounded(.down) * 10, 0)
            r.rest = rest
            if rest >= AppDaten.restMindestbetrag {
                r.teile = verteileMehr(rest, ab: hIndex + 1, jetzt: hIndex, einmalig: true)
            }
        }

        // Kurz vor dem Gehalt: Dieser Stand schließt den Monat ab und verteilt, was über dem Puffer liegt.
        if let vg = vorDemGehalt(jahr: h.jahr, monat: h.monat, tag: h.tag, mitRuecklagenkonto: mitRuecklagenkonto),
           vg.abschlussIndex == m, erledigt != vg.schluessel {
            r.erledigtSchluessel = vg.schluessel
            // Ist das Gehalt laut Kontoauszug schon da (z. B. vor einem Wochenende), rechnet die App es heraus.
            r.gehalt = auszug.flatMap { gehaltImAuszug($0.umsaetze, von: heuteTag - 10, bis: $0.bis) }
            if r.gehalt == nil { r.bisGehalt = vg }
            guard let jetzt else { return r }
            if let g = r.gehalt {
                r.vorGehalt = rueck?.standVor(g, jetzt: jetzt)
                if puffer > 0, let vor = r.vorGehalt { verteile(vor) }
                let zurueck = m < hIndex ? rueck?.stand(jetzt: jetzt, amEndeVon: ende) : nil
                r.genau = true
                r.monatsende = zurueck ?? Zahl.cent(jetzt - r.summe)
            } else {
                if puffer > 0 { verteile(jetzt - vg.abbuchungen - vg.alltag) }
                r.monatsende = vg.monatsende(girokonto: jetzt, umgebucht: r.summe)
            }
            return r
        }

        // Sonst: Stand von jetzt aufs Monatsende umrechnen – genau mit Kontoauszug, kurz danach auch nach Plan.
        r.gehalt = auszug.flatMap {
            gehaltImAuszug($0.umsaetze, von: Tage.monatsanfang(m) + 19, bis: min(Tage.monatsanfang(m + 1) + 9, $0.bis))
        }
        let plan = planBisMonatsende(abschluss: m, jetzt: hIndex, tag: h.tag, mitRuecklagenkonto: mitRuecklagenkonto)
        r.kannUmrechnen = auszug != nil || plan != nil
        guard let jetzt else { return r }
        if laeuft {
            // Ist das Gehalt schon da, kommt laut Plan nichts Großes mehr – sonst nicht doppelt zählen.
            r.monatsende = r.gehalt != nil ? jetzt : Zahl.cent(jetzt + (plan ?? 0))
        } else {
            if let s = rueck?.stand(jetzt: jetzt, amEndeVon: ende) {
                r.monatsende = s
                r.genau = true
            } else {
                r.monatsende = plan.map { Zahl.cent(jetzt + $0) }
            }
        }
        if let g = r.gehalt, let rueck {
            r.vorGehalt = rueck.standVor(g, jetzt: jetzt)
            if puffer > 0, let vor = r.vorGehalt, r.monatsende != nil, !AppDaten.schonErledigt(erledigt, nahe: g.tagNummer) {
                r.erledigtSchluessel = gehaltsSchluessel(nahe: g.tagNummer)
                verteile(vor)
            }
        }
        if laeuft, let s = r.monatsende { r.monatsende = Zahl.cent(s - r.summe) }
        return r
    }
}

// MARK: - Was bis zum Gehalt noch abgeht (Menüleiste)

/// „noch 240 €“ in der Menüleiste: feste Abbuchungen vom Girokonto, die bis zum nächsten Gehalt noch kommen.
/// Wird mit jeder Abbuchung kleiner – ohne dass Alltagseinkäufe eingetragen werden müssen.
struct NochBisGehalt: Equatable {
    let betrag: Double
    /// Letzter mitgezählter Tag (der Gehaltstag bzw. – ohne Gehalt – der Monatsletzte).
    let bisIndex: Int
    let bisTag: Int
    /// Tag, an dem das Gehalt kommt; nil, wenn kein Gehalt eingetragen ist.
    let gehaltTag: Int?
    let gehaltIndex: Int?
    /// Die einzelnen Abbuchungen je Tag – für den Zeitstrahl auf „Heute“. Was in diesem Monat schon fällig war,
    /// laut Kontoauszug aber noch fehlt, steht beim heutigen Tag.
    var punkte: [AbbuchungsPunkt] = []

    var gehaltText: String? {
        guard let tag = gehaltTag, let i = gehaltIndex else { return nil }
        return "\(tag). \(Monate.name(Monate.ausIndex(i).monat))"
    }
}

/// Abbuchungen eines Tages auf dem Zeitstrahl bis zum Gehalt.
struct AbbuchungsPunkt: Equatable, Identifiable {
    let index: Int
    let tag: Int
    var namen: [String]
    var betrag: Double
    var id: String { "\(index)-\(tag)" }
}

extension AppDaten {
    /// Summe der Abbuchungen mit festem Tag von heute bis einschließlich zum nächsten Gehaltstag (kommt es heute,
    /// bis zum übernächsten). Wie in der Girokonto-Vorschau laufen Jahreszahlungen und markierte Sparposten übers
    /// Rücklagenkonto, dafür zählt am 1. die Umbuchung. Was laut Kontoauszug schon abgebucht ist, fällt heraus.
    /// Ohne Gehalt zählt der Rest des Monats. Was in diesem Monat schon fällig war, laut Kontoauszug aber noch fehlt
    /// (`istAbgebucht`), geht auch noch ab – so zeigen Menüleiste und „Noch offen“ dasselbe (Timo, 02.12.2026).
    func nochBisGehalt(jahr: Int, monat: Int, tag: Int, mitRuecklagenkonto: Bool, abgleich: Abgleich) -> NochBisGehalt {
        let jetzt = Monate.index(jahr: jahr, monat: monat)
        let heute = Tage.nummer(jahr, monat, tag)
        var i = jetzt
        var d = tag
        var summe = 0.0
        var punkte: [AbbuchungsPunkt] = []
        func vermerken(_ liste: [(name: String, betrag: Double)], index: Int, tag: Int) {
            guard !liste.isEmpty else { return }
            let b = liste.reduce(0.0) { $0 + $1.betrag }
            summe += b
            if let i = punkte.firstIndex(where: { $0.index == index && $0.tag == tag }) {
                punkte[i].namen += liste.map(\.name)
                punkte[i].betrag = Zahl.cent(punkte[i].betrag + b)
            } else {
                punkte.append(AbbuchungsPunkt(index: index, tag: tag, namen: liste.map(\.name), betrag: Zahl.cent(b)))
            }
        }
        for frueher in stride(from: 1, to: tag, by: 1) {
            // Überfällige Abbuchungen dieses Monats stehen auf dem Zeitstrahl bei heute.
            vermerken(offeneAbbuchungen(index: jetzt, tag: frueher, mitRuecklagenkonto: mitRuecklagenkonto,
                                        abgleich: abgleich, heute: heute, vergangen: true), index: jetzt, tag: tag)
        }
        var letzter = (index: jetzt, tag: tag)
        for schritt in 0..<70 {
            let t = Monate.ausIndex(i)
            let tage = Monate.anzahlTage(jahr: t.jahr, monat: t.monat)
            let gehalt = gehaltsposten(jetzt: i)
            // Ohne Gehalt nur bis zum Monatsende.
            if gehalt == nil && i > jetzt { break }
            let n = Tage.nummer(t.jahr, t.monat, d)
            // Was am Wochenende oder Feiertag fällig ist, geht erst am nächsten Bankarbeitstag ab (vor heute Fälliges
            // steht schon oben bei heute).
            for p in Bankarbeitstage.abbuchungsTage(fuer: n) where p >= heute {
                let pt = Tage.teile(p)
                vermerken(offeneAbbuchungen(index: Monate.index(jahr: pt.jahr, monat: pt.monat), tag: pt.tag,
                                            mitRuecklagenkonto: mitRuecklagenkonto, abgleich: abgleich, heute: heute),
                          index: i, tag: d)
            }
            letzter = (i, d)
            // Abbuchungen am Gehaltstag selbst zählen noch mit (z. B. Kontoführung am Monatsletzten, Timo 27.11.2026).
            // Fällt der Gehaltstag auf ein Wochenende oder einen Feiertag, kommt das Gehalt am Bankarbeitstag davor.
            if schritt > 0, gehaltAm(n, index: i) != nil {
                return NochBisGehalt(betrag: Zahl.cent(summe), bisIndex: i, bisTag: d, gehaltTag: d, gehaltIndex: i,
                                     punkte: punkte)
            }
            d += 1
            if d > tage { d = 1; i += 1 }
        }
        return NochBisGehalt(betrag: Zahl.cent(summe), bisIndex: letzter.index, bisTag: letzter.tag,
                             gehaltTag: nil, gehaltIndex: nil, punkte: punkte)
    }

    /// Abbuchungen mit festem Tag an einem Tag, die noch nicht abgebucht sind (`istAbgebucht`).
    /// `vergangen`: Tag liegt vor heute – die Umbuchung zählt dann nur, wenn der Kontoauszug sie noch vermisst.
    private func offeneAbbuchungen(index: Int, tag: Int, mitRuecklagenkonto: Bool, abgleich: Abgleich, heute: Int,
                                   vergangen: Bool = false) -> [(name: String, betrag: Double)] {
        let t = Monate.ausIndex(index)
        var liste: [(name: String, betrag: Double)] = []
        for b in posten.buchungen(jahr: t.jahr, monat: t.monat) where b.posten.art != .einnahme && b.tag == tag {
            let p = b.posten
            if mitRuecklagenkonto {
                if p.art == .ausgabe && p.rhythmus != .monatlich { continue }
                if p.art == .sparen && p.aufRuecklagenkonto { continue }
            }
            if istAbgebucht(b, jahr: t.jahr, monat: t.monat, abgleich: abgleich, heute: heute) { continue }
            liste.append((name: p.anzeigeName, betrag: b.betrag))
        }
        if mitRuecklagenkonto && tag == 1 {
            // Die Umbuchung ist durch, sobald der Auszug sie für einen Rücklagenkonto-Sparposten gefunden hat.
            let umgebucht = posten.contains {
                $0.art == .sparen && $0.aufRuecklagenkonto && abgleich.umsatz(fuer: $0.id, monat: index) != nil
            }
            // Vergangen: wie die Rücklagenkonto-Sparposten in „Noch offen“ (fehlt im Auszug → offen, sonst nach Datum).
            let offen = !umgebucht && (!vergangen || posten.buchungen(jahr: t.jahr, monat: t.monat).contains {
                $0.posten.art == .sparen && $0.posten.aufRuecklagenkonto
                    && !istAbgebucht(Buchung(posten: $0.posten, tag: 1), jahr: t.jahr, monat: t.monat, abgleich: abgleich, heute: heute)
            })
            if offen { liste.append((name: "Umbuchung Rücklagen", betrag: posten.ruecklagenZufluss(jahr: t.jahr, monat: t.monat))) }
        }
        return liste
    }
}

extension Store {
    /// Für die Menüleiste: was bis zum Gehalt noch abgeht (gemerkt bis zur nächsten Änderung oder zum nächsten Tag).
    func nochBisGehalt(mitRuecklagenkonto: Bool) -> NochBisGehalt {
        let dauerauftrag = UserDefaults.standard.double(forKey: "dauerauftragRuecklagen")
        return gemerkt("nochBisGehalt-\(mitRuecklagenkonto)-\(dauerauftrag)") {
            let h = Monate.heute()
            return daten.nochBisGehalt(jahr: h.jahr, monat: h.monat, tag: h.tag,
                                       mitRuecklagenkonto: mitRuecklagenkonto, abgleich: abgleich)
        }
    }
}
