import XCTest
@testable import Finanzmappe

/// Kontoauszug einlesen und abgleichen. Nur ausgedachte Namen, Beträge und Kontonummern.
final class KontoauszugTests: XCTestCase {

    private let november = Monate.index(jahr: 2026, monat: 11)

    private let kopf = "\"Auftragskonto\";\"Buchungstag\";\"Valutadatum\";\"Buchungstext\";\"Verwendungszweck\";\"Glaeubiger ID\";\"Mandatsreferenz\";\"Kundenreferenz (End-to-End)\";\"Sammlerreferenz\";\"Lastschrift Ursprungsbetrag\";\"Auslagenersatz Ruecklastschrift\";\"Beguenstigter/Zahlungspflichtiger\";\"Kontonummer/IBAN\";\"BIC (SWIFT-Code)\";\"Betrag\";\"Waehrung\";\"Info\""

    private func zeile(_ datum: String, _ text: String, _ zweck: String, _ name: String, _ betrag: String,
                       glaeubiger: String = "", mandat: String = "", iban: String = "",
                       info: String = "Umsatz gebucht") -> String {
        "\"DE00000000000000000000\";\"\(datum)\";\"\(datum)\";\"\(text)\";\"\(zweck)\";\"\(glaeubiger)\";\"\(mandat)\";\"\";\"\";\"\";\"\";\"\(name)\";\"\(iban)\";\"\";\"\(betrag)\";\"EUR\";\"\(info)\""
    }

    private func u(_ datum: String, _ betrag: Double, _ name: String, zweck: String = "", text: String = "",
                   mandat: String = "", iban: String = "") -> Umsatz {
        Umsatz(datum: datum, betrag: betrag, name: name, zweck: zweck, buchungstext: text, iban: iban, mandat: mandat)
    }

    private func auszug(_ liste: [Umsatz], von: (Int, Int, Int) = (2026, 8, 1), bis: (Int, Int, Int) = (2026, 11, 2)) -> Kontoauszug {
        Kontoauszug(umsaetze: liste, vorgemerkt: 0, von: Tage.nummer(von.0, von.1, von.2), bis: Tage.nummer(bis.0, bis.1, bis.2))
    }

    private func posten(_ name: String, _ art: PostenArt, _ betrag: Double, tag: Int, anbieter: String = "") -> Posten {
        Posten(name: name, art: art, kategorie: art.standardKategorie, betrag: betrag, tag: tag, anbieter: anbieter)
    }

    // MARK: Einlesen

    func testLiestSparkassenCSVInWindows1252() throws {
        let csv = [kopf,
                   zeile("30.10.26", "LOHN GEHALT", "Lohn Oktober", "Müller Werkstatt GmbH", "2.345,67"),
                   zeile("15.10.26", "FOLGELASTSCHRIFT", "Abo \"\"Premium\"\"; Oktober", "Streamingdienst AB", "-12,99",
                         glaeubiger: "DE98ZZZ09999999999", mandat: "M-1"),
                   zeile("31.10.26", "KARTENZAHLUNG", "Einkauf", "Supermarkt", "-45,10", info: "Umsatz vorgemerkt")
        ].joined(separator: "\r\n") + "\r\n"
        let data = try XCTUnwrap(csv.data(using: .windowsCP1252))
        let a = try KontoauszugLeser.lese(data)

        XCTAssertEqual(a.umsaetze.count, 2)
        XCTAssertEqual(a.vorgemerkt, 1)
        let abo = a.umsaetze[0]
        XCTAssertEqual(abo.datum, "2026-10-15")
        XCTAssertEqual(abo.betrag, -12.99, accuracy: 0.001)
        XCTAssertEqual(abo.zweck, "Abo \"Premium\"; Oktober")
        XCTAssertEqual(abo.kennung, "m:DE98ZZZ09999999999/M-1")
        XCTAssertTrue(abo.istLastschriftOderDauerauftrag)
        let lohn = a.umsaetze[1]
        XCTAssertEqual(lohn.name, "Müller Werkstatt GmbH")
        XCTAssertEqual(lohn.betrag, 2345.67, accuracy: 0.001)
        XCTAssertEqual(a.von, Tage.nummer(2026, 10, 15))
        XCTAssertEqual(a.bis, Tage.nummer(2026, 10, 30))
    }

    func testOhnePassendeSpaltenGibtEsEinenFehler() {
        XCTAssertThrowsError(try KontoauszugLeser.lese(text: "a;b;c\n1;2;3\n"))
    }

