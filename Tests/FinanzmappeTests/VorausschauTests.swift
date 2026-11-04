import XCTest
@testable import Finanzmappe

/// Vorausschau aus dem Kontoauszug: seltene Abbuchungen, ausbleibende seltene Zahlungen, teure Monate.
/// Nur ausgedachte Namen, Beträge und Mandate.
final class VorausschauTests: XCTestCase {

    private let oktober = Monate.index(jahr: 2026, monat: 10)
    private let november = Monate.index(jahr: 2026, monat: 11)

    private func u(_ datum: String, _ betrag: Double, _ name: String, text: String = "", mandat: String = "") -> Umsatz {
        Umsatz(datum: datum, betrag: betrag, name: name, buchungstext: text, mandat: mandat)
    }

    private func auszug(_ liste: [Umsatz], von: (Int, Int, Int), bis: (Int, Int, Int)) -> Kontoauszug {
        Kontoauszug(umsaetze: liste, vorgemerkt: 0, von: Tage.nummer(von.0, von.1, von.2), bis: Tage.nummer(bis.0, bis.1, bis.2))
    }

    private var gehalt: Posten {
        Posten(name: "Gehalt", art: .einnahme, kategorie: .gehalt, betrag: 3000, tag: 30)
    }

    // MARK: Seltene Abbuchungen

    func testVierteljaehrlicheAbbuchungWirdEingeplant() throws {
        var d = AppDaten(posten: [gehalt])
        d.uebernimm(auszug([
            u("2026-08-15", -55.08, "Beitragsdienst", text: "FOLGELASTSCHRIFT", mandat: "R-1"),
            u("2026-11-01", -55.08, "Beitragsdienst", text: "FOLGELASTSCHRIFT", mandat: "R-1")
        ], von: (2026, 8, 1), bis: (2026, 11, 2)))

        let liste = d.auszugVorschlaege(jetzt: november)
        XCTAssertEqual(liste.count, 1)
        let v = try XCTUnwrap(liste.first)
        XCTAssertEqual(v.id, "auszug-selten-m:/R-1")
        XCTAssertTrue(v.titel.contains("pro Quartal"))

        let neu = v.anwenden(d)
        let p = try XCTUnwrap(neu.posten.last)
        XCTAssertEqual(p.rhythmus, .vierteljaehrlich)
        XCTAssertEqual(p.betrag, 55.08, accuracy: 0.001)
        XCTAssertEqual(p.monat, 11)
        XCTAssertEqual(p.tag, 1)
        XCTAssertEqual(p.seit, "2026-08")
        XCTAssertEqual(p.umsatzKennung, "m:/R-1")
        // Danach erkennt die App beide Abbuchungen als diesen Posten – kein Vorschlag mehr.
        XCTAssertTrue(neu.auszugVorschlaege(jetzt: november).isEmpty)
    }

    func testEinmaligeLastschriftVorKnappEinemJahrIstVermutlichJaehrlich() throws {
        var d = AppDaten(posten: [gehalt])
        d.uebernimm(auszug([
            u("2026-01-20", -120, "Versicherungsverein", text: "LASTSCHRIFT", mandat: "K-7"),
            // Ein einzelner Kartenkauf ist kein Vertrag → kein Vorschlag.
            u("2026-02-10", -80, "Elektromarkt", text: "KARTENZAHLUNG")
        ], von: (2026, 1, 1), bis: (2026, 11, 2)))

        let liste = d.auszugVorschlaege(jetzt: november)
        XCTAssertEqual(liste.map(\.id), ["auszug-selten-m:/K-7"])
        let v = try XCTUnwrap(liste.first)
        XCTAssertTrue(v.titel.hasPrefix("Jedes Jahr?"))
        let p = try XCTUnwrap(v.anwenden(d).posten.last)
        XCTAssertEqual(p.rhythmus, .jaehrlich)
        XCTAssertEqual(p.monat, 1)
        XCTAssertEqual(p.tag, 20)
        XCTAssertEqual(p.betrag, 120, accuracy: 0.001)
    }

    func testSelteneAbbuchungWirdPassendemPostenZugeordnet() throws {
        // Geplant im März, abgebucht wird aber im August und November.
        let rundfunk = Posten(name: "Rundfunkbeitrag", art: .ausgabe, kategorie: .gebuehren, betrag: 55.08,
                              rhythmus: .vierteljaehrlich, tag: 15, monat: 3)
        var d = AppDaten(posten: [gehalt, rundfunk])
        d.uebernimm(auszug([
            u("2026-08-01", -55.08, "Beitragsdienst", text: "FOLGELASTSCHRIFT", mandat: "R-1"),
            u("2026-11-01", -55.08, "Beitragsdienst", text: "FOLGELASTSCHRIFT", mandat: "R-1")
        ], von: (2026, 7, 1), bis: (2026, 11, 2)))

        let v = try XCTUnwrap(d.auszugVorschlaege(jetzt: november).first)
        XCTAssertEqual(v.id, "auszug-zuordnen-m:/R-1-\(rundfunk.id.uuidString)")
        let neu = v.anwenden(d)
        let p = try XCTUnwrap(neu.posten.first { $0.id == rundfunk.id })
        XCTAssertEqual(p.umsatzKennung, "m:/R-1")
        XCTAssertEqual(p.monat, 11)
        XCTAssertEqual(p.tag, 1)
        XCTAssertTrue(neu.auszugVorschlaege(jetzt: november).isEmpty)
    }

