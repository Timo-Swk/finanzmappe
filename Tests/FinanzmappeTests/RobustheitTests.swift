import XCTest
@testable import Finanzmappe

/// Randfälle, die nicht im Alltag auffallen: nicht lesbare Datei, Sicherungen, automatischer Abschluss,
/// Schaltjahre und Bankarbeitstage. Nur ausgedachte Beispielwerte, keine echten Daten.
final class RobustheitTests: XCTestCase {

    private var ordner: URL!

    override func setUpWithError() throws {
        ordner = FileManager.default.temporaryDirectory
            .appendingPathComponent("finanzmappe-test-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: ordner, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: ordner)
    }

    private var datei: URL { ordner.appendingPathComponent("Finanzmappe.json") }
    private var sicherungen: URL { ordner.appendingPathComponent("Sicherungen", isDirectory: true) }

    private func beispiel(_ anzahl: Int = 2) -> AppDaten {
        AppDaten(posten: (0..<anzahl).map {
            Posten(name: "Beispiel \($0)", art: .ausgabe, kategorie: .sonstiges, betrag: Double(10 + $0), tag: 1)
        })
    }

    private func schreibe(_ daten: AppDaten, nach url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(daten).write(to: url)
    }

    // MARK: Laden

    func testOhneDateiStartetLeer() {
        guard case .neu = DatenLader.lade(ordner: ordner) else { return XCTFail("leerer Ordner = neue Mappe") }
    }

    func testGueltigeDateiWirdGeladen() throws {
        try schreibe(beispiel(3), nach: datei)
        guard case .geladen(let d) = DatenLader.lade(ordner: ordner) else { return XCTFail("nicht geladen") }
        XCTAssertEqual(d.posten.count, 3)
    }

    func testKaputteDateiMeldetFehlerUndFindetSicherung() throws {
        try Data("{ kaputt".utf8).write(to: datei)
        try schreibe(beispiel(4), nach: sicherungen.appendingPathComponent("Finanzmappe-2026-12-16.json"))
        // Eine leere und eine kaputte Sicherung werden übersprungen.
        try schreibe(AppDaten(), nach: sicherungen.appendingPathComponent("Finanzmappe-vor-Loeschen-2026-12-17_09-00.json"))
        try Data("nein".utf8).write(to: sicherungen.appendingPathComponent("Finanzmappe-2026-12-17.json"))
        guard case .fehler(let f) = DatenLader.lade(ordner: ordner) else { return XCTFail("Fehler erwartet") }
        XCTAssertEqual(f.art, .unlesbar)
        XCTAssertEqual(f.sicherung?.anzahlPosten, 4)
    }

    func testFehlendeDateiMitSicherungenIstVerdaechtig() throws {
        try schreibe(beispiel(), nach: sicherungen.appendingPathComponent("Finanzmappe-2026-12-16.json"))
        guard case .fehler(let f) = DatenLader.lade(ordner: ordner) else { return XCTFail("Fehler erwartet") }
        XCTAssertEqual(f.art, .fehlt)
    }

    func testICloudPlatzhalterWartet() throws {
        try Data().write(to: ordner.appendingPathComponent(".Finanzmappe.json.icloud"))
        guard case .fehler(let f) = DatenLader.lade(ordner: ordner) else { return XCTFail("Fehler erwartet") }
        XCTAssertEqual(f.art, .nochInICloud)
    }

    func testNichtLesbareDateiWirdNieUeberschrieben() throws {
        let kaputt = Data("{ kaputt".utf8)
        try kaputt.write(to: datei)
        try schreibe(beispiel(2), nach: sicherungen.appendingPathComponent("Finanzmappe-2026-12-16.json"))
        let store = Store(ordner: ordner)
        XCTAssertEqual(store.ladeFehler?.art, .unlesbar)
        // Ein Eintrag (z. B. aus der Menüleiste) darf die Datei nicht durch eine fast leere Mappe ersetzen.
        store.legeAn(Posten(name: "Neu", art: .ausgabe, kategorie: .sonstiges, betrag: 5, tag: 3))
        XCTAssertEqual(try Data(contentsOf: datei), kaputt)

        // Sicherung laden: Die Daten sind wieder da, die kaputte Datei liegt umbenannt daneben.
        store.sicherungLaden()
        XCTAssertNil(store.ladeFehler)
        XCTAssertEqual(store.daten.posten.count, 2)
        let namen = try FileManager.default.contentsOfDirectory(atPath: ordner.path)
        XCTAssertTrue(namen.contains { $0.hasPrefix("Finanzmappe-nicht-lesbar-") })
        guard case .geladen(let neu) = DatenLader.lade(ordner: ordner) else { return XCTFail("nicht gespeichert") }
        XCTAssertEqual(neu.posten.count, 2)
    }

    func testErneutLadenKlapptSobaldDieDateiDaIst() throws {
        try Data("{ kaputt".utf8).write(to: datei)
        let store = Store(ordner: ordner)
        XCTAssertNotNil(store.ladeFehler)
        try schreibe(beispiel(3), nach: datei)
        store.erneutLaden()
        XCTAssertNil(store.ladeFehler)
        XCTAssertEqual(store.daten.posten.count, 3)
    }

    // MARK: Sicherungen vor riskanten Schritten

    func testSicherungVorAnlassBleibtBegrenzt() throws {
        try schreibe(beispiel(), nach: datei)
        let store = Store(ordner: ordner)
        // Gleicher Zeitstempel je Minute – darum verschiedene Anlässe.
        for i in 0..<25 { store.sichern(anlass: "Test\(i)") }
        let vor = try FileManager.default.contentsOfDirectory(atPath: sicherungen.path)
            .filter { $0.hasPrefix("Finanzmappe-vor-") }
        XCTAssertEqual(vor.count, 20)
    }

    func testKontoauszugLegtSicherungAn() throws {
        try schreibe(beispiel(), nach: datei)
        let store = Store(ordner: ordner)
        let csv = ordner.appendingPathComponent("auszug.csv")
        let kopf = "\"Auftragskonto\";\"Buchungstag\";\"Valutadatum\";\"Buchungstext\";\"Verwendungszweck\";"
            + "\"Beguenstigter/Zahlungspflichtiger\";\"Kontonummer/IBAN\";\"Betrag\";\"Waehrung\";\"Info\""
        let zeile = "\"DE00000000000000000000\";\"01.12.26\";\"01.12.26\";\"FOLGELASTSCHRIFT\";\"Beispiel\";"
            + "\"Beispiel GmbH\";\"\";\"-10,00\";\"EUR\";\"Umsatz gebucht\""
        try Data((kopf + "\r\n" + zeile + "\r\n").utf8).write(to: csv)
        XCTAssertNoThrow(try store.liesKontoauszug(von: csv))
        let vor = (try? FileManager.default.contentsOfDirectory(atPath: sicherungen.path)) ?? []
        XCTAssertTrue(vor.contains { $0.hasPrefix("Finanzmappe-vor-Kontoauszug-") })
    }

    // MARK: Automatischer Abschluss

    func testAutomatischerAbschlussSchliesstAlteMonateUndDenVormonatErstNachFrist() throws {
        let h = Monate.aktuellerIndex()
        var daten = beispiel()
        daten.verlauf = [MonatsEintrag(id: Monate.schluessel(index: h - 2)), MonatsEintrag(id: Monate.schluessel(index: h - 1))]
        try schreibe(daten, nach: datei)
        let store = Store(ordner: ordner)
        let tag = Monate.heute().tag
        let geschlossen = store.automatischAbschliessen(nachTagen: 5)
        let e = { (i: Int) in store.daten.verlauf.first { $0.id == Monate.schluessel(index: i) } }
        XCTAssertTrue(e(h - 2)?.abgeschlossen ?? false)
        XCTAssertTrue(e(h - 2)?.automatisch ?? false)
        XCTAssertEqual(e(h - 1)?.abgeschlossen, tag > 5)
        XCTAssertFalse(e(h)?.abgeschlossen ?? true)          // der laufende Monat nie
        XCTAssertEqual(geschlossen.count, tag > 5 ? 2 : 1)
        // 0 schaltet ab, ein zweiter Lauf ändert nichts.
        XCTAssertTrue(store.automatischAbschliessen(nachTagen: 0).isEmpty)
        XCTAssertTrue(store.automatischAbschliessen(nachTagen: 5).isEmpty)
    }

    // MARK: Schaltjahr

    func testSchaltjahre() {
        XCTAssertEqual(Monate.anzahlTage(jahr: 2028, monat: 2), 29)
        XCTAssertEqual(Monate.anzahlTage(jahr: 2027, monat: 2), 28)
        XCTAssertEqual(Monate.anzahlTage(jahr: 2100, monat: 2), 28)
        XCTAssertEqual(Monate.anzahlTage(jahr: 2000, monat: 2), 29)
        let t = Tage.teile(Tage.nummer(2028, 2, 29))
        XCTAssertEqual([t.jahr, t.monat, t.tag], [2028, 2, 29])
        XCTAssertEqual(Tage.nummer(2028, 3, 1) - Tage.nummer(2028, 2, 28), 2)
        // Eine Zahlung am 31. landet im Februar am Monatsletzten.
        let p = Posten(name: "Beispiel", art: .ausgabe, kategorie: .sonstiges, betrag: 10, tag: 31)
        XCTAssertEqual([p].buchungen(jahr: 2028, monat: 2).first?.tag, 29)
        XCTAssertEqual([p].buchungen(jahr: 2027, monat: 2).first?.tag, 28)
    }

    // MARK: Bankarbeitstage

    func testBankarbeitstage() {
        let n = Tage.nummer
        XCTAssertEqual(Bankarbeitstage.ostersonntag(2026), n(2026, 4, 5))
        XCTAssertEqual(Bankarbeitstage.ostersonntag(2027), n(2027, 3, 28))
        XCTAssertEqual(Bankarbeitstage.wochentag(n(2026, 12, 17)), 4)   // Donnerstag
        XCTAssertTrue(Bankarbeitstage.istBankarbeitstag(n(2026, 11, 27)))
        XCTAssertFalse(Bankarbeitstage.istBankarbeitstag(n(2026, 11, 28)))   // Samstag
        XCTAssertFalse(Bankarbeitstage.istBankarbeitstag(n(2026, 4, 3)))     // Karfreitag
        XCTAssertFalse(Bankarbeitstage.istBankarbeitstag(n(2026, 4, 6)))     // Ostermontag
        XCTAssertFalse(Bankarbeitstage.istBankarbeitstag(n(2026, 5, 14)))    // Christi Himmelfahrt
        XCTAssertFalse(Bankarbeitstage.istBankarbeitstag(n(2026, 5, 25)))    // Pfingstmontag
        XCTAssertFalse(Bankarbeitstage.istBankarbeitstag(n(2026, 12, 24)))
        XCTAssertFalse(Bankarbeitstage.istBankarbeitstag(n(2026, 12, 31)))
        XCTAssertEqual(Bankarbeitstage.vorheriger(n(2026, 12, 31)), n(2026, 12, 30))
        XCTAssertEqual(Bankarbeitstage.naechster(n(2026, 12, 31)), n(2027, 1, 4))
        XCTAssertEqual(Bankarbeitstage.abbuchungsTage(fuer: n(2026, 11, 30)),
                       [n(2026, 11, 30), n(2026, 11, 29), n(2026, 11, 28)])
        XCTAssertEqual(Bankarbeitstage.abbuchungsTage(fuer: n(2026, 11, 29)), [])
    }

    func testGehaltZumMonatsletztenKommtVorSilvester() throws {
        let gehalt = Posten(name: "Gehalt", art: .einnahme, kategorie: PostenArt.einnahme.standardKategorie,
                            betrag: 2000, tag: 31)
        let daten = AppDaten(posten: [gehalt])
        let dezember = Monate.index(jahr: 2026, monat: 12)
        let g = try XCTUnwrap(daten.gehaltsEingang(index: dezember))
        XCTAssertEqual(g.plan, Tage.nummer(2026, 12, 31))
        XCTAssertEqual(g.eingang, Tage.nummer(2026, 12, 30))
        // Am 28.12. kommt es also schon in zwei Tagen.
        let v = try XCTUnwrap(daten.vorDemGehalt(jahr: 2026, monat: 12, tag: 28, mitRuecklagenkonto: true))
        XCTAssertEqual(v.gehaltTag, 30)
        XCTAssertEqual(v.tageBis, 2)
        XCTAssertEqual(v.schluessel, "2026-12-31")
    }
}
