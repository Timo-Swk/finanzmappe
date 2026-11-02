import XCTest
@testable import Finanzmappe

/// Schnelleingabe in einer Zeile. Nur ausgedachte Beispielwerte, keine echten Daten.
final class SchnelleingabeTests: XCTestCase {
    private let heute = (jahr: 2026, monat: 10, tag: 31)

    private func verstehe(_ text: String) throws -> Schnelleingabe.Ergebnis {
        try XCTUnwrap(Schnelleingabe.verstehe(text, heute: heute))
    }

    func testMonatlichMitTag() throws {
        let e = try verstehe("Netflix 13,99 monatlich am 15.")
        XCTAssertTrue(e.vollstaendig)
        XCTAssertEqual(e.posten.name, "Netflix")
        XCTAssertEqual(e.posten.betrag, 13.99, accuracy: 0.001)
        XCTAssertEqual(e.posten.rhythmus, .monatlich)
        XCTAssertEqual(e.posten.tag, 15)
        XCTAssertEqual(e.posten.art, .ausgabe)
        XCTAssertEqual(e.posten.kategorie, .abos)
    }

    func testOhneRhythmusGiltMonatlich() throws {
        let e = try verstehe("Fitnessstudio 29,90€")
        XCTAssertEqual(e.posten.name, "Fitnessstudio")
        XCTAssertEqual(e.posten.betrag, 29.9, accuracy: 0.001)
        XCTAssertEqual(e.posten.rhythmus, .monatlich)
        XCTAssertNil(e.posten.tag)
    }

    func testJaehrlichImMonat() throws {
        let e = try verstehe("Kfz-Versicherung 480 jährlich im März")
        XCTAssertEqual(e.posten.name, "Kfz-Versicherung")
        XCTAssertEqual(e.posten.rhythmus, .jaehrlich)
        XCTAssertEqual(e.posten.monat, 3)
        XCTAssertEqual(e.posten.kategorie, .mobilitaet)
    }

    func testEinmaligNimmtNaechstesPassendesJahr() throws {
        let e = try verstehe("Geschenke 300 einmalig im Dezember")
        XCTAssertEqual(e.posten.rhythmus, .einmalig)
        XCTAssertEqual(e.posten.monat, 12)
        XCTAssertEqual(e.posten.jahr, 2026)
        let f = try verstehe("Urlaub 1.500 einmalig im Juli")
        XCTAssertEqual(f.posten.betrag, 1500)
        XCTAssertEqual(f.posten.jahr, 2027)
    }

    func testEinnahmeMitPlus() throws {
        let e = try verstehe("+ Gehalt 2.800 am 28.")
        XCTAssertEqual(e.posten.art, .einnahme)
        XCTAssertEqual(e.posten.kategorie, .gehalt)
        XCTAssertEqual(e.posten.betrag, 2800)
        XCTAssertEqual(e.posten.tag, 28)
        let f = try verstehe("+Nebenjob 450")
        XCTAssertEqual(f.posten.art, .einnahme)
        XCTAssertEqual(f.posten.name, "Nebenjob")
    }

    func testWeitereSchreibweisen() throws {
        XCTAssertEqual(try verstehe("Strom 85 pro Monat").posten.rhythmus, .monatlich)
        XCTAssertEqual(try verstehe("Zeitung 120 / Jahr").posten.rhythmus, .jaehrlich)
        let tuev = try verstehe("Prüfung 140 alle 2 Jahre im Mai 2027")
        XCTAssertEqual(tuev.posten.rhythmus, .zweijaehrlich)
        XCTAssertEqual(tuev.posten.betrag, 140)
        XCTAssertEqual(tuev.posten.jahr, 2027)
        XCTAssertEqual(tuev.posten.name, "Prüfung")
        let o2 = try verstehe("O2 19,99 zum 1.")
        XCTAssertEqual(o2.posten.name, "O2")
        XCTAssertEqual(o2.posten.tag, 1)
        let ab = try verstehe("Sparplan 100 ab Januar")
        XCTAssertEqual(ab.posten.art, .sparen)
        XCTAssertEqual(ab.posten.seit, "2027-01")
    }

