import XCTest
@testable import Finanzmappe

/// Prüft die Rechenlogik. Läuft auf GitHub vor jedem Release – schlägt ein Test fehl,
/// wird keine neue Version veröffentlicht.
/// Hinweis: Nur ausgedachte Beispielwerte, keine echten Daten.
final class BerechnungenTests: XCTestCase {

    private func posten(_ name: String, _ art: PostenArt, _ betrag: Double,
                        rhythmus: Rhythmus = .monatlich, tag: Int? = 1, monat: Int? = nil,
                        jahr: Int? = nil, seit: String? = nil, endetAm: String? = nil,
                        aktiv: Bool = true) -> Posten {
        Posten(name: name, art: art, kategorie: art.standardKategorie, betrag: betrag,
               rhythmus: rhythmus, tag: tag, monat: monat, aktiv: aktiv,
               jahr: jahr, seit: seit, endetAm: endetAm)
    }

    // MARK: Kennzahlen

    func testKennzahlenRechnenJahresbetraegeAufDenMonatUm() {
        let liste = [
            posten("Gehalt", .einnahme, 3000),
            posten("Miete", .ausgabe, 1000),
            posten("Versicherung", .ausgabe, 1200, rhythmus: .jaehrlich, monat: 9),
            posten("Beitrag", .ausgabe, 60, rhythmus: .vierteljaehrlich, monat: 2),
            posten("Sparplan", .sparen, 200),
            posten("Pausiert", .ausgabe, 50, aktiv: false),
        ]
        let k = Kennzahlen(posten: liste, jahr: 2026, monat: 5)
        XCTAssertEqual(k.einnahmen, 3000)
        XCTAssertEqual(k.fixkosten, 1000)
        XCTAssertEqual(k.ruecklagen, 120, accuracy: 0.001)   // 1200/12 + 60/3
        XCTAssertEqual(k.sparen, 200)
        XCTAssertEqual(k.frei, 1680, accuracy: 0.001)
        XCTAssertEqual(k.sparquote, 200.0 / 3000.0, accuracy: 0.0001)
    }

    func testFaelligeMonateBeiQuartal() {
        let p = posten("Beitrag", .ausgabe, 60, rhythmus: .vierteljaehrlich, monat: 2)
        XCTAssertEqual(p.faelligeMonate, [2, 5, 8, 11])
        XCTAssertTrue(p.istFaellig(jahr: 2026, monat: 11))
        XCTAssertFalse(p.istFaellig(jahr: 2026, monat: 12))
    }

    func testTag31WirdImFebruarAufMonatsendeGekuerzt() {
        let liste = [posten("Strom", .ausgabe, 80, tag: 31)]
        let feb = liste.buchungen(jahr: 2026, monat: 2)
        XCTAssertEqual(feb.first?.tag, 28)
        let schaltjahr = liste.buchungen(jahr: 2028, monat: 2)
        XCTAssertEqual(schaltjahr.first?.tag, 29)
    }

    // MARK: Einmalige Posten

    func testEinmaligeAusgabeWirdBisZurFaelligkeitAngespart() {
        // Angelegt im Oktober 2026, fällig im Januar 2027 → Okt, Nov, Dez ansparen.
        let urlaub = posten("Urlaub", .ausgabe, 900, rhythmus: .einmalig, monat: 1, jahr: 2027, seit: "2026-10")
        XCTAssertEqual(urlaub.ansparMonate, 3)
        XCTAssertEqual(urlaub.monatsbetrag, 300, accuracy: 0.001)

        XCTAssertFalse(urlaub.zaehlt(jahr: 2026, monat: 9))
        XCTAssertTrue(urlaub.zaehlt(jahr: 2026, monat: 10))
        XCTAssertTrue(urlaub.zaehlt(jahr: 2026, monat: 12))
        XCTAssertFalse(urlaub.zaehlt(jahr: 2027, monat: 1))

        XCTAssertEqual(Kennzahlen(posten: [urlaub], jahr: 2026, monat: 11).ruecklagen, 300, accuracy: 0.001)
        XCTAssertEqual(Kennzahlen(posten: [urlaub], jahr: 2027, monat: 2).ruecklagen, 0)

        // Gebucht wird nur im Fälligkeitsmonat – mit dem vollen Betrag.
        XCTAssertTrue([urlaub].buchungen(jahr: 2026, monat: 12).isEmpty)
        XCTAssertEqual([urlaub].buchungen(jahr: 2027, monat: 1).first?.betrag, 900)
        XCTAssertTrue(urlaub.istAbgelaufen(jahr: 2027, monat: 2))
    }

    func testEinmaligImSelbenMonatZaehltSofortVoll() {
        let reparatur = posten("Reparatur", .ausgabe, 400, rhythmus: .einmalig, monat: 3, jahr: 2027, seit: "2027-03")
        XCTAssertEqual(reparatur.ansparMonate, 1)
        XCTAssertEqual(Kennzahlen(posten: [reparatur], jahr: 2027, monat: 3).ruecklagen, 400)
    }

    func testEinmaligeEinnahmeZaehltNurImMonatDesEingangs() {
        let bonus = posten("Bonus", .einnahme, 1000, rhythmus: .einmalig, monat: 6, jahr: 2027, seit: "2027-01")
        XCTAssertEqual(Kennzahlen(posten: [bonus], jahr: 2027, monat: 5).einnahmen, 0)
        XCTAssertEqual(Kennzahlen(posten: [bonus], jahr: 2027, monat: 6).einnahmen, 1000)
    }

    func testBereinigtSetztAnsparbeginnUndEntferntLaufzeit() {
        let p = posten("Laptop", .ausgabe, 1200, rhythmus: .einmalig, monat: 12, jahr: 2030, endetAm: "2031-01").bereinigt
        XCTAssertNotNil(p.seit)
        XCTAssertNil(p.endetAm)
        let monatlich = posten("Abo", .ausgabe, 10, monat: 5, jahr: 2027).bereinigt
        XCTAssertNil(monatlich.monat)
        XCTAssertNil(monatlich.jahr)
    }

    // MARK: Laufzeiten

