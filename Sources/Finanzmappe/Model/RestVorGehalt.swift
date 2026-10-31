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

    var datumText: String { "\(gehaltTag). \(Monate.name(Monate.ausIndex(gehaltIndex).monat))" }
    /// Für „Diesmal nicht“ / „Umgebucht“: gilt bis zum nächsten Gehalt.
    var schluessel: String { "\(Monate.schluessel(index: gehaltIndex))-\(gehaltTag)" }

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
        guard let gehalt = gehaltsposten(jetzt: jetzt) else { return nil }
        var i = jetzt
        var d = tag
        var abbuchungen = 0.0
        var alltag = 0.0
        for schritt in 0...(AppDaten.restVorlaufTage) {
            let t = Monate.ausIndex(i)
            let tage = Monate.anzahlTage(jahr: t.jahr, monat: t.monat)
            let gehaltstag = min(gehalt.tag ?? tage, tage)
            if d == gehaltstag {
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
                                    abschlussIndex: abschluss, heuteIndex: jetzt, bisMonatsende: Zahl.cent(korrektur))
            }
            abbuchungen += girokontoAbbuchungen(index: i, tag: d, mitRuecklagenkonto: mitRuecklagenkonto)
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
    /// Kommt das Gehalt in den nächsten Tagen? (Für „Was ist übrig?“ in „Gerade wichtig“.)
    func vorDemGehalt(mitRuecklagenkonto: Bool) -> VorDemGehalt? {
        let h = Monate.heute()
        return daten.vorDemGehalt(jahr: h.jahr, monat: h.monat, tag: h.tag, mitRuecklagenkonto: mitRuecklagenkonto)
    }
}