    func testDatumUndTage() {
        XCTAssertEqual(KontoauszugLeser.datum("02.11.2026")?.tag, 2)
        XCTAssertEqual(KontoauszugLeser.datum("1.2.26")?.jahr, 2026)
        XCTAssertEqual(KontoauszugLeser.datum("2026-11-02")?.monat, 11)
        XCTAssertNil(KontoauszugLeser.datum("Buchungstag"))
        XCTAssertEqual(Tage.nummer(1970, 1, 1), 0)
        XCTAssertEqual(Tage.nummer(2026, 11, 2) - Tage.nummer(2026, 10, 31), 2)
        XCTAssertEqual(Tage.nummer(2028, 3, 1) - Tage.nummer(2028, 2, 28), 2)   // Schaltjahr
        let t = Tage.teile(Tage.nummer(2026, 12, 31))
        XCTAssertEqual(t.jahr, 2026); XCTAssertEqual(t.monat, 12); XCTAssertEqual(t.tag, 31)
    }

    func testNamenUndPayPal() {
        XCTAssertEqual(u("2026-10-01", -10, "SPOTIFY AB").schoenerName, "Spotify")
        XCTAssertEqual(u("2026-10-01", -10, "Stadtwerke Musterstadt GmbH").schoenerName, "Stadtwerke Musterstadt")
        let pp = u("2026-10-01", -9.99, "PayPal Europe S.a.r.l. et Cie S.C.A",
                   zweck: "1234 PP.5678.PP . Musikdienst Ltd, Ihr Einkauf bei Musikdienst Ltd", mandat: "PP-MANDAT")
        XCTAssertEqual(pp.haendler, "Musikdienst Ltd")
        XCTAssertEqual(pp.kennung, "n:musikdienst ltd")
        XCTAssertEqual(pp.schoenerName, "Musikdienst")
    }

    func testErneutesEinlesenZaehltNichtDoppelt() {
        var d = AppDaten()
        let erster = auszug([u("2026-09-01", -800, "Vermieter"), u("2026-10-01", -800, "Vermieter")],
                            von: (2026, 9, 1), bis: (2026, 10, 15))
        d.uebernimm(erster)
        d.uebernimm(erster)
        XCTAssertEqual(d.umsaetze.count, 2)
        d.uebernimm(auszug([u("2026-10-01", -800, "Vermieter"), u("2026-11-01", -800, "Vermieter")],
                           von: (2026, 10, 1), bis: (2026, 11, 2)))
        XCTAssertEqual(d.umsaetze.count, 3)
        XCTAssertEqual(d.auszuege, [AuszugZeitraum(von: Tage.nummer(2026, 9, 1), bis: Tage.nummer(2026, 11, 2))])
    }

    // MARK: Abgleich

    func testFindetPostenAmNamenUndAmBetrag() throws {
        let miete = posten("Miete", .ausgabe, 800, tag: 1)
        let gehalt = posten("Gehalt", .einnahme, 2000, tag: 30)
        let strom = posten("Strom", .ausgabe, 61, tag: 5)
        var d = AppDaten(posten: [miete, gehalt, strom])
        d.uebernimm(auszug([
            u("2026-09-01", -800, "Hausverwaltung Beispiel", zweck: "Miete September", text: "DAUERAUFTRAG", iban: "DE11222233334444555566"),
            u("2026-09-30", 2400, "Beispiel AG", zweck: "Lohn Oktober", text: "LOHN GEHALT"),
            // am Wochenende verschoben – rutscht in den nächsten Monat
            u("2026-10-02", -800, "Hausverwaltung Beispiel", zweck: "Miete Oktober", text: "DAUERAUFTRAG", iban: "DE11222233334444555566"),
            // nur am genauen Betrag zum geplanten Tag erkennbar
            u("2026-10-06", -61, "Energieversorger Nord", text: "FOLGELASTSCHRIFT", mandat: "E-77")
        ]))
        let a = d.abgleich()
        XCTAssertNotNil(a.umsatz(fuer: miete.id, monat: Monate.index(jahr: 2026, monat: 9)))
        XCTAssertEqual(a.umsatz(fuer: miete.id, monat: Monate.index(jahr: 2026, monat: 10))?.datum, "2026-10-02")
        XCTAssertEqual(a.umsatz(fuer: gehalt.id, monat: Monate.index(jahr: 2026, monat: 9))?.betrag, 2400)
        XCTAssertNotNil(a.umsatz(fuer: strom.id, monat: Monate.index(jahr: 2026, monat: 10)))
        // Gemerkt: Zahlungspartner am Posten
        XCTAssertEqual(d.posten.first { $0.id == miete.id }?.umsatzKennung, "i:DE11222233334444555566")
        XCTAssertEqual(d.posten.first { $0.id == strom.id }?.umsatzKennung, "m:/E-77")
    }