    func testPostenMitEnddatumZaehltDanachNichtMehr() {
        let kredit = posten("Kredit", .ausgabe, 250, endetAm: "2027-03")
        XCTAssertEqual(Kennzahlen(posten: [kredit], jahr: 2027, monat: 3).fixkosten, 250)
        XCTAssertEqual(Kennzahlen(posten: [kredit], jahr: 2027, monat: 4).fixkosten, 0)
        XCTAssertFalse([kredit].buchungen(jahr: 2027, monat: 4).contains { $0.posten.id == kredit.id })
        XCTAssertTrue(kredit.istAbgelaufen(jahr: 2027, monat: 4))
    }

    func testPostenMitStartZaehltErstAbStart() {
        let neu = posten("Neuer Vertrag", .ausgabe, 30, seit: "2027-01")
        XCTAssertEqual(Kennzahlen(posten: [neu], jahr: 2026, monat: 12).fixkosten, 0)
        XCTAssertEqual(Kennzahlen(posten: [neu], jahr: 2027, monat: 1).fixkosten, 30)
    }

    // MARK: Rücklagenkonto

    func testRuecklagenPrognoseErkenntEngpass() {
        // Jahreszahlung 1.200 € im März 2027, Rücklage dafür 100 €/Monat, dazu ein Sparposten aufs Tagesgeld.
        let versicherung = posten("Versicherung", .ausgabe, 1200, rhythmus: .jaehrlich, monat: 3)
        var sparen = posten("Polster", .sparen, 50)
        sparen.aufRuecklagenkonto = true
        let andererSparplan = posten("Depot", .sparen, 75)   // läuft nicht übers Tagesgeld
        let liste = [versicherung, sparen, andererSparplan]

        XCTAssertEqual(liste.ruecklagenZufluss(jahr: 2026, monat: 11), 150, accuracy: 0.001)
        XCTAssertEqual(liste.ruecklagenAbfluss(jahr: 2027, monat: 3), 1200)
        XCTAssertEqual(liste.ruecklagenAbfluss(jahr: 2027, monat: 2), 0)

        // Stand Ende Oktober 2026: 500 € → Nov–Feb +600 → 1.100, März +150 −1.200 → 50.
        let start = Monate.index(jahr: 2026, monat: 10)
        let p = liste.ruecklagenPrognose(startIndex: start, startStand: 500, bisIndex: start + 6)
        XCTAssertEqual(p.stand(amEndeVon: start + 4) ?? -1, 1100, accuracy: 0.001)
        XCTAssertEqual(p.stand(amEndeVon: start + 5) ?? -1, 50, accuracy: 0.001)
        XCTAssertNil(p.ersterEngpass)

        // Mit nur 0 € Start reicht es nicht: März endet bei −450.
        let knapp = liste.ruecklagenPrognose(startIndex: start, startStand: 0, bisIndex: start + 6)
        XCTAssertEqual(knapp.ersterEngpass?.index, start + 5)
        XCTAssertEqual(knapp.luecke, 450, accuracy: 0.001)
        // 450 € auf Nov–März (5 Monate) verteilt → 90 € mehr pro Monat.
        XCTAssertEqual(knapp.mehrProMonat(abIndex: start + 1) ?? 0, 90, accuracy: 0.001)
    }

    func testMonatlicheAusgabenLaufenNichtUebersRuecklagenkonto() {
        let miete = posten("Miete", .ausgabe, 800)
        XCTAssertEqual([miete].ruecklagenZufluss(jahr: 2026, monat: 11), 0)
        XCTAssertEqual([miete].ruecklagenAbfluss(jahr: 2026, monat: 11), 0)
    }

    // MARK: Betragsänderung

    func testBetragsaenderungAbMonatTeiltPostenAuf() {
        let miete = posten("Miete", .ausgabe, 800)
        let ab = Monate.index(jahr: 2027, monat: 1)
        let liste = [miete].mitBetragsaenderung(miete.id, neuerBetrag: 850, abIndex: ab)
        XCTAssertEqual(liste.count, 2)
        XCTAssertEqual(Kennzahlen(posten: liste, jahr: 2026, monat: 12).fixkosten, 800)
        XCTAssertEqual(Kennzahlen(posten: liste, jahr: 2027, monat: 1).fixkosten, 850)
        XCTAssertEqual(liste[0].endetAm, "2026-12")
        XCTAssertEqual(liste[0].ersetztDurch, liste[1].id)
        XCTAssertEqual(liste[1].seit, "2027-01")
        // Eine Preisänderung ist kein „Laufzeitende“ – kein Hinweis „Bald mehr frei“.
        XCTAssertNil(liste.filter { $0.ersetztDurch == nil && $0.endeIndex != nil }.first)
    }

    func testBetragsaenderungVorStartAendertNurBetrag() {
        let neu = posten("Neu", .ausgabe, 20, seit: "2027-05")
        let liste = [neu].mitBetragsaenderung(neu.id, neuerBetrag: 25, abIndex: Monate.index(jahr: 2027, monat: 3))
        XCTAssertEqual(liste.count, 1)
        XCTAssertEqual(liste[0].betrag, 25)
    }

    // MARK: Schlussrate

    func testSchlussrateWirdAlsEinmaligeAusgabeAngespart() {
        var kredit = posten("Autofinanzierung", .ausgabe, 300, endetAm: "2027-03")
        kredit.schlussrate = 6000
        XCTAssertEqual(kredit.schlussrateIndex, Monate.index(jahr: 2027, monat: 4))
        // Ab Oktober 2026 bis April 2027: 6 Monate (Okt–März) → 1.000 €/Monat.
        XCTAssertEqual(kredit.schlussrateProMonat(ab: Monate.index(jahr: 2026, monat: 10)) ?? 0, 1000, accuracy: 0.001)

        let sr = kredit.schlussratenPosten(seit: "2026-10")
        XCTAssertNotNil(sr)
        XCTAssertEqual(sr?.gehoertZu, kredit.id)
        XCTAssertEqual(sr?.rhythmus, .einmalig)
        XCTAssertEqual(sr?.monat, 4)
        XCTAssertEqual(sr?.jahr, 2027)
        let liste = [kredit, sr!]
        // Bis März: Rate + Ansparen; April: Rate weg, Schlussrate wird bezahlt.
        let maerz = Kennzahlen(posten: liste, jahr: 2027, monat: 3)
        XCTAssertEqual(maerz.fixkosten, 300)
        XCTAssertEqual(maerz.ruecklagen, 1000, accuracy: 0.001)
        XCTAssertEqual(liste.ruecklagenAbfluss(jahr: 2027, monat: 4), 6000)
        XCTAssertEqual(Kennzahlen(posten: liste, jahr: 2027, monat: 5).ausgaben, 0)
    }

