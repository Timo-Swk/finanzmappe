import XCTest
@testable import Finanzmappe

/// Ziel-Autopilot, Verteilung von Extra-Geld und Girokonto-Puffer. Nur ausgedachte Beispielwerte.
final class ZielAutopilotTests: XCTestCase {

    private let november = Monate.index(jahr: 2026, monat: 11)

    private func posten(_ name: String, _ art: PostenArt, _ betrag: Double, tag: Int = 1) -> Posten {
        Posten(name: name, art: art, kategorie: art.standardKategorie, betrag: betrag, tag: tag)
    }

    // MARK: Nötige Rate

    func testNoetigeRateAufFuenfEuroAufgerundet() {
        let z = Sparziel(name: "Urlaub", zielbetrag: 1200, stand: 0, bis: "2027-10")
        // Dezember bis Oktober = 11 Monate → 109,09 € → 110 €
        XCTAssertEqual(z.noetigeRate(bei: Kennzahlen(), jetzt: november), 110)
        XCTAssertNil(Sparziel(name: "Ohne", zielbetrag: 1200).noetigeRate(bei: Kennzahlen(), jetzt: november))
        XCTAssertNil(Sparziel(name: "Vorbei", zielbetrag: 1200, bis: "2026-11").noetigeRate(bei: Kennzahlen(), jetzt: november))
    }

    // MARK: Autopilot

    func testZielOhneSparpostenBekommtNeuenSparposten() throws {
        let ziel = Sparziel(name: "Urlaub", zielbetrag: 1200, stand: 0, standAm: "2026-11", bis: "2027-10")
        let daten = AppDaten(posten: [posten("Gehalt", .einnahme, 3000)], ziele: [ziel])

        let v = try XCTUnwrap(daten.zielAutopilot(jetzt: november))
        XCTAssertEqual(v.knopf, "Einplanen")
        let neu = v.anwenden(daten)
        let z = try XCTUnwrap(neu.ziele.first)
        let p = try XCTUnwrap(neu.posten.first { $0.id == z.postenID })
        XCTAssertEqual(p.art, .sparen)
        XCTAssertEqual(p.betrag, 110)
        XCTAssertEqual(p.seit, "2026-12")
        XCTAssertEqual(Kennzahlen(posten: neu.posten, jahr: 2026, monat: 11).sparen, 0)
        XCTAssertEqual(Kennzahlen(posten: neu.posten, jahr: 2026, monat: 12).sparen, 110)
        // Passt jetzt – kein neuer Vorschlag, auch nicht im nächsten Monat.
        XCTAssertNil(neu.zielAutopilot(jetzt: november))
        XCTAssertNil(neu.zielAutopilot(jetzt: november + 1))
    }

    func testZuNiedrigeRateWirdErhoeht() throws {
        let spar = posten("Urlaubskasse", .sparen, 50)
        let ziel = Sparziel(name: "Urlaub", zielbetrag: 1200, stand: 0, postenID: spar.id, standAm: "2026-11", bis: "2027-10")
        let daten = AppDaten(posten: [posten("Gehalt", .einnahme, 3000), spar], ziele: [ziel])

        let neu = try XCTUnwrap(daten.zielAutopilot(jetzt: november)).anwenden(daten)
        let z = try XCTUnwrap(neu.ziele.first)
        XCTAssertNotEqual(z.postenID, spar.id)
        XCTAssertEqual(neu.posten.first { $0.id == z.postenID }?.betrag, 110)
        XCTAssertEqual(neu.posten.first { $0.id == spar.id }?.endetAm, "2026-11")
    }