    func testAusbleibendeSelteneZahlungWirdGemeldet() throws {
        let rundfunk = Posten(name: "Rundfunkbeitrag", art: .ausgabe, kategorie: .gebuehren, betrag: 55.08,
                              rhythmus: .vierteljaehrlich, tag: 15, monat: 8)
        var d = AppDaten(posten: [rundfunk])
        d.uebernimm(auszug([
            u("2026-08-15", -55.08, "Beitragsdienst", text: "FOLGELASTSCHRIFT", mandat: "R-1")
        ], von: (2026, 8, 1), bis: (2026, 11, 30)))

        let f = try XCTUnwrap(d.fehlendeAbbuchungen(d.abgleich(), jetzt: november).first)
        XCTAssertEqual(f.posten.id, rundfunk.id)
        XCTAssertEqual(f.monat, november)
        XCTAssertEqual(f.zuletzt, Monate.index(jahr: 2026, monat: 8))

        // Zehn Tage Luft: am 20. November noch nicht melden.
        var frueh = AppDaten(posten: [rundfunk])
        frueh.uebernimm(auszug([
            u("2026-08-15", -55.08, "Beitragsdienst", text: "FOLGELASTSCHRIFT", mandat: "R-1")
        ], von: (2026, 8, 1), bis: (2026, 11, 20)))
        XCTAssertTrue(frueh.fehlendeAbbuchungen(frueh.abgleich(), jetzt: november).isEmpty)
    }

    // MARK: Teure Monate

    func testTeurerMonatWirdRechtzeitigEingeplant() throws {
        var liste: [Umsatz] = []
        // November 2025 bis September 2026: jeden Monat 300 € im Supermarkt (drei Einkäufe).
        for k in Monate.index(jahr: 2025, monat: 11)...Monate.index(jahr: 2026, monat: 9) {
            let t = Monate.ausIndex(k)
            for tag in [5, 12, 19] {
                liste.append(u(Umsatz.datum(jahr: t.jahr, monat: t.monat, tag: tag), -100, "Supermarkt", text: "KARTENZAHLUNG"))
            }
        }
        // Im Dezember kam deutlich mehr dazu – und ein Einzelfall ab 500 €, der nicht zählt.
        liste.append(u("2025-12-10", -250, "Spielwarenladen", text: "KARTENZAHLUNG"))
        liste.append(u("2025-12-15", -300, "Elektromarkt", text: "KARTENZAHLUNG"))
        liste.append(u("2025-12-20", -900, "Moebelhaus", text: "KARTENZAHLUNG"))
        var d = AppDaten(posten: [gehalt])
        d.uebernimm(auszug(liste, von: (2025, 11, 1), bis: (2026, 10, 3)))

        let vorschlaege = d.auszugVorschlaege(jetzt: oktober)
        XCTAssertEqual(vorschlaege.map(\.id), ["vorschau-teuer-2026-12"])
        let v = try XCTUnwrap(vorschlaege.first)
        XCTAssertTrue(v.titel.contains("Dezember"))
        XCTAssertTrue(v.text.contains("Elektromarkt"))
        XCTAssertTrue(v.text.contains("550"))

        let neu = v.anwenden(d)
        let p = try XCTUnwrap(neu.posten.last)
        XCTAssertEqual(p.rhythmus, .einmalig)
        XCTAssertEqual(p.betrag, 550, accuracy: 0.001)
        XCTAssertEqual(p.monat, 12)
        XCTAssertEqual(p.jahr, 2026)
        XCTAssertEqual(p.seit, "2026-10")
        // Eingeplant → kein Vorschlag mehr.
        XCTAssertTrue(neu.auszugVorschlaege(jetzt: oktober).isEmpty)
        // „Nein danke“ gilt.
        XCTAssertTrue(d.auszugVorschlaege(jetzt: oktober, uebersprungen: ["vorschau-teuer-2026-12"]).isEmpty)
    }

    func testOhneVorjahrKeinTeurerMonat() {
        var liste: [Umsatz] = []
        for k in Monate.index(jahr: 2026, monat: 3)...Monate.index(jahr: 2026, monat: 9) {
            let t = Monate.ausIndex(k)
            liste.append(u(Umsatz.datum(jahr: t.jahr, monat: t.monat, tag: 5), -100 - Double(k % 3) * 40, "Supermarkt", text: "KARTENZAHLUNG"))
        }
        var d = AppDaten(posten: [gehalt])
        d.uebernimm(auszug(liste, von: (2026, 3, 1), bis: (2026, 10, 3)))
        XCTAssertTrue(d.auszugVorschlaege(jetzt: oktober).isEmpty)
    }
}