    func testAnschlussfinanzierungLaeuftWeiterUndGibtNichtsFrei() {
        var kredit = posten("Kredit", .ausgabe, 300, endetAm: "2035-03")
        kredit.schlussrate = 6000
        XCTAssertNotNil([kredit].naechstesLaufzeitende())

        let anschluss = kredit.anschlussPosten(rate: 250)
        XCTAssertEqual(anschluss?.seit, "2035-04")
        XCTAssertEqual(anschluss?.rhythmus, .monatlich)
        XCTAssertEqual(anschluss?.gehoertZu, kredit.id)
        let liste = [kredit, anschluss!]
        XCTAssertEqual(Kennzahlen(posten: liste, jahr: 2035, monat: 3).fixkosten, 300)
        XCTAssertEqual(Kennzahlen(posten: liste, jahr: 2035, monat: 4).fixkosten, 250)
        XCTAssertEqual(liste.ruecklagenAbfluss(jahr: 2035, monat: 4), 0)
        // Weder „Bald mehr frei“ noch Schlussrate-Warnung.
        XCTAssertNil(liste.naechstesLaufzeitende())
        XCTAssertNil(kredit.anschlussPosten(rate: 0))
    }

    func testUmbuchungUndGirokontoVerlauf() {
        let gehalt = posten("Gehalt", .einnahme, 3000, tag: 28)
        let miete = posten("Miete", .ausgabe, 1000, tag: 1)
        let jahres = posten("Versicherung", .ausgabe, 600, rhythmus: .jaehrlich, tag: 15, monat: 3)
        let liste = [gehalt, miete, jahres]

        let u = liste.umbuchung(jahr: 2027, monat: 3)
        XCTAssertEqual(u?.aufsRuecklagenkonto, 50)
        XCTAssertEqual(u?.zurueck, 600)
        XCTAssertEqual(u?.zahlungen.count, 1)
        XCTAssertEqual(liste.umbuchung(jahr: 2027, monat: 4)?.zurueck, 0)

        // Mit Rücklagenkonto: Jahreszahlung kommt vom Tagesgeld, am 1. gehen Miete + 50 € Umbuchung ab.
        let v = liste.girokontoVerlauf(jahr: 2027, monat: 3, startStand: 500, mitRuecklagenkonto: true)
        XCTAssertEqual(v.count, 31)
        let alltag = 1950.0 / 31
        XCTAssertEqual(v[0], 500 - 1000 - 50 - alltag, accuracy: 0.01)
        XCTAssertEqual(v[30], 500, accuracy: 0.05)   // alles verplant → Monatsende wie Start

        // Ohne Rücklagenkonto: Jahreszahlung am 15. direkt vom Girokonto.
        let ohne = liste.girokontoVerlauf(jahr: 2027, monat: 3, startStand: 500, mitRuecklagenkonto: false)
        XCTAssertEqual(ohne[14] - ohne[13], -600 - alltag, accuracy: 0.02)
    }

    func testUmbuchungMitDauerauftrag() {
        let miete = posten("Miete", .ausgabe, 1000, tag: 1)
        let jahres = posten("Versicherung", .ausgabe, 600, rhythmus: .jaehrlich, tag: 15, monat: 3)
        let liste = [miete, jahres]

        // Noch kein Dauerauftrag: App schlägt ihn vor, im März zusätzlich Rückholung.
        let maerz = liste.umbuchungsHinweis(jahr: 2027, monat: 3, tag: 2, dauerauftrag: 0)
        XCTAssertEqual(maerz?.dauerauftrag, .einrichten(50))
        XCTAssertEqual(maerz?.zurueck, 600)
        XCTAssertEqual(maerz?.neuerDauerauftrag, 50)

        // Dauerauftrag läuft und passt: im April nichts zu tun, im März nur zurückholen.
        XCTAssertNil(liste.umbuchungsHinweis(jahr: 2027, monat: 4, tag: 2, dauerauftrag: 50))
        let nurZurueck = liste.umbuchungsHinweis(jahr: 2027, monat: 3, tag: 2, dauerauftrag: 50)
        XCTAssertEqual(nurZurueck?.dauerauftrag, .passt)
        XCTAssertEqual(nurZurueck?.zurueck, 600)
        XCTAssertNil(nurZurueck?.neuerDauerauftrag)

        // Betrag passt nicht mehr.
        XCTAssertEqual(liste.umbuchungsHinweis(jahr: 2027, monat: 4, tag: 2, dauerauftrag: 40)?.dauerauftrag,
                       .aendern(von: 40, auf: 50))

        // Nach dem 10.: nur noch Änderungen zum nächsten Monatsersten – ohne Dauerauftrag gar nichts.
        let neu = posten("Beitrag", .ausgabe, 120, rhythmus: .jaehrlich, tag: 1, monat: 9, seit: "2027-05")
        let mitNeu = liste + [neu]
        XCTAssertNil(mitNeu.umbuchungsHinweis(jahr: 2027, monat: 4, tag: 15, dauerauftrag: 0))
        let spaeter = mitNeu.umbuchungsHinweis(jahr: 2027, monat: 4, tag: 15, dauerauftrag: 50)
        XCTAssertEqual(spaeter?.dauerauftrag, .aendern(von: 50, auf: 60))
        XCTAssertEqual(spaeter?.monatIndex, Monate.index(jahr: 2027, monat: 5))
        XCTAssertNil(mitNeu.umbuchungsHinweis(jahr: 2027, monat: 4, tag: 15, dauerauftrag: 60))

        // Nichts fließt mehr aufs Rücklagenkonto: Dauerauftrag löschen.
        XCTAssertEqual([miete].umbuchungsHinweis(jahr: 2027, monat: 4, tag: 2, dauerauftrag: 50)?.dauerauftrag,
                       .aendern(von: 50, auf: 0))
        XCTAssertNil([miete].umbuchungsHinweis(jahr: 2027, monat: 4, tag: 2, dauerauftrag: 0))
    }