    func testUmschichtenZwischenZielenVorFreiemGeld() throws {
        let pa = posten("Kasse A", .sparen, 100)
        let pb = posten("Kasse B", .sparen, 150)
        // A braucht 200 € (1.000 € in 5 Monaten), B nur 50 € (1.200 € in 24 Monaten).
        let a = Sparziel(name: "A", zielbetrag: 1000, postenID: pa.id, standAm: "2026-11", bis: "2027-04")
        let b = Sparziel(name: "B", zielbetrag: 1200, postenID: pb.id, standAm: "2026-11", bis: "2028-11")
        let daten = AppDaten(posten: [posten("Gehalt", .einnahme, 3000), pa, pb], ziele: [b, a])

        let plan = daten.zielVerteilung(jetzt: november)
        XCTAssertEqual(plan.count, 2)
        XCTAssertEqual(plan.first { $0.zielID == a.id }?.neu, 200)
        XCTAssertEqual(plan.first { $0.zielID == b.id }?.neu, 50)

        let neu = try XCTUnwrap(daten.zielAutopilot(jetzt: november)).anwenden(daten)
        XCTAssertEqual(Kennzahlen(posten: neu.posten, jahr: 2026, monat: 12).sparen, 250)
    }

    func testReichtDasFreieGeldNichtWirdEsSpaeter() throws {
        let ziel = Sparziel(name: "Umzug", zielbetrag: 1000, standAm: "2026-11", bis: "2027-04")
        let daten = AppDaten(posten: [posten("Gehalt", .einnahme, 1000), posten("Miete", .ausgabe, 900)], ziele: [ziel])

        let r = try XCTUnwrap(daten.zielVerteilung(jetzt: november).first)
        XCTAssertEqual(r.neu, 100)
        XCTAssertEqual(r.verspaetet, november + 10)
        let v = try XCTUnwrap(daten.zielAutopilot(jetzt: november))
        XCTAssertTrue(v.text.contains("reicht das freie Geld nicht ganz"))
        // Wird das Girokonto knapp, nimmt der Autopilot kein freies Geld.
        XCTAssertTrue(daten.zielVerteilung(jetzt: november, freiesGeld: false).isEmpty)
    }

    func testZieleOhneTerminBleibenUnberuehrt() {
        let spar = posten("Kasse", .sparen, 10)
        let ziel = Sparziel(name: "Irgendwann", zielbetrag: 5000, postenID: spar.id, standAm: "2026-11")
        let daten = AppDaten(posten: [posten("Gehalt", .einnahme, 3000), spar], ziele: [ziel])
        XCTAssertNil(daten.zielAutopilot(jetzt: november))
    }

    // MARK: Extra-Geld verteilen

    func testExtraGeldAnteiligAufZieleOhneTerminUndAnlage() {
        let auto = posten("Autokasse", .sparen, 100)
        let anlage = posten("Geldanlage", .sparen, 300)
        let ziel = Sparziel(name: "Auto", zielbetrag: 5000, postenID: auto.id, standAm: "2026-11")
        let daten = AppDaten(posten: [posten("Gehalt", .einnahme, 3000), auto, anlage], ziele: [ziel])

        let teile = daten.verteileMehr(200, ab: november + 1, jetzt: november)
        XCTAssertEqual(teile.count, 2)
        XCTAssertEqual(teile.first { $0.posten.id == auto.id }?.betrag, 50)
        XCTAssertEqual(teile.first { $0.posten.id == anlage.id }?.betrag, 150)
    }

    func testExtraGeldErstFuerTerminDannNotgroschen() {
        let reise = posten("Reisekasse", .sparen, 50)
        let not = posten("Notgroschen-Konto", .sparen, 50)
        let anlage = posten("Geldanlage", .sparen, 300)
        let termin = Sparziel(name: "Reise", zielbetrag: 1200, postenID: reise.id, standAm: "2026-11", bis: "2027-10")
        let notgroschen = Sparziel(name: "Notgroschen", zielbetrag: nil, postenID: not.id, standAm: "2026-11")
        let daten = AppDaten(posten: [posten("Gehalt", .einnahme, 3000), posten("Miete", .ausgabe, 1000), reise, not, anlage],
                             ziele: [notgroschen, termin])

        let teile = daten.verteileMehr(200, ab: november + 1, jetzt: november)
        XCTAssertEqual(teile.map { $0.posten.id }, [reise.id, not.id])
        XCTAssertEqual(teile.map { $0.betrag }, [60, 140])   // Reise braucht 110 statt 50 €
    }