    func testNeuerBetragWirdVorgeschlagen() throws {
        let abo = posten("Streamingdienst", .ausgabe, 12.99, tag: 15)
        var d = AppDaten(posten: [posten("Gehalt", .einnahme, 3000, tag: 30), abo])
        d.uebernimm(auszug([
            u("2026-08-15", -12.99, "Streamingdienst AB", text: "FOLGELASTSCHRIFT", mandat: "S-1"),
            u("2026-09-15", -12.99, "Streamingdienst AB", text: "FOLGELASTSCHRIFT", mandat: "S-1"),
            u("2026-10-15", -14.99, "Streamingdienst AB", text: "FOLGELASTSCHRIFT", mandat: "S-1")
        ]))
        let v = try XCTUnwrap(d.auszugVorschlaege(jetzt: november).first { $0.id.hasPrefix("auszug-betrag-") })
        XCTAssertTrue(v.titel.contains("14,99"))
        let neu = v.anwenden(d)
        let alt = try XCTUnwrap(neu.posten.first { $0.id == abo.id })
        XCTAssertEqual(alt.endetAm, "2026-09")
        let nachfolger = try XCTUnwrap(neu.posten.first { $0.id == alt.ersetztDurch })
        XCTAssertEqual(nachfolger.betrag, 14.99, accuracy: 0.001)
        XCTAssertEqual(nachfolger.seit, "2026-10")
        // Danach passt alles – kein Vorschlag mehr.
        XCTAssertTrue(neu.auszugVorschlaege(jetzt: november).isEmpty)
    }

    func testSchwankenderBetragIstKeinNeuerPreis() {
        var d = AppDaten(posten: [posten("Handy", .ausgabe, 30, tag: 10)])
        d.uebernimm(auszug([
            u("2026-09-10", -31.20, "Handy Mobilfunk", text: "LASTSCHRIFT", mandat: "H-1"),
            u("2026-10-10", -29.80, "Handy Mobilfunk", text: "LASTSCHRIFT", mandat: "H-1")
        ]))
        XCTAssertTrue(d.auszugVorschlaege(jetzt: november).isEmpty)
    }

    func testFehlendeAbbuchungWirdGemeldet() throws {
        let abo = posten("Streamingdienst", .ausgabe, 12.99, tag: 15)
        var d = AppDaten(posten: [abo])
        d.uebernimm(auszug([
            u("2026-08-15", -12.99, "Streamingdienst AB", text: "FOLGELASTSCHRIFT", mandat: "S-1"),
            u("2026-09-16", -12.99, "Streamingdienst AB", text: "FOLGELASTSCHRIFT", mandat: "S-1")
        ]))
        let f = try XCTUnwrap(d.fehlendeAbbuchungen(d.abgleich(), jetzt: november).first)
        XCTAssertEqual(f.posten.id, abo.id)
        XCTAssertEqual(f.monat, Monate.index(jahr: 2026, monat: 10))

        // Noch keine fünf Tage über dem geplanten Tag: noch nicht melden.
        var frueh = AppDaten(posten: [abo])
        frueh.uebernimm(auszug([
            u("2026-09-15", -12.99, "Streamingdienst AB", text: "FOLGELASTSCHRIFT", mandat: "S-1"),
            u("2026-10-15", -12.99, "Streamingdienst AB", text: "FOLGELASTSCHRIFT", mandat: "S-1")
        ], von: (2026, 9, 1), bis: (2026, 11, 17)))
        XCTAssertTrue(frueh.fehlendeAbbuchungen(frueh.abgleich(), jetzt: november).isEmpty)
    }