    func testAlleZweiJahre() {
        let tuev = posten("Prüfung", .ausgabe, 240, rhythmus: .zweijaehrlich, tag: 10, monat: 5, jahr: 2027)
        XCTAssertEqual(tuev.monatsbetrag, 10)
        XCTAssertTrue(tuev.istFaellig(jahr: 2027, monat: 5))
        XCTAssertFalse(tuev.istFaellig(jahr: 2028, monat: 5))
        XCTAssertTrue(tuev.istFaellig(jahr: 2029, monat: 5))
        XCTAssertFalse(tuev.istFaellig(jahr: 2027, monat: 6))
        XCTAssertEqual(tuev.bereinigt.jahr, 2027)
        XCTAssertEqual(tuev.naechsteFaelligkeit(ab: Monate.index(jahr: 2027, monat: 6)), Monate.index(jahr: 2029, monat: 5))
        XCTAssertEqual([tuev].ruecklagenAbfluss(jahr: 2028, monat: 5), 0)
        XCTAssertEqual([tuev].ruecklagenAbfluss(jahr: 2029, monat: 5), 240)
        var ohneJahr = tuev
        ohneJahr.jahr = nil
        XCTAssertTrue(ohneJahr.fehltMonat)
    }

    func testSparzielSchreibtSichFort() {
        let rate = posten("Sparplan", .sparen, 100, seit: "2026-01")
        let ziel = Sparziel(name: "Urlaub", zielbetrag: 1000, stand: 300, postenID: rate.id, standAm: "2026-10")
        let jetzt = Monate.index(jahr: 2027, monat: 1)
        let z = ziel.aktualisiert(posten: [rate], jetzt: jetzt)
        XCTAssertEqual(z.stand, 600)          // Nov, Dez, Jan
        XCTAssertEqual(z.monatlich, 100)
        XCTAssertEqual(z.standAm, "2027-01")
        // Erneut aktualisiert im selben Monat: nichts doppelt.
        XCTAssertEqual(z.aktualisiert(posten: [rate], jetzt: jetzt).stand, 600)
        // Ohne Verknüpfung bleibt alles, wie es ist.
        let frei = Sparziel(name: "X", zielbetrag: 500, stand: 50, monatlich: 20)
        XCTAssertEqual(frei.aktualisiert(posten: [rate], jetzt: jetzt).stand, 50)
        // Pausierter Posten zählt nicht.
        var pause = rate
        pause.aktiv = false
        XCTAssertEqual(ziel.aktualisiert(posten: [pause], jetzt: jetzt).stand, 300)
    }

    func testOhneEnddatumKeineSchlussrate() {
        var p = posten("Kredit", .ausgabe, 100)
        p.schlussrate = 1000
        XCTAssertNil(p.bereinigt.schlussrate)
        XCTAssertNil(p.schlussratenPosten(seit: "2026-10"))
    }

    func testBetragsaenderungNimmtSchlussrateMit() {
        var kredit = posten("Kredit", .ausgabe, 300, endetAm: "2028-12")
        kredit.schlussrate = 5000
        let sr = kredit.schlussratenPosten(seit: "2026-10")!
        let liste = [kredit, sr].mitBetragsaenderung(kredit.id, neuerBetrag: 320, abIndex: Monate.index(jahr: 2027, monat: 1))
        let nachfolger = liste.first { $0.seit == "2027-01" }!
        XCTAssertEqual(nachfolger.schlussrate, 5000)
        XCTAssertNil(liste.first { $0.id == kredit.id }?.schlussrate)
        XCTAssertEqual(liste.first { $0.rhythmus == .einmalig }?.gehoertZu, nachfolger.id)
    }

    // MARK: Assistent

    func testKategorieErkennung() {
        XCTAssertEqual(KategorieErkennung.vorschlag(fuer: "Netflix Premium"), .abos)
        XCTAssertEqual(KategorieErkennung.vorschlag(fuer: "Stadtwerke Strom"), .wohnen)
        XCTAssertEqual(KategorieErkennung.vorschlag(fuer: "KFZ-Versicherung"), .mobilitaet)
        XCTAssertEqual(KategorieErkennung.vorschlag(fuer: "Hausratversicherung"), .versicherungen)
        XCTAssertEqual(KategorieErkennung.vorschlag(fuer: "Telekom DSL"), .kommunikation)
        XCTAssertEqual(KategorieErkennung.vorschlag(fuer: "ETF-Sparplan"), .sparen)
        XCTAssertEqual(KategorieErkennung.vorschlag(fuer: "O2 Handyvertrag"), .kommunikation)
        XCTAssertEqual(KategorieErkennung.vorschlag(fuer: "GEZ"), .gebuehren)
        XCTAssertNil(KategorieErkennung.vorschlag(fuer: "Xyz"))
    }

    func testKategorieErkennungBekannteAnbieter() {
        let erwartet: [(String, Kategorie)] = [
            ("Claude", .abos), ("Claude Pro", .abos), ("claude.ai", .abos), ("Chat GPT", .abos),
            ("ChatGPT Plus", .abos), ("Disney+", .abos), ("RTL+", .abos), ("Apple TV+", .abos),
            ("PS Plus", .abos), ("Zeitungsabo", .abos), ("MagentaTV", .abos), ("Audible", .abos),
            ("eon", .wohnen), ("E.ON", .wohnen), ("E-ON Strom", .wohnen), ("Vattenfall", .wohnen),
            ("Octopus Energy", .wohnen), ("Gaskosten", .wohnen),
            ("Allianz", .versicherungen), ("HUK-Coburg", .versicherungen), ("R+V", .versicherungen),
            ("Risikolebensversicherung", .versicherungen), ("Rentenversicherung", .sparen),
            ("Aldi Talk", .kommunikation), ("Magenta Zuhause", .kommunikation), ("congstar", .kommunikation),
            ("Lohnsteuerhilfe", .gebuehren), ("Kirchensteuer", .gebuehren), ("Kontofuhrung", .gebuehren),
            ("Rente", .gehalt), ("Nettogehalt", .gehalt), ("Netto", .lebenshaltung),
            ("Kindergarten", .lebenshaltung), ("TUV", .mobilitaet), ("Tiefgarage", .mobilitaet),
        ]
        for (name, kategorie) in erwartet {
            XCTAssertEqual(KategorieErkennung.vorschlag(fuer: name), kategorie, name)
        }
        // Keine Fehltreffer durch Wortteile
        for name in ["Espresso", "Transport", "Preiserhöhung", "Ergotherapie", "Zauberkasten", "Gastro", "Normal"] {
            XCTAssertNil(KategorieErkennung.vorschlag(fuer: name), name)
        }
    }