    // MARK: Girokonto-Puffer

    private func pufferDaten(start: Double) -> (AppDaten, Sparziel) {
        let kasse = posten("Urlaubskasse", .sparen, 100)
        let ziel = Sparziel(name: "Urlaub", zielbetrag: 5000, postenID: kasse.id, standAm: "2026-11")
        var oktober = MonatsEintrag(id: "2026-10")
        oktober.kontostand = start
        oktober.abgeschlossen = true
        // Frei bleiben 900 € im Monat, die gleichmäßig ausgegeben werden; Gehalt kommt am 28.
        let daten = AppDaten(posten: [posten("Gehalt", .einnahme, 2000, tag: 28), posten("Miete", .ausgabe, 1000), kasse],
                             verlauf: [oktober], ziele: [ziel])
        return (daten, ziel)
    }

    func testPufferWarntVorDemMinus() throws {
        let (daten, _) = pufferDaten(start: 2000)
        // Tiefster Punkt im November: 2.000 − 1.100 − 27 × 30 = 90 €
        XCTAssertNil(daten.girokontoEngpass(jetzt: november, tag: 5, mitRuecklagenkonto: true))
        let e = try XCTUnwrap(daten.girokontoEngpass(jetzt: november, tag: 5, mitRuecklagenkonto: true, puffer: 500))
        XCTAssertTrue(e.nurPuffer)
        XCTAssertEqual(e.monat, 11)
        XCTAssertEqual(e.tag, 27)
        XCTAssertEqual(e.stand, 90, accuracy: 0.01)
    }

    func testRestUeberDemPufferWandertInsZiel() throws {
        let (daten, ziel) = pufferDaten(start: 3000)
        XCTAssertNil(daten.pufferRest(jetzt: november, tag: 5, mitRuecklagenkonto: true, puffer: 0))
        // Tiefster Punkt 1.090 €, Puffer 500 € → 590 € übrig
        let v = try XCTUnwrap(daten.pufferRest(jetzt: november, tag: 5, mitRuecklagenkonto: true, puffer: 500))
        XCTAssertEqual(v.id, "vorschlag-puffer-2026-10")
        let neu = v.anwenden(daten)
        XCTAssertEqual(neu.ziele.first { $0.id == ziel.id }?.stand ?? 0, 590, accuracy: 0.01)
        XCTAssertEqual(neu.verlauf.first?.umgebucht, 590)
        XCTAssertEqual(neu.girokontoStart(jetzt: november)?.stand ?? 0, 2410, accuracy: 0.01)
        XCTAssertNil(neu.pufferRest(jetzt: november, tag: 5, mitRuecklagenkonto: true, puffer: 500))
    }

    // MARK: Dateiformat

    func testAlteDateienOhneNeueFelder() throws {
        let json = #"{"version":2,"posten":[],"verlauf":[{"id":"2026-10","kontostand":100}],"ziele":[{"name":"Urlaub","zielbetrag":1000,"stand":0,"monatlich":0}]}"#
        let d = try JSONDecoder().decode(AppDaten.self, from: Data(json.utf8))
        XCTAssertNil(d.ziele.first?.bis)
        XCTAssertEqual(d.verlauf.first?.umgebucht, 0)

        var mitTermin = Sparziel(name: "Urlaub", zielbetrag: 1000)
        mitTermin.bis = "2027-06"
        let wieder = try JSONDecoder().decode(Sparziel.self, from: JSONEncoder().encode(mitTermin))
        XCTAssertEqual(wieder.bisIndex, Monate.index(jahr: 2027, monat: 6))
    }
}