    func testRegelmaessigeZahlungOhnePostenWirdVorgeschlagen() throws {
        var d = AppDaten(posten: [posten("Gehalt", .einnahme, 3000, tag: 30)])
        d.uebernimm(auszug([
            u("2026-09-05", -9.99, "Musikdienst AB", text: "FOLGELASTSCHRIFT", mandat: "MU-1"),
            u("2026-10-05", -9.99, "Musikdienst AB", text: "FOLGELASTSCHRIFT", mandat: "MU-1"),
            // Einkäufe: nur zweimal und per Karte → kein Vorschlag
            u("2026-09-12", -45.10, "Supermarkt", text: "KARTENZAHLUNG"),
            u("2026-10-12", -45.10, "Supermarkt", text: "KARTENZAHLUNG"),
            // Umbuchung aufs eigene Tagesgeld → kein Vorschlag
            u("2026-09-01", -300, "Max Beispiel", zweck: "Ruecklagen", text: "DAUERAUFTRAG", iban: "DE99888877776666555544"),
            u("2026-10-01", -300, "Max Beispiel", zweck: "Ruecklagen", text: "DAUERAUFTRAG", iban: "DE99888877776666555544")
        ]))
        let liste = d.auszugVorschlaege(jetzt: november, eigenerName: "Max Beispiel")
        XCTAssertEqual(liste.count, 1)
        let v = try XCTUnwrap(liste.first)
        XCTAssertEqual(v.id, "auszug-neu-m:/MU-1")
        let neu = v.anwenden(d)
        let p = try XCTUnwrap(neu.posten.last)
        XCTAssertEqual(p.name, "Musikdienst")
        XCTAssertEqual(p.betrag, 9.99, accuracy: 0.001)
        XCTAssertEqual(p.tag, 5)
        XCTAssertEqual(p.seit, "2026-09")
        XCTAssertEqual(p.umsatzKennung, "m:/MU-1")
        XCTAssertTrue(neu.auszugVorschlaege(jetzt: november, eigenerName: "Max Beispiel").isEmpty)
    }

    func testUnbekannteZahlungWirdPassendemPostenZugeordnet() throws {
        let handy = posten("Handyvertrag", .ausgabe, 22, tag: 10)
        var d = AppDaten(posten: [handy])
        d.uebernimm(auszug([
            u("2026-09-10", -20, "Telefonanbieter XY", text: "FOLGELASTSCHRIFT", mandat: "T-9"),
            u("2026-10-10", -20, "Telefonanbieter XY", text: "FOLGELASTSCHRIFT", mandat: "T-9")
        ]))
        let v = try XCTUnwrap(d.auszugVorschlaege(jetzt: november).first)
        XCTAssertTrue(v.id.hasPrefix("auszug-zuordnen-"))
        let neu = v.anwenden(d)
        XCTAssertEqual(neu.posten.first?.umsatzKennung, "m:/T-9")
        // Jetzt erkennt die App die Zahlung – und schlägt den echten Betrag vor.
        let danach = neu.auszugVorschlaege(jetzt: november)
        XCTAssertEqual(danach.count, 1)
        XCTAssertTrue(danach[0].id.hasPrefix("auszug-betrag-"))
    }

    func testPostenWirdAuchVorSeinemStartGefunden() throws {
        // Erst im November eingetragen – das Abo lief aber schon vorher.
        var abo = posten("Musikpaket - Familie", .ausgabe, 25.95, tag: 23)
        abo.seit = "2026-11"
        var d = AppDaten(posten: [abo])
        d.uebernimm(auszug([
            u("2026-08-25", -25.95, "PayPal Europe S.a.r.l. et Cie S.C.A", zweck: ". Musikpaket Services, Ihr Einkauf bei Musikpaket Services", mandat: "PP-1"),
            u("2026-09-24", -25.95, "PayPal Europe S.a.r.l. et Cie S.C.A", zweck: ". Musikpaket Services, Ihr Einkauf bei Musikpaket Services", mandat: "PP-1"),
            u("2026-10-23", -25.95, "PayPal Europe S.a.r.l. et Cie S.C.A", zweck: ". Musikpaket Services, Ihr Einkauf bei Musikpaket Services", mandat: "PP-1")
        ]))
        XCTAssertNotNil(d.abgleich().umsatz(fuer: abo.id, monat: Monate.index(jahr: 2026, monat: 10)))
        XCTAssertTrue(d.auszugVorschlaege(jetzt: november).isEmpty)
        XCTAssertEqual(Kennzahlen(posten: d.posten, jahr: 2026, monat: 10).fixkosten, 0)   // Planung bleibt, wie sie ist
    }