    func testWofuerBeiMehrdeutigenAnbietern() {
        // Nur der Anbieter → fragen
        for name in ["ADAC", "Allianz", "Allianz Versicherung AG", "HUK-Coburg", "R+V", "Telekom", "E.ON",
                     "Stadtwerke München", "Amazon", "Sparkasse", "Finanzamt"] {
            XCTAssertFalse(ZweckErkennung.zwecke(fuer: name).isEmpty, name)
        }
        // Zweck steht schon im Namen oder Name ist eindeutig → nicht fragen
        for name in ["ADAC Kfz-Versicherung", "Allianz Haftpflicht", "Telekom Internet", "E.ON Strom",
                     "Amazon Prime", "Netflix", "Zollstock"] {
            XCTAssertTrue(ZweckErkennung.zwecke(fuer: name).isEmpty, name)
        }
        XCTAssertTrue(ZweckErkennung.zwecke(fuer: "ADAC").contains { $0.text == "Kfz-Versicherung" && $0.kategorie == .mobilitaet })
    }

    func testWofuerBeiUnbekanntemVersicherer() {
        // Unbekannter Name, aber Kategorie Versicherungen → fragen
        XCTAssertFalse(ZweckErkennung.zwecke(fuer: "Musterversicherer", kategorie: .versicherungen).isEmpty)
        XCTAssertTrue(ZweckErkennung.zwecke(fuer: "Musterversicherer", kategorie: .sonstiges).isEmpty)
        // Nach Klick auf „Kfz-Versicherung“ (Kategorie Mobilität) bleibt die Zeile sichtbar.
        XCTAssertFalse(ZweckErkennung.zwecke(fuer: "Musterversicherer", kategorie: .mobilitaet,
                                             gewaehlt: "Kfz-Versicherung").isEmpty)
        // Zweck steht im Namen → nicht fragen
        XCTAssertTrue(ZweckErkennung.zwecke(fuer: "Hausratversicherung", kategorie: .versicherungen).isEmpty)
        XCTAssertTrue(ZweckErkennung.zwecke(fuer: "Brillenversicherung", kategorie: .versicherungen).isEmpty)
        // Alter Name als Zweck beim Umbenennen
        XCTAssertTrue(ZweckErkennung.nenntZweck("Hausratversicherung"))
        XCTAssertTrue(ZweckErkennung.nenntZweck("Strom"))
        XCTAssertFalse(ZweckErkennung.nenntZweck("Netflix"))
        // Frühere Form (Zweck in der Notiz) wird zu Bezeichnung + Anbieter.
        var p = posten("Musterversicherer", .ausgabe, 5)
        p.kategorie = .versicherungen
        p.notiz = "Hausratversicherung"
        let neu = p.mitAnbieterFeld
        XCTAssertEqual(neu.name, "Hausratversicherung")
        XCTAssertEqual(neu.anbieter, "Musterversicherer")
        XCTAssertEqual(neu.notiz, "")
        XCTAssertEqual(neu.anzeigeName, "Hausratversicherung · Musterversicherer")
    }

    func testWofuerBeiAutobanken() {
        for name in ["Toyota Financial Services", "VW Bank", "Mercedes-Benz Bank", "Toyota"] {
            let z = ZweckErkennung.zwecke(fuer: name)
            XCTAssertTrue(z.contains { $0.text == "Finanzierung" && $0.kategorie == .mobilitaet }, name)
        }
        XCTAssertTrue(ZweckErkennung.zwecke(fuer: "Toyota Leasing").isEmpty)
        // Jede Bank, auch unbekannte, bietet Kredit und Finanzierung an
        for name in ["Musterbank", "Sparda-Bank", "Kreissparkasse Musterstadt", "Sparkasse"] {
            XCTAssertTrue(ZweckErkennung.zwecke(fuer: name).contains { $0.text == "Kredit" }, name)
        }
        XCTAssertTrue(ZweckErkennung.zwecke(fuer: "Musterbank Kredit").isEmpty)
        // „Finanzierung“ als Zweck → Laufzeit-Frage wie bei „Autofinanzierung“
        var p = posten("Musterbank", .ausgabe, 250)
        XCTAssertFalse(p.deutetAufLaufzeit)
        p.notiz = "Finanzierung"
        XCTAssertTrue(p.deutetAufLaufzeit)
    }

    func testAnzeigeNameMitAnbieter() {
        var kfz = posten("Kfz-Versicherung", .ausgabe, 10)
        XCTAssertEqual(kfz.anzeigeName, "Kfz-Versicherung")
        kfz.anbieter = "ADAC"
        XCTAssertEqual(kfz.anzeigeName, "Kfz-Versicherung · ADAC")
        // Steht der Anbieter schon im Namen, nicht doppelt.
        var strom = posten("E.ON Strom", .ausgabe, 80)
        strom.anbieter = "E.ON"
        XCTAssertEqual(strom.anzeigeName, "E.ON Strom")
        // Notizen bleiben Notizen.
        var netflix = posten("Netflix", .ausgabe, 10)
        netflix.notiz = "mit Familie geteilt"
        XCTAssertEqual(netflix.anzeigeName, "Netflix")
        XCTAssertEqual(netflix.mitAnbieterFeld, netflix)
    }

