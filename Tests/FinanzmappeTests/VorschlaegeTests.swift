import XCTest
@testable import Finanzmappe

/// Vorschläge mit Ein-Klick-Annahme. Nur ausgedachte Beispielwerte, keine echten Daten.
final class VorschlaegeTests: XCTestCase {

    private let november = Monate.index(jahr: 2026, monat: 11)

    private func posten(_ name: String, _ art: PostenArt, _ betrag: Double,
                        rhythmus: Rhythmus = .monatlich, monat: Int? = nil,
                        seit: String? = nil, endetAm: String? = nil) -> Posten {
        Posten(name: name, art: art, kategorie: art.standardKategorie, betrag: betrag,
               rhythmus: rhythmus, tag: 1, monat: monat, seit: seit, endetAm: endetAm)
    }

    // MARK: Frei werdendes Geld

    func testFreiWerdendesGeldErhoehtSparrateDesZiels() throws {
        let kredit = posten("Kredit", .ausgabe, 250, endetAm: "2026-10")
        let sparplan = posten("Sparplan", .sparen, 100)
        let ziel = Sparziel(name: "Urlaub", zielbetrag: 5000, postenID: sparplan.id, standAm: "2026-09")
        let daten = AppDaten(posten: [posten("Gehalt", .einnahme, 3000), kredit, sparplan], ziele: [ziel])

        let v = try XCTUnwrap(daten.freiwerdendesGeld(jetzt: november).first)
        XCTAssertEqual(v.id, "vorschlag-frei-\(kredit.id.uuidString)")

        let neu = v.anwenden(daten)
        let alt = try XCTUnwrap(neu.posten.first { $0.id == sparplan.id })
        XCTAssertEqual(alt.endetAm, "2026-10")
        let nachfolger = try XCTUnwrap(neu.posten.first { $0.id == alt.ersetztDurch })
        XCTAssertEqual(nachfolger.betrag, 350)
        XCTAssertEqual(nachfolger.seit, "2026-11")
        XCTAssertEqual(Kennzahlen(posten: neu.posten, jahr: 2026, monat: 11).sparen, 350)

        // Das Ziel hängt am Nachfolger und hat den Oktober noch mit der alten Rate mitgenommen.
        let z = try XCTUnwrap(neu.ziele.first)
        XCTAssertEqual(z.postenID, nachfolger.id)
        XCTAssertEqual(z.stand, 100, accuracy: 0.001)
        XCTAssertEqual(z.aktualisiert(posten: neu.posten, jetzt: november).stand, 450, accuracy: 0.001)
    }

    func testFreiWerdendesGeldOhneSparpostenLegtNeuenAn() throws {
        let kredit = posten("Kredit", .ausgabe, 250, endetAm: "2026-11")
        let daten = AppDaten(posten: [posten("Gehalt", .einnahme, 3000), kredit])
        // Letzte Rate im November → Vorschlag ab Dezember.
        let v = try XCTUnwrap(daten.freiwerdendesGeld(jetzt: november).first)
        let neu = v.anwenden(daten)
        let spar = try XCTUnwrap(neu.posten.first { $0.art == .sparen })
        XCTAssertEqual(spar.betrag, 250)
        XCTAssertEqual(spar.seit, "2026-12")
        XCTAssertEqual(Kennzahlen(posten: neu.posten, jahr: 2026, monat: 11).sparen, 0)
    }

    func testKeinVorschlagBeiOffenerSchlussrateKleinemBetragOderFernemEnde() {
        var mitSchlussrate = posten("Finanzierung", .ausgabe, 250, endetAm: "2026-10")
        mitSchlussrate.schlussrate = 5000
        let klein = posten("Abo", .ausgabe, 9.99, endetAm: "2026-10")
        let spaeter = posten("Leasing", .ausgabe, 300, endetAm: "2027-06")
        let daten = AppDaten(posten: [posten("Gehalt", .einnahme, 3000), mitSchlussrate, klein, spaeter])
        XCTAssertTrue(daten.freiwerdendesGeld(jetzt: november).isEmpty)
    }

    func testNichtMehrVorschlagenAlsFreiIst() throws {
        let kredit = posten("Kredit", .ausgabe, 500, endetAm: "2026-10")
        let daten = AppDaten(posten: [posten("Gehalt", .einnahme, 1000), posten("Miete", .ausgabe, 800), kredit])
        let v = try XCTUnwrap(daten.freiwerdendesGeld(jetzt: november).first)
        let spar = try XCTUnwrap(v.anwenden(daten).posten.first { $0.art == .sparen })
        XCTAssertEqual(spar.betrag, 200)
    }