    func testOhneBetragGehtInDenEditor() throws {
        let e = try verstehe("Handyvertrag monatlich")
        XCTAssertFalse(e.vollstaendig)
        XCTAssertEqual(e.posten.name, "Handyvertrag")
        XCTAssertNil(Schnelleingabe.verstehe("   ", heute: heute))
    }

    func testAnbieterUndZweckWerdenGetrennt() throws {
        // Nur ein Anbieter: keine Rückfrage, wird so angelegt.
        let e = try verstehe("ADAC 120 jährlich")
        XCTAssertTrue(e.vollstaendig)
        XCTAssertEqual(e.posten.name, "ADAC")
        let kfz = try verstehe("ADAC Kfz-Versicherung 120 jährlich")
        XCTAssertTrue(kfz.vollstaendig)
        XCTAssertEqual(kfz.posten.name, "Kfz-Versicherung")
        XCTAssertEqual(kfz.posten.anbieter, "ADAC")
    }

    func testEinmaligMitDatumGiltGenauDann() throws {
        // Datum heute oder schon vorbei: bleibt, wie es ist (nicht ins nächste Jahr/den nächsten Monat schieben).
        let e = try verstehe("Einmalig, Edeka, 13,09, 02.11.26")
        XCTAssertTrue(e.vollstaendig)
        XCTAssertEqual(e.posten.name, "Edeka")
        XCTAssertEqual(e.posten.betrag, 13.09, accuracy: 0.001)
        XCTAssertEqual(e.posten.rhythmus, .einmalig)
        XCTAssertEqual(e.posten.tag, 2)
        XCTAssertEqual(e.posten.monat, 11)
        XCTAssertEqual(e.posten.jahr, 2026)
        XCTAssertEqual(e.posten.kategorie, .lebenshaltung)
        XCTAssertTrue(e.beschreibung.contains("am 2. November 2026"), e.beschreibung)

        let vorbei = try verstehe("Edeka 25 einmalig 28.10.")
        XCTAssertEqual(vorbei.posten.monat, 10)
        XCTAssertEqual(vorbei.posten.jahr, 2026)
        XCTAssertEqual(vorbei.posten.tag, 28)

        // Datum vor dem Betrag wird nicht als Betrag gelesen.
        let vorne = try verstehe("Werkstatt 2.11.2026 180 einmalig")
        XCTAssertEqual(vorne.posten.betrag, 180)
        XCTAssertEqual(vorne.posten.tag, 2)
        XCTAssertEqual(vorne.posten.monat, 11)
        XCTAssertEqual(vorne.posten.name, "Werkstatt")

        let iso = try verstehe("Werkstatt 300 einmalig 2026-12-05")
        XCTAssertEqual(iso.posten.monat, 12)
        XCTAssertEqual(iso.posten.tag, 5)
    }

    func testEinmaligOhneDatumGiltHeute() throws {
        let e = try verstehe("Edeka 13,09 einmalig")
        XCTAssertEqual(e.posten.monat, 10)
        XCTAssertEqual(e.posten.jahr, 2026)
        XCTAssertEqual(e.posten.tag, 31)
        let gestern = try verstehe("Bäcker 4,50 einmalig gestern")
        XCTAssertEqual(gestern.posten.tag, 30)
        XCTAssertEqual(gestern.posten.monat, 10)
        XCTAssertEqual(gestern.posten.name, "Bäcker")
        let morgen = try verstehe("Bäcker 4,50 einmalig morgen")
        XCTAssertEqual(morgen.posten.tag, 1)
        XCTAssertEqual(morgen.posten.monat, 11)
        XCTAssertEqual(morgen.posten.jahr, 2026)
    }

    func testDatumErkennung() {
        XCTAssertNil(Schnelleingabe.datum("13,99"))
        XCTAssertNil(Schnelleingabe.datum("1.200"))
        XCTAssertNil(Schnelleingabe.datum("15."))
        XCTAssertNil(Schnelleingabe.datum("32.01.26"))
        XCTAssertEqual(Schnelleingabe.datum("02.11.")?.monat, 11)
        XCTAssertNil(Schnelleingabe.datum("02.11.")?.jahr)
        XCTAssertEqual(Schnelleingabe.datum("2.11.2026")?.jahr, 2026)
        XCTAssertEqual(Schnelleingabe.datum("02.11.26")?.jahr, 2026)
    }
}