    func testUmbuchungAufsRuecklagenkontoHaktSparpostenAb() throws {
        var ruecklage = posten("Rücklagenbildung", .sparen, 100, tag: 1)
        ruecklage.aufRuecklagenkonto = true
        let jahresbeitrag = Posten(name: "Hausrat", art: .ausgabe, kategorie: .versicherungen, betrag: 1200,
                                   rhythmus: .jaehrlich, tag: 1, monat: 3)
        var d = AppDaten(posten: [ruecklage, jahresbeitrag])
        d.uebernimm(auszug([
            u("2026-09-30", -200, "Max Beispiel", zweck: "Ruecklagen", text: "DAUERAUFTRAG", iban: "DE99888877776666555544"),
            u("2026-11-02", -250, "Max Beispiel", zweck: "Ruecklagen", text: "DAUERAUFTRAG", iban: "DE99888877776666555544")
        ]))
        // Oktober: 200 € = 100 € Sparposten + 100 € Rücklage fürs Jahr (am 30.9. schon gebucht)
        let a = d.abgleich()
        XCTAssertNotNil(a.umsatz(fuer: ruecklage.id, monat: Monate.index(jahr: 2026, monat: 10)))
        // November: 250 € passen nur zum bestätigten Dauerauftrag
        XCTAssertNil(a.umsatz(fuer: ruecklage.id, monat: november))
        XCTAssertNotNil(d.abgleich(umbuchung: 250).umsatz(fuer: ruecklage.id, monat: november))
        XCTAssertTrue(d.auszugVorschlaege(jetzt: november).isEmpty)
    }

    func testZweiDauerauftraegeAufsRuecklagenkonto() {
        var ruecklage = posten("Rücklagenbildung", .sparen, 100, tag: 1)
        ruecklage.aufRuecklagenkonto = true
        let jahresbeitrag = Posten(name: "Hausrat", art: .ausgabe, kategorie: .versicherungen, betrag: 1200,
                                   rhythmus: .jaehrlich, tag: 1, monat: 3)
        var d = AppDaten(posten: [ruecklage, jahresbeitrag])
        var liste: [Umsatz] = []
        for m in ["08", "09", "10"] {
            liste.append(u("2026-\(m)-01", -100, "Max Beispiel", zweck: "Rücklagenbildung", text: "DAUERAUFTRAG", iban: "DE99888877776666555544"))
            liste.append(u("2026-\(m)-01", -214, "Max Beispiel", zweck: "Versicherungsrücklagen", text: "DAUERAUFTRAG", iban: "DE99888877776666555544"))
        }
        d.uebernimm(auszug(liste))
        let a = d.abgleich()
        XCTAssertEqual(a.umsatz(fuer: ruecklage.id, monat: Monate.index(jahr: 2026, monat: 10))?.betrag, -100)
        XCTAssertEqual(a.umbuchungen.count, 3)
        XCTAssertTrue(d.auszugVorschlaege(jetzt: november).isEmpty)
    }

    func testAndererKaufBeimSelbenHaendlerHaktNichtAb() {
        let abo = posten("Apple One - Familie", .ausgabe, 25.95, tag: 23)
        var d = AppDaten(posten: [abo])
        d.uebernimm(auszug([
            u("2026-10-23", -25.95, "Apple Services", text: "FOLGELASTSCHRIFT"),
            u("2026-11-01", -12.99, "Apple Services", text: "FOLGELASTSCHRIFT")
        ]))
        let a = d.abgleich()
        XCTAssertNotNil(a.umsatz(fuer: abo.id, monat: Monate.index(jahr: 2026, monat: 10)))
        XCTAssertNil(a.umsatz(fuer: abo.id, monat: november))
    }

    func testZusammengesetzteBezeichnungWirdErkannt() {
        let ausgabe = posten("Rücklagenbildung", .ausgabe, 150, tag: 1)
        var d = AppDaten(posten: [ausgabe])
        d.uebernimm(auszug([u("2026-10-09", -150, "Tagesgeldkonto", zweck: "Rücklagen Oktober", text: "UEBERWEISUNG")]))
        XCTAssertNotNil(d.abgleich().umsatz(fuer: ausgabe.id, monat: Monate.index(jahr: 2026, monat: 10)))
    }

