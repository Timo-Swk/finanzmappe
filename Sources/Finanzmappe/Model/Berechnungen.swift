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

    /// Kennzahlen eines Monats (Standard: aktueller Monat). Berücksichtigt Laufzeiten
    /// und einmalige Posten, die nur in ihren Ansparmonaten zählen.
    init(posten: [Posten], jahr: Int? = nil, monat: Int? = nil) {
        let h = Monate.heute()
        let j = jahr ?? h.jahr
        let m = monat ?? h.monat
        for p in posten where p.zaehlt(jahr: j, monat: m) {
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
            .filter { $0.aktiv && $0.istFaellig(jahr: jahr, monat: monat) }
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
            for p in self where p.aktiv && p.art != .einnahme && p.rhythmus != .monatlich && p.istFaellig(jahr: j, monat: m) {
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
        let h = Monate.heute()
        for p in self where p.art == art && p.zaehlt(jahr: h.jahr, monat: h.monat) {
            summen[p.kategorie, default: 0] += p.monatsbetrag
        }
        return summen
            .map { KategorieSumme(kategorie: $0.key, betrag: Zahl.cent($0.value)) }
            .sorted { $0.betrag > $1.betrag }
    }

    var ohneFaelligkeitsmonat: [Posten] {
        filter { $0.aktiv && $0.art != .einnahme && $0.fehltMonat }
    }

    /// Der nächste Posten, dessen Laufzeit endet – und ab welchem Monat er wegfällt.
    func naechstesLaufzeitende() -> (posten: Posten, abIndex: Int)? {
        let jetzt = Monate.aktuellerIndex()
        // Finanzierungen mit Anschlussfinanzierung geben nichts frei.
        let mitAnschluss = Set(compactMap { $0.istEinmalig ? nil : $0.gehoertZu })
        return self
            .filter { $0.aktiv && !$0.istEinmalig && $0.art != .einnahme && $0.ersetztDurch == nil
                && !mitAnschluss.contains($0.id) }
            .compactMap { p -> (posten: Posten, abIndex: Int)? in
                guard let e = p.endeIndex, e >= jetzt else { return nil }
                return (p, e + 1)
            }
            .min { $0.abIndex < $1.abIndex }
    }

    /// Einmalige Ausgaben, die noch bevorstehen, nach Datum sortiert.
    var bevorstehendeEinmalige: [Posten] {
        let jetzt = Monate.aktuellerIndex()
        return self
            .filter { $0.aktiv && $0.istEinmalig && $0.art != .einnahme && ($0.faelligIndex ?? -1) >= jetzt }
            .sorted { ($0.faelligIndex ?? 0) < ($1.faelligIndex ?? 0) }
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

// MARK: - Rücklagenkonto (z. B. Tagesgeld)

/// Ein Monat in der Prognose des Rücklagenkontos.
struct RuecklagenMonat: Identifiable {
    var id: Int { index }
    let index: Int
    let zufluss: Double
    let abfluss: Double
    /// Stand am Monatsende.
    let stand: Double
    var datum: Date {
        let t = Monate.ausIndex(index)
        return Monate.datum(jahr: t.jahr, monat: t.monat)
    }
}

/// Voraussichtlicher Verlauf des Rücklagenkontos: monatlich kommen die Rücklagen für
/// Jahres-/Quartals-/Einmalzahlungen und die Sparposten fürs Rücklagenkonto dazu,
/// die fälligen Zahlungen gehen ab (Geld wird dafür aufs Girokonto zurückgeholt).
struct RuecklagenPrognose {
    let startIndex: Int
    let startStand: Double
    let monate: [RuecklagenMonat]

    var tiefster: RuecklagenMonat? { monate.min { $0.stand < $1.stand } }

    /// Fehlbetrag am tiefsten Punkt (0 = reicht).
    var luecke: Double { max(0, -(tiefster?.stand ?? 0)) }

    /// Erster Monat, in dem das Konto ins Minus rutschen würde.
    var ersterEngpass: RuecklagenMonat? { monate.first { $0.stand < 0 } }

    /// Um wie viel die monatliche Rücklage ab jetzt steigen müsste, damit es bis zum Engpass reicht.
    func mehrProMonat(abIndex jetzt: Int) -> Double? {
        guard let e = ersterEngpass else { return nil }
        let monateBisDahin = max(e.index - jetzt + 1, 1)
        return Zahl.cent(-e.stand / Double(monateBisDahin))
    }

    func stand(amEndeVon index: Int) -> Double? {
        if index == startIndex { return startStand }
        return monate.first { $0.index == index }?.stand
    }
}

extension Array where Element == Posten {
    /// Was in diesem Monat aufs Rücklagenkonto fließt.
    func ruecklagenZufluss(jahr: Int, monat: Int) -> Double {
        var summe = 0.0
        for p in self where p.zaehlt(jahr: jahr, monat: monat) {
            if p.art == .ausgabe && p.rhythmus != .monatlich { summe += p.monatsbetrag }
            if p.art == .sparen && p.aufRuecklagenkonto { summe += p.monatsbetrag }
        }
        return Zahl.cent(summe)
    }

    /// Was in diesem Monat aus den Rücklagen bezahlt wird.
    func ruecklagenAbfluss(jahr: Int, monat: Int) -> Double {
        Zahl.cent(self
            .filter { $0.aktiv && $0.art == .ausgabe && $0.rhythmus != .monatlich && $0.istFaellig(jahr: jahr, monat: monat) }
            .reduce(0.0) { $0 + $1.betrag })
    }

    /// Prognose ab dem Ende des Monats `startIndex` (bekannter Stand) bis einschließlich `bisIndex`.
    func ruecklagenPrognose(startIndex: Int, startStand: Double, bisIndex: Int) -> RuecklagenPrognose {
        var stand = startStand
        var monate: [RuecklagenMonat] = []
        if bisIndex > startIndex {
            for i in (startIndex + 1)...bisIndex {
                let t = Monate.ausIndex(i)
                let zu = ruecklagenZufluss(jahr: t.jahr, monat: t.monat)
                let ab = ruecklagenAbfluss(jahr: t.jahr, monat: t.monat)
                stand = Zahl.cent(stand + zu - ab)
                monate.append(RuecklagenMonat(index: i, zufluss: zu, abfluss: ab, stand: stand))
            }
        }
        return RuecklagenPrognose(startIndex: startIndex, startStand: startStand, monate: monate)
    }
}