    // MARK: Ziel erreicht

    func testErreichtesZielLeitetRateAufOffenesZielUm() throws {
        let sparplan = posten("Sparplan", .sparen, 100)
        let voll = Sparziel(name: "Notgroschen", zielbetrag: 1000, stand: 1000, postenID: sparplan.id, standAm: "2026-11")
        let offen = Sparziel(name: "Urlaub", zielbetrag: 2000, stand: 0)
        let daten = AppDaten(posten: [posten("Gehalt", .einnahme, 3000), sparplan], ziele: [voll, offen])

        let v = try XCTUnwrap(daten.sparrateUmleiten(jetzt: november).first)
        let neu = v.anwenden(daten)
        let a = try XCTUnwrap(neu.ziele.first { $0.id == voll.id })
        let b = try XCTUnwrap(neu.ziele.first { $0.id == offen.id })
        XCTAssertNil(a.postenID)
        XCTAssertEqual(a.stand, 1000)
        XCTAssertEqual(b.postenID, sparplan.id)
        XCTAssertEqual(b.aktualisiert(posten: neu.posten, jetzt: november + 1).stand, 100, accuracy: 0.001)
        XCTAssertTrue(neu.sparrateUmleiten(jetzt: november).isEmpty)
    }

    func testErreichtesZielErhoehtSparpostenDesOffenenZiels() throws {
        let sparplan = posten("Sparplan", .sparen, 100)
        let anderer = posten("Urlaubskasse", .sparen, 50)
        let voll = Sparziel(name: "Notgroschen", zielbetrag: 1000, stand: 1000, postenID: sparplan.id, standAm: "2026-11")
        let offen = Sparziel(name: "Urlaub", zielbetrag: 2000, stand: 0, postenID: anderer.id, standAm: "2026-11")
        let daten = AppDaten(posten: [posten("Gehalt", .einnahme, 3000), sparplan, anderer], ziele: [voll, offen])

        let neu = try XCTUnwrap(daten.sparrateUmleiten(jetzt: november).first).anwenden(daten)
        XCTAssertEqual(neu.posten.first { $0.id == sparplan.id }?.endetAm, "2026-11")
        let b = try XCTUnwrap(neu.ziele.first { $0.id == offen.id })
        let q = try XCTUnwrap(neu.posten.first { $0.id == b.postenID })
        XCTAssertEqual(q.betrag, 150)
        XCTAssertEqual(q.seit, "2026-12")
        XCTAssertEqual(Kennzahlen(posten: neu.posten, jahr: 2026, monat: 12).sparen, 150)
    }

    func testKeinUmleitenOhneOffenesZiel() {
        let sparplan = posten("Sparplan", .sparen, 100)
        let voll = Sparziel(name: "Notgroschen", zielbetrag: 1000, stand: 1000, postenID: sparplan.id, standAm: "2026-11")
        let daten = AppDaten(posten: [sparplan], ziele: [voll])
        XCTAssertTrue(daten.sparrateUmleiten(jetzt: november).isEmpty)
    }

    // MARK: Rücklagen auffüllen

    func testRuecklageAuffuellenSchliesstDieLuecke() throws {
        let daten = AppDaten(posten: [
            posten("Gehalt", .einnahme, 3000),
            posten("Versicherung", .ausgabe, 1200, rhythmus: .jaehrlich, monat: 1),
        ])
        let start = (index: Monate.index(jahr: 2026, monat: 10), stand: 0.0)
        let v = try XCTUnwrap(daten.ruecklageAuffuellen(jetzt: november, start: start, kontoName: "Tagesgeld"))
        XCTAssertEqual(v.id, "vorschlag-ruecklage-2027-01")

        let neu = v.anwenden(daten)
        let extra = try XCTUnwrap(neu.posten.first { $0.art == .sparen })
        XCTAssertTrue(extra.aufRuecklagenkonto)
        XCTAssertEqual(extra.betrag, 450)        // 900 fehlen im Januar, zwei Monate Zeit
        XCTAssertEqual(extra.seit, "2026-12")
        XCTAssertEqual(extra.endetAm, "2027-09")
        let prognose = neu.posten.ruecklagenPrognose(startIndex: start.index, startStand: 0, bisIndex: november + 12)
        XCTAssertNil(prognose.ersterEngpass)
        XCTAssertNil(neu.ruecklageAuffuellen(jetzt: november, start: start, kontoName: "Tagesgeld"))
    }