    func testFalscherAbbuchungstagWirdKorrigiert() throws {
        let festnetz = posten("Festnetz", .ausgabe, 39.95, tag: 1, anbieter: "Telefonfirma")
        var d = AppDaten(posten: [festnetz])
        d.uebernimm(auszug([
            u("2026-08-24", -39.95, "Telefonfirma GmbH", text: "FOLGELASTSCHRIFT", mandat: "F-1"),
            u("2026-09-24", -39.95, "Telefonfirma GmbH", text: "FOLGELASTSCHRIFT", mandat: "F-1"),
            u("2026-10-23", -39.95, "Telefonfirma GmbH", text: "FOLGELASTSCHRIFT", mandat: "F-1")
        ]))
        let v = try XCTUnwrap(d.auszugVorschlaege(jetzt: november).first)
        XCTAssertTrue(v.id.hasPrefix("auszug-tag-"))
        let neu = v.anwenden(d)
        XCTAssertEqual(neu.posten.first?.tag, 24)
        XCTAssertTrue(neu.auszugVorschlaege(jetzt: november).isEmpty)
        XCTAssertNotNil(neu.abgleich().umsatz(fuer: festnetz.id, monat: Monate.index(jahr: 2026, monat: 10)))

        // Ein, zwei Tage daneben (Wochenende): kein Vorschlag.
        var wochenende = AppDaten(posten: [posten("Festnetz", .ausgabe, 39.95, tag: 22, anbieter: "Telefonfirma")])
        wochenende.uebernimm(auszug([
            u("2026-09-24", -39.95, "Telefonfirma GmbH", text: "FOLGELASTSCHRIFT", mandat: "F-1"),
            u("2026-10-23", -39.95, "Telefonfirma GmbH", text: "FOLGELASTSCHRIFT", mandat: "F-1")
        ]))
        XCTAssertTrue(wochenende.auszugVorschlaege(jetzt: november).isEmpty)
    }

    // MARK: Kontostand zurückrechnen

    func testGehaltWirdHerausgerechnet() throws {
        let d = AppDaten(posten: [posten("Gehalt", .einnahme, 2000, tag: 30)])
        let a = auszug([
            u("2026-10-28", -50, "Supermarkt", text: "KARTENZAHLUNG"),
            u("2026-10-30", 2500, "Beispiel AG", zweck: "Lohn November", text: "LOHN GEHALT"),
            u("2026-11-01", -800, "Vermieter", text: "DAUERAUFTRAG"),
            u("2026-11-02", -20, "Tankstelle", text: "KARTENZAHLUNG")
        ], von: (2026, 10, 28), bis: (2026, 11, 2))
        let r = AuszugRueckrechnung(auszug: a)
        XCTAssertEqual(try XCTUnwrap(r.stand(jetzt: 3000, amEndeVon: Tage.nummer(2026, 10, 31))), 3820, accuracy: 0.001)
        XCTAssertNil(r.stand(jetzt: 3000, amEndeVon: Tage.nummer(2026, 10, 20)))

        let g = try XCTUnwrap(d.gehaltImAuszug(a.umsaetze, von: Tage.nummer(2026, 10, 20), bis: a.bis))
        XCTAssertEqual(g.betrag, 2500)
        XCTAssertEqual(try XCTUnwrap(r.standVor(g, jetzt: 3000)), 1320, accuracy: 0.001)

        XCTAssertEqual(d.gehaltsSchluessel(nahe: g.tagNummer), "2026-10-30")
        XCTAssertTrue(AppDaten.schonErledigt("2026-10-30", nahe: g.tagNummer))
        XCTAssertFalse(AppDaten.schonErledigt("2026-09-30", nahe: g.tagNummer))
    }

    // MARK: Dateiformat

    func testAlteDateiOhneUmsaetzeUndRundreise() throws {
        let alt = #"{"version":2,"posten":[{"id":"6A1B3B1C-0000-4000-8000-000000000001","name":"Miete","art":"ausgabe","kategorie":"wohnen","betrag":800,"rhythmus":"monatlich"}],"verlauf":[],"ziele":[]}"#
        let d = try JSONDecoder().decode(AppDaten.self, from: Data(alt.utf8))
        XCTAssertTrue(d.umsaetze.isEmpty)
        XCTAssertNil(d.posten.first?.umsatzKennung)

        var mit = d
        mit.uebernimm(auszug([u("2026-10-01", -800, "Vermieter", zweck: "Miete Oktober", iban: "DE11222233334444555566")]))
        let zurueck = try JSONDecoder().decode(AppDaten.self, from: JSONEncoder().encode(mit))
        XCTAssertEqual(zurueck.umsaetze, mit.umsaetze)
        XCTAssertEqual(zurueck.auszuege, mit.auszuege)
        XCTAssertEqual(zurueck.posten.first?.umsatzKennung, "i:DE11222233334444555566")
    }