    func testUmstellungAufAnbieterFeld() {
        var adac = posten("ADAC", .ausgabe, 120, rhythmus: .jaehrlich, monat: 3)
        adac.notiz = "Kfz-Versicherung"
        var lang = posten("ADAC", .ausgabe, 50)
        lang.notiz = "Eine lange Notiz, die bestimmt kein Zweck ist und bleiben soll"
        var finanzierung = posten("Musterbank", .ausgabe, 250, endetAm: "2028-05")
        finanzierung.notiz = "Finanzierung"
        finanzierung.schlussrate = 5000
        let schlussrate = finanzierung.schlussratenPosten(seit: "2026-10")!
        var d = AppDaten(posten: [adac, lang, finanzierung, schlussrate])
        XCTAssertTrue(d.anbieterUmstellen())
        XCTAssertEqual(d.posten[0].name, "Kfz-Versicherung")
        XCTAssertEqual(d.posten[0].anbieter, "ADAC")
        XCTAssertEqual(d.posten[1].name, "ADAC")
        XCTAssertEqual(d.posten[2].anzeigeName, "Finanzierung · Musterbank")
        // Verknüpfte Schlussrate zieht mit.
        XCTAssertEqual(d.posten[3].name, "Schlussrate Finanzierung")
        XCTAssertEqual(d.posten[3].anbieter, "Musterbank")
        // Zweites Mal ändert sich nichts mehr.
        XCTAssertFalse(d.anbieterUmstellen())
    }

    func testAnbieterUndZweckTrennen() {
        XCTAssertEqual(ZweckErkennung.aufteilen("ADAC Kfz-Versicherung")?.zweck, "Kfz-Versicherung")
        XCTAssertEqual(ZweckErkennung.aufteilen("ADAC Kfz-Versicherung")?.anbieter, "ADAC")
        XCTAssertEqual(ZweckErkennung.aufteilen("Strom E.ON")?.anbieter, "E.ON")
        XCTAssertEqual(ZweckErkennung.aufteilen("Telekom Internet")?.zweck, "Internet")
        // Produktnamen und eindeutige Namen bleiben
        for name in ["Amazon Prime", "Apple Music", "Netflix", "Stadtwerke Bonn", "Hausratversicherung"] {
            XCTAssertNil(ZweckErkennung.aufteilen(name), name)
        }
    }

    func testAnbieterVorschlaegeZurBezeichnung() {
        XCTAssertTrue(AnbieterVorschlag.bekannte(fuer: "Strom").contains("E.ON"))
        XCTAssertTrue(AnbieterVorschlag.bekannte(fuer: "Gas").contains("Vattenfall"))
        XCTAssertTrue(AnbieterVorschlag.bekannte(fuer: "Kfz-Versicherung").contains("ADAC"))
        XCTAssertTrue(AnbieterVorschlag.bekannte(fuer: "Hausratversicherung").contains("Allianz"))
        XCTAssertTrue(AnbieterVorschlag.bekannte(fuer: "Handyvertrag").contains("Telekom"))
        XCTAssertTrue(AnbieterVorschlag.bekannte(fuer: "Kreditkarte").contains("DKB"))
        XCTAssertTrue(AnbieterVorschlag.bekannte(fuer: "Leasing").contains("VW Bank"))
        for name in ["Netflix", "Miete", "Kfz-Steuer", "Gastro", ""] {
            XCTAssertTrue(AnbieterVorschlag.bekannte(fuer: name).isEmpty, name)
        }
        // Eigene Anbieter mit gleicher Kategorie zuerst, höchstens fünf Knöpfe
        var eigene = posten("Haftpflicht", .ausgabe, 5)
        eigene.kategorie = .versicherungen
        eigene.anbieter = "Musterversicherer"
        let k = AnbieterVorschlag.knoepfe(name: "Hausrat", kategorie: .versicherungen, eingabe: "", posten: [eigene])
        XCTAssertEqual(k.first, "Musterversicherer")
        XCTAssertEqual(k.count, 5)
        // Beim Tippen filtern, fertig eingetragen → keine Knöpfe mehr
        XCTAssertEqual(AnbieterVorschlag.knoepfe(name: "Strom", kategorie: .wohnen, eingabe: "vat", posten: []), ["Vattenfall"])
        XCTAssertEqual(AnbieterVorschlag.knoepfe(name: "Strom", kategorie: .wohnen, eingabe: "e.on", posten: []), [])
        // Passt nichts zur Bezeichnung, sucht die App in allen bekannten Anbietern.
        XCTAssertEqual(AnbieterVorschlag.knoepfe(name: "Sonstwas", kategorie: .sonstiges, eingabe: "Vatt", posten: []), ["Vattenfall"])
    }

    func testKeineRatenFrageBeiSteuerKreditkarteVersicherung() {
        for name in ["Finanzamt", "Kreditkarte", "Kfz-Versicherung", "Kfz-Steuer", "Kontoführung"] {
            XCTAssertFalse(posten(name, .ausgabe, 10).deutetAufLaufzeit, name)
        }
        for name in ["Autofinanzierung", "Kredit", "Leasing", "Toyota Financial Services"] {
            XCTAssertTrue(posten(name, .ausgabe, 10).deutetAufLaufzeit, name)
        }
    }

    func testEinnahmenUndSparenHabenFesteKategorie() {
        var gehalt = posten("Gehalt", .einnahme, 3000)
        gehalt.kategorie = .abos
        gehalt.anbieter = "Firma"
        XCTAssertEqual(gehalt.bereinigt.kategorie, .gehalt)
        XCTAssertEqual(gehalt.bereinigt.anbieter, "")
        var spar = posten("ETF", .sparen, 100)
        spar.kategorie = .sonstiges
        XCTAssertEqual(spar.bereinigt.kategorie, .sparen)
    }

    func testEnergieanbieterSindWechselbar() {
        XCTAssertTrue(posten("E.ON", .ausgabe, 80).istTypischWechselbar)
        XCTAssertTrue(posten("Vattenfall", .ausgabe, 80).istTypischWechselbar)
        XCTAssertFalse(posten("Gastro", .ausgabe, 80).istTypischWechselbar)
    }

    func testWechselWeckerMonatlicherVertrag() {
        var strom = posten("Strom", .ausgabe, 80)
        let jetzt = Monate.index(jahr: 2027, monat: 6)
        XCTAssertTrue(strom.wechselWeckerAktiv)
        XCTAssertNotNil(strom.wechselGrund(jetzt: jetzt))          // noch nie verglichen
        strom.geprueftAm = "2027-01"
        XCTAssertNil(strom.wechselGrund(jetzt: jetzt))             // vor 5 Monaten verglichen
        XCTAssertNotNil(strom.wechselGrund(jetzt: Monate.index(jahr: 2028, monat: 1)))
        strom.wechselWecker = false
        XCTAssertNil(strom.wechselGrund(jetzt: jetzt))
        XCTAssertFalse(posten("Miete", .ausgabe, 800).wechselWeckerAktiv)
    }