    func testAbgelehnteVorschlaegeBleibenWeg() throws {
        let kredit = posten("Kredit", .ausgabe, 250, endetAm: "2026-10")
        let daten = AppDaten(posten: [posten("Gehalt", .einnahme, 3000), kredit])
        XCTAssertEqual(daten.vorschlaege(jetzt: november, ruecklagenStart: nil, kontoName: "Tagesgeld",
                                         uebersprungen: []).count, 1)
        XCTAssertTrue(daten.vorschlaege(jetzt: november, ruecklagenStart: nil, kontoName: "Tagesgeld",
                                        uebersprungen: ["vorschlag-frei-\(kredit.id.uuidString)"]).isEmpty)
    }

    // MARK: Übrig gebliebenes Geld

    private func eintrag(_ schluessel: String, giro: Double) -> MonatsEintrag {
        var e = MonatsEintrag(id: schluessel)
        e.kontostand = giro
        e.abgeschlossen = true
        return e
    }

    func testUebrigesGeldErhoehtSparrate() throws {
        let sparplan = posten("Sparplan", .sparen, 100)
        let liste = [posten("Gehalt", .einnahme, 3000), posten("Miete", .ausgabe, 1000), sparplan]
        // Girokonto wächst jeden Monat um 120–180 €, obwohl alles verplant ist.
        let verlauf = [eintrag("2026-07", giro: 500), eintrag("2026-08", giro: 680),
                       eintrag("2026-09", giro: 800), eintrag("2026-10", giro: 950)]
        let daten = AppDaten(posten: liste, verlauf: verlauf)

        let v = try XCTUnwrap(daten.uebrigesGeld(jetzt: november, mitRuecklagenkonto: true))
        XCTAssertEqual(v.id, "vorschlag-uebrig-2026-q4")
        let neu = v.anwenden(daten)
        let nachfolger = try XCTUnwrap(neu.posten.first { $0.id == neu.posten.first { $0.id == sparplan.id }?.ersetztDurch })
        XCTAssertEqual(nachfolger.betrag, 220)   // + kleinster Überschuss (120), auf 10 € abgerundet
        XCTAssertEqual(nachfolger.seit, "2026-12")

        // Nach dem Übernehmen ist das Geld verplant – kein neuer Vorschlag.
        XCTAssertNil(neu.uebrigesGeld(jetzt: november, mitRuecklagenkonto: true))
    }

    func testUebrigesGeldNurBeiDreiMonatenPlus() {
        let liste = [posten("Gehalt", .einnahme, 3000), posten("Miete", .ausgabe, 1000)]
        let einmalMinus = [eintrag("2026-07", giro: 500), eintrag("2026-08", giro: 680),
                           eintrag("2026-09", giro: 650), eintrag("2026-10", giro: 900)]
        XCTAssertNil(AppDaten(posten: liste, verlauf: einmalMinus).uebrigesGeld(jetzt: november, mitRuecklagenkonto: true))
        let luecke = [eintrag("2026-08", giro: 680), eintrag("2026-09", giro: 800), eintrag("2026-10", giro: 950)]
        XCTAssertNil(AppDaten(posten: liste, verlauf: luecke).uebrigesGeld(jetzt: november, mitRuecklagenkonto: true))
    }

    func testUebrigesGeldOhneRuecklagenkontoZiehtRuecklagenAb() {
        // 1.200 € Jahreszahlung im März → 100 € Rücklage im Monat, die ohne Rücklagenkonto aufs Girokonto geht.
        let liste = [posten("Gehalt", .einnahme, 3000), posten("Miete", .ausgabe, 1000),
                     posten("Versicherung", .ausgabe, 1200, rhythmus: .jaehrlich, monat: 3)]
        let verlauf = [eintrag("2026-07", giro: 500), eintrag("2026-08", giro: 610),
                       eintrag("2026-09", giro: 720), eintrag("2026-10", giro: 830)]
        let daten = AppDaten(posten: liste, verlauf: verlauf)
        XCTAssertNil(daten.uebrigesGeld(jetzt: november, mitRuecklagenkonto: false))   // nur 10 € echter Überschuss
        XCTAssertNotNil(daten.uebrigesGeld(jetzt: november, mitRuecklagenkonto: true)) // mit Rücklagenkonto wären es 110 €
    }
}