    // MARK: Abgebucht laut Kontoauszug

    func testAbgebuchtRichtetSichNachDemKontoauszug() {
        let miete = Posten(name: "Miete", art: .ausgabe, kategorie: .sonstiges, betrag: 500, tag: 5)
        let bar = Posten(name: "Friseur", art: .ausgabe, kategorie: .sonstiges, betrag: 30, tag: 5)
        var daten = AppDaten(posten: [miete, bar])
        daten.auszuege = [AuszugZeitraum(von: Tage.nummer(2026, 9, 1), bis: Tage.nummer(2026, 11, 10))]
        let oktober = Monate.index(jahr: 2026, monat: 10)
        let umsatz = Umsatz(datum: "2026-10-05", betrag: -500, name: "Vermieter")
        let heute = Tage.nummer(2026, 11, 20)
        func gebucht(_ p: Posten, monat: Int, im abgleich: Abgleich) -> Bool {
            daten.istAbgebucht(Buchung(posten: p, tag: 5), jahr: 2026, monat: monat, abgleich: abgleich, heute: heute)
        }
        // Im Oktober gefunden, im November (Auszug reicht über den 5. hinaus) nicht → noch offen.
        let abgleich = Abgleich(proPosten: [miete.id: [oktober: umsatz]])
        XCTAssertTrue(gebucht(miete, monat: 10, im: abgleich))
        XCTAssertFalse(gebucht(miete, monat: 11, im: abgleich))
        // Was nie im Auszug steht (bar bezahlt), zählt weiter nach Datum.
        XCTAssertTrue(gebucht(bar, monat: 11, im: abgleich))
        XCTAssertFalse(daten.istAbgebucht(Buchung(posten: bar, tag: 25), jahr: 2026, monat: 11,
                                          abgleich: abgleich, heute: heute))
    }

    func testFehltNurAmEndeDesAuszugsGiltNachEinPaarTagenAlsAbgebucht() {
        let strom = Posten(name: "Strom", art: .ausgabe, kategorie: .sonstiges, betrag: 80, tag: 1)
        let handy = Posten(name: "Handy", art: .ausgabe, kategorie: .sonstiges, betrag: 20, tag: 10)
        var daten = AppDaten(posten: [strom, handy])
        let november = Monate.index(jahr: 2026, monat: 11)
        let abgleich = Abgleich(proPosten: [strom.id: [november: Umsatz(datum: "2026-11-02", betrag: -80, name: "Strom")]])
        func gebucht(heute: Int) -> Bool {
            daten.istAbgebucht(Buchung(posten: strom, tag: 1), jahr: 2026, monat: 12, abgleich: abgleich, heute: heute)
        }
        // Auszug endet am 2.12., die Abbuchung vom 1. fehlt noch: erst offen, ein paar Tage später nach Datum durch.
        daten.auszuege = [AuszugZeitraum(von: Tage.nummer(2026, 10, 1), bis: Tage.nummer(2026, 12, 2))]
        XCTAssertFalse(gebucht(heute: Tage.nummer(2026, 12, 2)))
        XCTAssertFalse(gebucht(heute: Tage.nummer(2026, 12, 6)))
        XCTAssertTrue(gebucht(heute: Tage.nummer(2026, 12, 7)))
        // Menüleiste zählt sie wie „Noch offen“ mit (dazu das Handy am 10.), später nicht mehr.
        let am2 = daten.nochBisGehalt(jahr: 2026, monat: 12, tag: 2, mitRuecklagenkonto: true, abgleich: abgleich)
        XCTAssertEqual(am2.betrag, 100, accuracy: 0.01)
        let am8 = daten.nochBisGehalt(jahr: 2026, monat: 12, tag: 8, mitRuecklagenkonto: true, abgleich: abgleich)
        XCTAssertEqual(am8.betrag, 20, accuracy: 0.01)
        // Reicht der Auszug deutlich über den Termin hinaus, fehlt sie wirklich und bleibt offen.
        daten.auszuege = [AuszugZeitraum(von: Tage.nummer(2026, 10, 1), bis: Tage.nummer(2026, 12, 8))]
        XCTAssertFalse(gebucht(heute: Tage.nummer(2026, 12, 20)))
    }
}