    func testWechselWeckerVertragsbindung() {
        var handy = posten("Handyvertrag", .ausgabe, 30)
        handy.kategorie = .kommunikation
        handy.bindungBis = "2027-08"
        // Kosten laufen nach der Bindung weiter.
        XCTAssertEqual(Kennzahlen(posten: [handy], jahr: 2027, monat: 9).fixkosten, 30)
        // Während der Bindung keine Erinnerung, erst 2 Monate vor Ende.
        XCTAssertNil(handy.wechselGrund(jetzt: Monate.index(jahr: 2027, monat: 2)))
        XCTAssertNotNil(handy.wechselGrund(jetzt: Monate.index(jahr: 2027, monat: 6)))
        handy.geprueftAm = "2027-06"
        XCTAssertNil(handy.wechselGrund(jetzt: Monate.index(jahr: 2027, monat: 7)))
        // Bindung + Enddatum schließen sich aus.
        var beides = handy
        beides.endetAm = "2028-01"
        XCTAssertNil(beides.bereinigt.bindungBis)
    }

    func testWechselWeckerJahresvertragKurzVorVerlaengerung() {
        var vers = posten("Haftpflichtversicherung", .ausgabe, 60, rhythmus: .jaehrlich, monat: 9)
        vers.kategorie = .versicherungen
        XCTAssertNil(vers.wechselGrund(jetzt: Monate.index(jahr: 2027, monat: 5)))      // 4 Monate vorher
        XCTAssertNotNil(vers.wechselGrund(jetzt: Monate.index(jahr: 2027, monat: 7)))   // 2 Monate vorher
        vers.geprueftAm = "2027-07"
        XCTAssertNil(vers.wechselGrund(jetzt: Monate.index(jahr: 2027, monat: 8)))
        // Im nächsten Jahr wieder
        XCTAssertNotNil(vers.wechselGrund(jetzt: Monate.index(jahr: 2028, monat: 8)))
    }

    func testKuendigungsfristBeiJahresvertrag() {
        var vers = posten("Haftpflichtversicherung", .ausgabe, 60, rhythmus: .jaehrlich, monat: 1)
        vers.kategorie = .versicherungen
        vers.kuendigungsfrist = 3
        // Verlängerung im Januar 2028 → Kündigung bis Ende September 2027, letzte Zahlung Januar 2027.
        let k = vers.kuendigungsTermin(ab: Monate.index(jahr: 2027, monat: 7))
        XCTAssertEqual(k?.stichtag, Monate.index(jahr: 2027, monat: 9))
        XCTAssertEqual(k?.letzterMonat, Monate.index(jahr: 2027, monat: 12))
        XCTAssertNil(vers.wechselGrund(jetzt: Monate.index(jahr: 2027, monat: 6)))       // 3 Monate vorher
        XCTAssertNotNil(vers.wechselGrund(jetzt: Monate.index(jahr: 2027, monat: 7)))    // 2 Monate vorher
        XCTAssertTrue(vers.wechselGrund(jetzt: Monate.index(jahr: 2027, monat: 9))?.contains("30. September 2027") ?? false)
        // Frist verpasst: keine Erinnerung mehr, nächster Termin erst im Jahr darauf.
        XCTAssertNil(vers.wechselGrund(jetzt: Monate.index(jahr: 2027, monat: 10)))
        XCTAssertEqual(vers.kuendigungsTermin(ab: Monate.index(jahr: 2027, monat: 10))?.stichtag,
                       Monate.index(jahr: 2028, monat: 9))
        // „Behalten“ hält bis zum nächsten Jahr.
        vers.geprueftAm = "2027-07"
        XCTAssertNil(vers.wechselGrund(jetzt: Monate.index(jahr: 2027, monat: 8)))
        XCTAssertNotNil(vers.wechselGrund(jetzt: Monate.index(jahr: 2028, monat: 8)))
        // Auch Verträge, die nicht typisch gewechselt werden, erinnern mit Frist.
        var verein = posten("Verein", .ausgabe, 90, rhythmus: .jaehrlich, monat: 1)
        XCTAssertFalse(verein.wechselWeckerAktiv)
        verein.kuendigungsfrist = 3
        XCTAssertTrue(verein.wechselWeckerAktiv)
    }

    func testKuendigungsfristBeiVertragsbindung() {
        var handy = posten("Handyvertrag", .ausgabe, 30)
        handy.kategorie = .kommunikation
        handy.bindungBis = "2027-08"
        handy.kuendigungsfrist = 1
        let k = handy.kuendigungsTermin(ab: Monate.index(jahr: 2027, monat: 2))
        XCTAssertEqual(k?.stichtag, Monate.index(jahr: 2027, monat: 7))
        XCTAssertEqual(k?.letzterMonat, Monate.index(jahr: 2027, monat: 8))
        XCTAssertNil(handy.wechselGrund(jetzt: Monate.index(jahr: 2027, monat: 4)))
        XCTAssertNotNil(handy.wechselGrund(jetzt: Monate.index(jahr: 2027, monat: 5)))
        // Im letzten Bindungsmonat ist die Frist schon vorbei.
        XCTAssertNil(handy.wechselGrund(jetzt: Monate.index(jahr: 2027, monat: 8)))
        // Gekündigt: endet mit der Bindung, Frist und Bindung fallen weg.
        handy.endetAm = Monate.schluessel(jahr: 2027, monat: 8)
        let b = handy.bereinigt
        XCTAssertNil(b.bindungBis)
        XCTAssertNil(b.kuendigungsfrist)
        XCTAssertEqual(Kennzahlen(posten: [b], jahr: 2027, monat: 9).fixkosten, 0)
    }

    func testLetzterMonatNachKuendigung() {
        let jetzt = Monate.index(jahr: 2027, monat: 3)
        XCTAssertEqual(posten("Streaming", .ausgabe, 10).letzterMonatNachKuendigung(ab: jetzt), jetzt)
        let jahresAbo = posten("Jahresabo", .ausgabe, 90, rhythmus: .jaehrlich, monat: 6)
        XCTAssertEqual(jahresAbo.letzterMonatNachKuendigung(ab: jetzt), Monate.index(jahr: 2027, monat: 5))
        var gebunden = posten("Fitness", .ausgabe, 30)
        gebunden.bindungBis = "2027-12"
        XCTAssertEqual(gebunden.letzterMonatNachKuendigung(ab: jetzt), Monate.index(jahr: 2027, monat: 12))
    }

