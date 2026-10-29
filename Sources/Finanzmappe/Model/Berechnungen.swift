import Foundation

// MARK: - Kennzahlen

struct Kennzahlen: Equatable {
    var einnahmen = 0.0
    /// Monatliche Ausgaben mit festem Monatsrhythmus.
    var fixkosten = 0.0
    /// Monatlicher Anteil der Jahres-/Quartalszahlungen.
    var ruecklagen = 0.0
    var sparen = 0.0

    init() {}

    init(posten: [Posten]) {
        for p in posten where p.aktiv {
            switch p.art {
            case .einnahme:
                einnahmen += p.monatsbetrag
            case .sparen:
                sparen += p.monatsbetrag
            case .ausgabe:
                if p.rhythmus == .monatlich {
                    fixkosten += p.monatsbetrag
                } else {
                    ruecklagen += p.monatsbetrag
                }
            }
        }
        einnahmen = Zahl.cent(einnahmen)
        fixkosten = Zahl.cent(fixkosten)
        ruecklagen = Zahl.cent(ruecklagen)
        sparen = Zahl.cent(sparen)
    }

    var ausgaben: Double { Zahl.cent(fixkosten + ruecklagen) }
    var frei: Double { Zahl.cent(einnahmen - fixkosten - ruecklagen - sparen) }
    var sparquote: Double { einnahmen > 0 ? sparen / einnahmen : 0 }
    func anteil(_ wert: Double) -> Double { einnahmen > 0 ? wert / einnahmen : 0 }
}

struct KategorieSumme: Identifiable {
    var id: Kategorie { kategorie }
    let kategorie: Kategorie
    let betrag: Double
}

// MARK: - Buchungen im Kalender

enum BuchungsStatus {
    case erledigt, heute, offen
}

/// Eine konkrete Zahlung in einem bestimmten Monat.
struct Buchung: Identifiable {
    var id: UUID { posten.id }
    let posten: Posten
    /// Tag im Monat, an die Monatslänge angepasst (31. → 30. usw.).
    let tag: Int?
    var betrag: Double { posten.betrag }
    var istEinnahme: Bool { posten.art == .einnahme }
}

/// Eine Zahlung mit konkretem Datum (für „Als Nächstes“ und Vorschauen).
struct DatierteBuchung: Identifiable {
    let id: String
    let datum: Date
    let jahr: Int
    let monat: Int
    let tag: Int
    let posten: Posten
    var betrag: Double { posten.betrag }

    var datumText: String {
        datum.formatted(.dateTime.day().month(.wide).year().locale(Monate.deutsch))
    }

    var kurzText: String {
        datum.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated).locale(Monate.deutsch))
    }
}

struct MonatsSumme: Identifiable {
    var id: Date { datum }
    let datum: Date
    let summe: Double
}

extension Array where Element == Posten {
    func buchungen(jahr: Int, monat: Int) -> [Buchung] {
        let tageImMonat = Monate.anzahlTage(jahr: jahr, monat: monat)
        return self
            .filter { $0.aktiv && $0.istFaellig(monat: monat) }
            .map { p in Buchung(posten: p, tag: p.tag.map { Swift.min($0, tageImMonat) }) }
            .sorted { lhs, rhs in
                let l = lhs.tag ?? 99
                let r = rhs.tag ?? 99
                if l != r { return l < r }
                return lhs.posten.name < rhs.posten.name
            }
    }

    /// Alle Zahlungen mit festem Tag ab heute (inklusive), über die nächsten Monate.
    func naechsteBuchungen(monate anzahl: Int = 2, nurAusgaben: Bool = true) -> [DatierteBuchung] {
        let heute = Monate.heute()
        var ergebnis: [DatierteBuchung] = []
        for (index, start) in Monate.naechsteMonate(anzahl).enumerated() {
            let j = Monate.kalender.component(.year, from: start)
            let m = Monate.kalender.component(.month, from: start)
            for b in buchungen(jahr: j, monat: m) {
                guard let t = b.tag else { continue }
                if nurAusgaben && b.istEinnahme { continue }
                if index == 0 && t < heute.tag { continue }
                ergebnis.append(DatierteBuchung(
                    id: "\(b.posten.id.uuidString)-\(j)-\(m)",
                    datum: Monate.datum(jahr: j, monat: m, tag: t),
                    jahr: j, monat: m, tag: t, posten: b.posten))
            }
        }
        return ergebnis.sorted { $0.datum < $1.datum }
    }

    /// Nicht-monatliche Ausgaben/Sparposten der nächsten Monate (inkl. aktuellem Monat).
    func anstehendeJahreszahlungen(monate anzahl: Int = 12) -> [DatierteBuchung] {
        let heute = Monate.heute()
        var ergebnis: [DatierteBuchung] = []
        for (index, start) in Monate.naechsteMonate(anzahl).enumerated() {
            let j = Monate.kalender.component(.year, from: start)
            let m = Monate.kalender.component(.month, from: start)
            let tage = Monate.anzahlTage(jahr: j, monat: m)
            for p in self where p.aktiv && p.art != .einnahme && p.rhythmus != .monatlich && p.istFaellig(monat: m) {
                if index == 0, let t = p.tag, t < heute.tag { continue }
                let tag = Swift.min(p.tag ?? 1, tage)
                ergebnis.append(DatierteBuchung(
                    id: "\(p.id.uuidString)-\(j)-\(m)",
                    datum: Monate.datum(jahr: j, monat: m, tag: tag),
                    jahr: j, monat: m, tag: tag, posten: p))
            }
        }
        return ergebnis.sorted { $0.datum < $1.datum }
    }

    func summenNachKategorie(art: PostenArt) -> [KategorieSumme] {
        var summen: [Kategorie: Double] = [:]
        for p in self where p.aktiv && p.art == art {
            summen[p.kategorie, default: 0] += p.monatsbetrag
        }
        return summen
            .map { KategorieSumme(kategorie: $0.key, betrag: Zahl.cent($0.value)) }
            .sorted { $0.betrag > $1.betrag }
    }

    var ohneFaelligkeitsmonat: [Posten] {
        filter { $0.aktiv && $0.art != .einnahme && $0.fehltMonat }
    }
}

// MARK: - Szenario („Was wäre, wenn …?“)

struct Szenario: Equatable {
    /// Posten, die im Szenario wegfallen (z. B. gekündigter Vertrag).
    var weggelassen: Set<UUID> = []
    var mehrSparen: Double = 0
    var mehrEinkommen: Double = 0

    var istLeer: Bool { weggelassen.isEmpty && mehrSparen == 0 && mehrEinkommen == 0 }

    func kennzahlen(posten: [Posten]) -> Kennzahlen {
        var k = Kennzahlen(posten: posten.filter { !weggelassen.contains($0.id) })
        k.einnahmen = Zahl.cent(k.einnahmen + mehrEinkommen)
        k.sparen = Zahl.cent(k.sparen + mehrSparen)
        return k
    }
}
