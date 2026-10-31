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
        // O2 hat mehrere Produkte: Anbieter-Feld, Bezeichnung fragt der Editor.
        XCTAssertEqual(o2.posten.anbieter, "O2")
        XCTAssertEqual(o2.posten.name, "")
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

    func testMehrdeutigerAnbieterGehtInDenEditor() throws {
        let e = try verstehe("ADAC 120 jährlich")
        XCTAssertTrue(e.fehltZweck)
        XCTAssertFalse(e.vollstaendig)
        XCTAssertEqual(e.posten.anbieter, "ADAC")
        let kfz = try verstehe("ADAC Kfz-Versicherung 120 jährlich")
        XCTAssertTrue(kfz.vollstaendig)
        XCTAssertEqual(kfz.posten.name, "Kfz-Versicherung")
        XCTAssertEqual(kfz.posten.anbieter, "ADAC")
    }
}