    func testAboCheck() {
        var a = posten("Streaming", .ausgabe, 10)
        a.kategorie = .abos
        var b = posten("Musik", .ausgabe, 150, rhythmus: .jaehrlich, monat: 4)
        b.kategorie = .abos
        var c = posten("Fitness", .ausgabe, 30)
        c.kategorie = .freizeit
        var pausiert = a
        pausiert.id = UUID()
        pausiert.aktiv = false
        var gekuendigt = a
        gekuendigt.id = UUID()
        gekuendigt.endetAm = "2027-12"
        let jetzt = Monate.index(jahr: 2027, monat: 6)
        let abos = [a, b, c, pausiert, gekuendigt, posten("Miete", .ausgabe, 800)].laufendeAbos(jetzt: jetzt)
        XCTAssertEqual(abos.map(\.name), ["Fitness", "Musik", "Streaming"])   // teuerste zuerst
        XCTAssertEqual(abos.reduce(0.0) { $0 + $1.jahresbetrag }, 630, accuracy: 0.001)
        XCTAssertTrue(AboCheck.faellig(letzterCheck: nil, jetzt: jetzt, anzahlAbos: 3))
        XCTAssertFalse(AboCheck.faellig(letzterCheck: nil, jetzt: jetzt, anzahlAbos: 1))
        XCTAssertFalse(AboCheck.faellig(letzterCheck: "2026-08", jetzt: jetzt, anzahlAbos: 3))
        XCTAssertTrue(AboCheck.faellig(letzterCheck: "2026-06", jetzt: jetzt, anzahlAbos: 3))
    }

    func testKuendigungsfristWirdGelesenUndGeschrieben() throws {
        var p = posten("Vertrag", .ausgabe, 20, rhythmus: .jaehrlich, monat: 3)
        p.kuendigungsfrist = 3
        let daten = try JSONEncoder().encode(p)
        XCTAssertEqual(try JSONDecoder().decode(Posten.self, from: daten).kuendigungsfrist, 3)
        let alt = #"{"name":"Alt","art":"ausgabe","kategorie":"abos","betrag":5}"#.data(using: .utf8)!
        XCTAssertNil(try JSONDecoder().decode(Posten.self, from: alt).kuendigungsfrist)
    }

    // MARK: Ziele & Szenario

    func testSparzielMonateBisZiel() {
        var k = Kennzahlen()
        k.fixkosten = 1000
        var ziel = Sparziel.notgroschen()   // automatisch: 3 × 1000
        ziel.stand = 1000
        ziel.monatlich = 250
        XCTAssertEqual(ziel.ziel(bei: k), 3000)
        XCTAssertEqual(ziel.monateBisZiel(bei: k), 8)
        XCTAssertEqual(ziel.monateBisZiel(bei: k, zusaetzlich: 250), 4)
        ziel.monatlich = 0
        XCTAssertNil(ziel.monateBisZiel(bei: k))
    }

    func testSzenarioLaesstPostenWegUndRechnetZusaetze() {
        let gehalt = posten("Gehalt", .einnahme, 2000)
        let abo = posten("Abo", .ausgabe, 20)
        var s = Szenario()
        s.weggelassen = [abo.id]
        s.mehrEinkommen = 100
        s.mehrSparen = 50
        let k = s.kennzahlen(posten: [gehalt, abo])
        XCTAssertEqual(k.einnahmen, 2100)
        XCTAssertEqual(k.fixkosten, 0)
        XCTAssertEqual(k.sparen, 50)
        XCTAssertEqual(k.frei, 2050)
    }

    // MARK: Eingaben & Datenformat

    func testZahlenEingabe() {
        XCTAssertEqual(Zahl.wert("24,95"), 24.95)
        XCTAssertEqual(Zahl.wert("1.608"), 1608)
        XCTAssertEqual(Zahl.wert("1.608,50"), 1608.5)
        XCTAssertEqual(Zahl.wert("24.95"), 24.95)
        XCTAssertEqual(Zahl.wert("-120"), -120)
        XCTAssertEqual(Zahl.wert("900 €"), 900)
        XCTAssertNil(Zahl.wert(""))
        XCTAssertNil(Zahl.wert("abc"))
    }

    func testMonatsIndex() {
        XCTAssertEqual(Monate.index(schluessel: "2026-12").map { Monate.ausIndex($0 + 1).jahr }, 2027)
        XCTAssertEqual(Monate.schluessel(jahr: 2027, monat: 3), "2027-03")
        XCTAssertNil(Monate.index(schluessel: "2027-13"))
    }

    func testAltesDatenformatVersion1WirdGelesen() throws {
        let json = """
        {"version":1,"geaendert":700000000,
         "posten":[{"id":"6F9619FF-8B86-D011-B42D-00C04FC964FF","name":"Miete","art":"ausgabe",
                    "kategorie":"wohnen","betrag":800,"rhythmus":"monatlich","tag":1,"notiz":"","aktiv":true}],
         "verlauf":[{"id":"2026-09","einnahmen":2000,"fixkosten":800,"ruecklagen":0,"sparen":100,"notiz":""}]}
        """
        let daten = try JSONDecoder().decode(AppDaten.self, from: Data(json.utf8))
        XCTAssertEqual(daten.posten.count, 1)
        XCTAssertNil(daten.posten[0].endetAm)
        XCTAssertNil(daten.posten[0].jahr)
        XCTAssertEqual(daten.verlauf.first?.abgeschlossen, false)
        XCTAssertEqual(daten.verlauf.first?.automatisch, false)
        XCTAssertTrue(daten.ziele.isEmpty)
    }

    func testUnbekannterRhythmusFaelltAufMonatlichZurueck() throws {
        let json = #"{"name":"X","art":"ausgabe","kategorie":"neu-unbekannt","betrag":5,"rhythmus":"woechentlich"}"#
        let p = try JSONDecoder().decode(Posten.self, from: Data(json.utf8))
        XCTAssertEqual(p.rhythmus, .monatlich)
        XCTAssertEqual(p.kategorie, .sonstiges)
    }
}
