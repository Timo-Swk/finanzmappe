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
        XCTAssertEqual(teile.first { $0.posten?.id == auto.id }?.betrag, 50)
        XCTAssertEqual(teile.first { $0.posten?.id == anlage.id }?.betrag, 150)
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
        XCTAssertEqual(teile.map { $0.posten?.id }, [reise.id, not.id])
        XCTAssertEqual(teile.map { $0.betrag }, [60, 140])   // Reise braucht 110 statt 50 €
    }

    // MARK: Girokonto-Puffer

    private func pufferDaten(start: Double) -> AppDaten {
        let kasse = posten("Urlaubskasse", .sparen, 100)
        let ziel = Sparziel(name: "Urlaub", zielbetrag: 5000, postenID: kasse.id, standAm: "2026-11")
        var oktober = MonatsEintrag(id: "2026-10")
        oktober.kontostand = start
        oktober.abgeschlossen = true
        // Frei bleiben 900 € im Monat, die gleichmäßig ausgegeben werden; Gehalt kommt am 28.
        return AppDaten(posten: [posten("Gehalt", .einnahme, 2000, tag: 28), posten("Miete", .ausgabe, 1000), kasse],
                        verlauf: [oktober], ziele: [ziel])
    }

    func testUnterDemPufferKeineWarnungAberKeinMehrSparen() throws {
        var daten = pufferDaten(start: 2000)
        // Tiefster Punkt im November: 2.000 − 1.100 − 27 × 30 = 90 € – unter dem Puffer, aber kein Minus.
        XCTAssertNil(daten.girokontoEngpass(jetzt: november, tag: 5, mitRuecklagenkonto: true))
        let e = try XCTUnwrap(daten.girokontoEngpass(jetzt: november, tag: 5, mitRuecklagenkonto: true, grenze: 500))
        XCTAssertEqual(e.tag, 27)
        XCTAssertEqual(e.stand, 90, accuracy: 0.01)
        XCTAssertTrue(daten.unterPuffer(jetzt: november, tag: 5, mitRuecklagenkonto: true, puffer: 500))
        XCTAssertFalse(daten.unterPuffer(jetzt: november, tag: 5, mitRuecklagenkonto: true, puffer: 0))

        // Frei werdendes Geld soll dann erst das Girokonto auffüllen.
        daten.posten.append(Posten(name: "Kredit", art: .ausgabe, kategorie: .sonstiges, betrag: 250, tag: 1, endetAm: "2026-10"))
        func ids(_ puffer: Double) -> [String] {
            daten.vorschlaege(jetzt: november, ruecklagenStart: nil, kontoName: "Tagesgeld", uebersprungen: [],
                              puffer: puffer, tag: 5).map { $0.id }
        }
        XCTAssertTrue(ids(0).contains { $0.hasPrefix("vorschlag-frei-") })
        XCTAssertFalse(ids(500).contains { $0.hasPrefix("vorschlag-frei-") })
    }

    // MARK: Was vor dem Gehalt übrig ist

    private func gehaltDaten(gehaltTag: Int) -> (AppDaten, Sparziel, Posten) {
        let kasse = posten("Urlaubskasse", .sparen, 100)
        let anlage = posten("Geldanlage", .sparen, 300)
        let ziel = Sparziel(name: "Urlaub", zielbetrag: 5000, postenID: kasse.id, standAm: "2026-11")
        let daten = AppDaten(posten: [posten("Gehalt", .einnahme, 2000, tag: gehaltTag), posten("Miete", .ausgabe, 1000),
                                      posten("Handy", .ausgabe, 30, tag: 26), kasse, anlage],
                             ziele: [ziel])
        return (daten, ziel, anlage)
    }

    func testVorDemGehaltZiehtRestlicheAbbuchungenAb() throws {
        let (daten, _, _) = gehaltDaten(gehaltTag: 28)
        // Frei: 2.000 − 1.000 − 30 − 400 = 570 € → 19 € am Tag.
        // Der 28.11.2026 ist ein Samstag: Das Gehalt kommt schon Freitag, den 27.
        let v = try XCTUnwrap(daten.vorDemGehalt(jahr: 2026, monat: 11, tag: 25, mitRuecklagenkonto: true))
        XCTAssertEqual(v.tageBis, 2)
        XCTAssertEqual(v.gehaltTag, 27)
        XCTAssertEqual(v.schluessel, "2026-11-28")          // Erledigt-Schlüssel bleibt am eingetragenen Tag
        XCTAssertEqual(v.abbuchungen, 30, accuracy: 0.01)   // nur noch das Handy am 26.
        XCTAssertEqual(v.alltag, 38, accuracy: 0.01)        // 25., 26.
        XCTAssertEqual(v.rest(girokonto: 800, puffer: 500), 230)   // 800 − 30 − 38 − 500 = 232 → 230
        XCTAssertEqual(v.rest(girokonto: 400, puffer: 500), 0)
        // Schließt den November ab: bis Monatsende noch Handy und Gehalt, 6 Tage Alltag.
        XCTAssertEqual(v.abschlussIndex, november)
        XCTAssertEqual(v.bisMonatsende, 2000 - 30 - 114, accuracy: 0.01)
        XCTAssertEqual(v.monatsende(girokonto: 800, umgebucht: 210), 800 + 1856 - 210, accuracy: 0.01)
        // Am Gehaltstag selbst oder lange vorher fragt die App nicht.
        XCTAssertNil(daten.vorDemGehalt(jahr: 2026, monat: 11, tag: 28, mitRuecklagenkonto: true))
        XCTAssertNil(daten.vorDemGehalt(jahr: 2026, monat: 11, tag: 20, mitRuecklagenkonto: true))
    }

    func testGehaltAmErstenUeberDenMonatswechsel() throws {
        let (daten, _, _) = gehaltDaten(gehaltTag: 1)
        let v = try XCTUnwrap(daten.vorDemGehalt(jahr: 2026, monat: 11, tag: 29, mitRuecklagenkonto: true))
        XCTAssertEqual(v.gehaltIndex, Monate.index(jahr: 2026, monat: 12))
        XCTAssertEqual(v.tageBis, 2)
        XCTAssertEqual(v.abbuchungen, 0, accuracy: 0.01)   // Miete am 1. kommt erst mit dem neuen Gehalt
        XCTAssertEqual(v.abschlussIndex, november)
        XCTAssertEqual(v.bisMonatsende, -38, accuracy: 0.01)   // nur noch zwei Tage Alltag
    }

    func testFruehesGehaltSchliesstDenVormonatAb() throws {
        let (daten, _, _) = gehaltDaten(gehaltTag: 5)
        let v = try XCTUnwrap(daten.vorDemGehalt(jahr: 2026, monat: 11, tag: 2, mitRuecklagenkonto: true))
        XCTAssertEqual(v.abschlussIndex, november - 1)
        // Zurückgerechnet: Am 1. gingen Miete und Sparraten ab (1.400 €) plus ein Tag Alltag (19 €).
        XCTAssertEqual(v.bisMonatsende, 1419, accuracy: 0.01)
        // Was jetzt umgebucht wird, gehört schon zum neuen Monat.
        XCTAssertEqual(v.monatsende(girokonto: 500, umgebucht: 100), 1919, accuracy: 0.01)
    }

    // MARK: Monatsabschluss aus dem Stand von jetzt

    func testAbschlussKurzVorDemGehaltVerteiltUndSchliesstAb() {
        let (daten, _, _) = gehaltDaten(gehaltTag: 28)
        let r = daten.abschlussRechnung(index: november, jetzt: 800, auszug: nil, puffer: 500, erledigt: "",
                                        mitRuecklagenkonto: true, heute: (2026, 11, 25))
        XCTAssertNotNil(r.bisGehalt)
        XCTAssertEqual(r.rest, 230)   // wie „vor dem Gehalt“ (Gehalt schon Freitag, 27.): 800 − 30 − 38 − 500 → 230
        XCTAssertFalse(r.teile.isEmpty)
        // Was heute umgebucht wird, fehlt am Monatsende schon.
        XCTAssertEqual(r.monatsende ?? 0, 800 + 1856 - r.summe, accuracy: 0.01)
        XCTAssertNotNil(r.erledigtSchluessel)
        // Schon erledigt: normaler Abschluss, nichts mehr verteilen.
        let erledigt = daten.abschlussRechnung(index: november, jetzt: 800, auszug: nil, puffer: 500,
                                               erledigt: r.erledigtSchluessel ?? "", mitRuecklagenkonto: true,
                                               heute: (2026, 11, 25))
        XCTAssertNil(erledigt.bisGehalt)
        XCTAssertNil(erledigt.rest)
    }

    func testAbschlussRechnetKurzNachDemMonatNachPlanZurueck() {
        let (daten, _, _) = gehaltDaten(gehaltTag: 28)
        // 2. Dezember: Am 1. gingen Miete und Sparraten ab (1.400 €), dazu zwei Tage Alltag (570 € / 31 Tage).
        let r = daten.abschlussRechnung(index: november, jetzt: 500, auszug: nil, puffer: 0, erledigt: "",
                                        mitRuecklagenkonto: true, heute: (2026, 12, 2))
        XCTAssertTrue(r.kannUmrechnen)
        XCTAssertFalse(r.genau)
        XCTAssertEqual(r.monatsende ?? 0, 500 + 1400 + 2 * 570 / 31, accuracy: 0.01)
        // Lange danach rechnet die App nicht mehr nach Plan – dann zählt der Stand vom Monatsende.
        let spaet = daten.abschlussRechnung(index: november, jetzt: 500, auszug: nil, puffer: 0, erledigt: "",
                                            mitRuecklagenkonto: true, heute: (2026, 12, 20))
        XCTAssertFalse(spaet.kannUmrechnen)
        XCTAssertNil(spaet.monatsende)
    }

    func testAbschlussMitKontoauszugGenau() {
        let (daten, _, _) = gehaltDaten(gehaltTag: 28)
        let auszug = Kontoauszug(umsaetze: [Umsatz(datum: "2026-12-01", betrag: -1000, name: "Vermieter")],
                                 vorgemerkt: 0, von: Tage.nummer(2026, 11, 20), bis: Tage.nummer(2026, 12, 2))
        let r = daten.abschlussRechnung(index: november, jetzt: 500, auszug: auszug, puffer: 0, erledigt: "",
                                        mitRuecklagenkonto: true, heute: (2026, 12, 2))
        XCTAssertTrue(r.genau)
        XCTAssertEqual(r.monatsende ?? 0, 1500, accuracy: 0.01)
    }

    func testRestWirdAufZielUndAnlageVerteilt() throws {
        let (daten, ziel, anlage) = gehaltDaten(gehaltTag: 28)
        let teile = daten.verteileMehr(200, ab: november + 1, jetzt: november, einmalig: true)
        XCTAssertEqual(teile.first { $0.ziel?.id == ziel.id }?.betrag, 50)
        XCTAssertEqual(teile.first { $0.posten?.id == anlage.id }?.betrag, 150)

        var neu = daten
        neu.bucheRestUm(teile, jetzt: november)
        XCTAssertEqual(neu.ziele.first?.stand ?? 0, 50, accuracy: 0.01)
        XCTAssertEqual(neu.posten.count, daten.posten.count)   // Raten bleiben, wie sie sind
    }

    // MARK: Wünsche und Ziele mit eigener Rate

    private func wunschDaten(_ wuensche: [Sparziel]) -> (AppDaten, Posten) {
        let anlage = posten("Geldanlage", .sparen, 300)
        return (AppDaten(posten: [posten("Gehalt", .einnahme, 3000), anlage], ziele: wuensche), anlage)
    }

    func testWunschBekommtDieHaelfteVomRest() {
        let wunsch = Sparziel(name: "Maus", zielbetrag: 130)
        let (daten, anlage) = wunschDaten([wunsch])
        let teile = daten.verteileMehr(200, ab: november + 1, jetzt: november, einmalig: true)
        XCTAssertEqual(teile.first { $0.ziel?.id == wunsch.id }?.betrag, 100)
        XCTAssertNil(teile.first { $0.ziel?.id == wunsch.id }?.posten)
        XCTAssertEqual(teile.first { $0.posten?.id == anlage.id }?.betrag, 100)

        var neu = daten
        neu.bucheRestUm(teile, jetzt: november)
        XCTAssertEqual(neu.ziele.first?.stand ?? 0, 100, accuracy: 0.01)
    }

    func testWuenscheDerReiheNachUndNurSovielWieNoetig() {
        let klein = Sparziel(name: "Kabel", zielbetrag: 50, stand: 20)
        let gross = Sparziel(name: "Maus", zielbetrag: 300)
        let (daten, anlage) = wunschDaten([klein, gross])
        let teile = daten.verteileMehr(200, ab: november + 1, jetzt: november, einmalig: true)
        XCTAssertEqual(teile.first { $0.ziel?.id == klein.id }?.betrag, 30)
        XCTAssertEqual(teile.first { $0.ziel?.id == gross.id }?.betrag, 70)
        XCTAssertEqual(teile.first { $0.posten?.id == anlage.id }?.betrag, 100)

        let fastVoll = Sparziel(name: "Maus", zielbetrag: 130, stand: 100)
        let (d2, a2) = wunschDaten([fastVoll])
        let t2 = d2.verteileMehr(200, ab: november + 1, jetzt: november, einmalig: true)
        XCTAssertEqual(t2.first { $0.ziel?.id == fastVoll.id }?.betrag, 30)
        XCTAssertEqual(t2.first { $0.posten?.id == a2.id }?.betrag, 170)
    }

    func testWunschNichtBeiMonatlichMehrSparen() {
        let wunsch = Sparziel(name: "Maus", zielbetrag: 130)
        let (daten, anlage) = wunschDaten([wunsch])
        let teile = daten.verteileMehr(200, ab: november + 1, jetzt: november)
        XCTAssertEqual(teile.map { $0.posten?.id }, [anlage.id])
    }

    func testWunschOhneAndereEmpfaengerBekommtAlles() {
        let wunsch = Sparziel(name: "Maus", zielbetrag: 130)
        let daten = AppDaten(posten: [posten("Gehalt", .einnahme, 3000)], ziele: [wunsch])
        let teile = daten.verteileMehr(100, ab: november + 1, jetzt: november, einmalig: true)
        XCTAssertEqual(teile.map { $0.betrag }, [100])
    }

    func testEigeneRateWaechstOhneSparpostenUndBekommtKeinenRest() {
        let gutscheine = Sparziel(name: "Fernseher-Box", zielbetrag: 350, stand: 120, monatlich: 30, standAm: "2026-11")
        XCTAssertFalse(gutscheine.istWunsch)
        XCTAssertEqual(gutscheine.aktualisiert(posten: [], jetzt: november).stand, 120, accuracy: 0.01)
        XCTAssertEqual(gutscheine.aktualisiert(posten: [], jetzt: november + 2).stand, 180, accuracy: 0.01)

        let (daten, anlage) = wunschDaten([gutscheine])
        let teile = daten.verteileMehr(200, ab: november + 1, jetzt: november, einmalig: true)
        XCTAssertEqual(teile.map { $0.posten?.id }, [anlage.id])
    }

    // MARK: Termin ohne Pflicht

    private func ohnePflicht(stand: Double = 0) -> Sparziel {
        // November 2026 bis Oktober 2027 = 12 Monatsabschlüsse
        Sparziel(name: "Sondertilgung", zielbetrag: 1200, stand: stand, standAm: "2026-11", bis: "2027-10", freiwillig: true)
    }

    func testTerminOhnePflichtBekommtKeineSparrate() {
        let ziel = ohnePflicht()
        XCTAssertNil(ziel.noetigeRate(bei: Kennzahlen(), jetzt: november))
        XCTAssertEqual(ziel.kursRate(bei: Kennzahlen(), jetzt: november), 100)
        XCTAssertFalse(ziel.istWunsch)
        let daten = AppDaten(posten: [posten("Gehalt", .einnahme, 3000)], ziele: [ziel])
        XCTAssertNil(daten.zielAutopilot(jetzt: november))
        // Auch kein „mehr sparen“ im Monat und kein Umleiten einer Sparrate dorthin.
        XCTAssertTrue(daten.verteileMehr(200, ab: november + 1, jetzt: november).isEmpty)
    }

    func testTerminOhnePflichtNachNotgroschenVorWuenschen() {
        let spar = posten("Notgroschen-Konto", .sparen, 50)
        let not = Sparziel(name: "Notgroschen", zielbetrag: nil, stand: 0, postenID: spar.id, standAm: "2026-11")
        let wunsch = Sparziel(name: "Maus", zielbetrag: 1000)
        let ziel = ohnePflicht()
        let anlage = posten("Geldanlage", .sparen, 300)
        let miete = posten("Miete", .ausgabe, 100)
        let daten = AppDaten(posten: [posten("Gehalt", .einnahme, 3000), miete, spar, anlage],
                             ziele: [wunsch, ziel, not])
        // Notgroschen (3 × 100 € = 300 €) zuerst, dann der Monatsanteil (100 €), vom Rest die Hälfte für den Wunsch.
        let teile = daten.verteileMehr(600, ab: november + 1, jetzt: november, einmalig: true)
        XCTAssertEqual(teile.first { $0.ziel?.id == not.id }?.betrag, 300)
        XCTAssertEqual(teile.first { $0.ziel?.id == ziel.id }?.betrag, 100)
        XCTAssertNil(teile.first { $0.ziel?.id == ziel.id }?.posten)
        XCTAssertEqual(teile.first { $0.ziel?.id == wunsch.id }?.betrag, 100)
        XCTAssertEqual(teile.first { $0.posten?.id == anlage.id }?.betrag, 100)

        // Reicht es nur für einen Teil, bekommt das Ziel ohne Pflicht höchstens zwei Drittel davon (Timo, 16.12.2026),
        // vom letzten Drittel die Hälfte der Wunsch und die andere Hälfte die Geldanlage.
        let wenig = AppDaten(posten: [posten("Gehalt", .einnahme, 3000), anlage], ziele: [wunsch, ziel])
            .verteileMehr(60, ab: november + 1, jetzt: november, einmalig: true)
        XCTAssertEqual(wenig.first { $0.ziel?.id == ziel.id }?.betrag, 40)
        XCTAssertEqual(wenig.first { $0.ziel?.id == wunsch.id }?.betrag, 10)
        XCTAssertEqual(wenig.first { $0.posten?.id == anlage.id }?.betrag, 10)

        // Ohne Wünsche und Sparposten bekommt es seinen ganzen Monatsanteil, aber nicht mehr.
        let allein = AppDaten(posten: [posten("Gehalt", .einnahme, 3000)], ziele: [ziel])
        XCTAssertEqual(allein.verteileMehr(60, ab: november + 1, jetzt: november, einmalig: true).map { $0.betrag }, [60])
        XCTAssertEqual(allein.verteileMehr(500, ab: november + 1, jetzt: november, einmalig: true).map { $0.betrag }, [100])

        // Nur mit Geldanlage: zwei Drittel für das Ziel, ein Drittel für die Anlage.
        let mitAnlage = AppDaten(posten: [posten("Gehalt", .einnahme, 3000), anlage], ziele: [ziel])
            .verteileMehr(90, ab: november + 1, jetzt: november, einmalig: true)
        XCTAssertEqual(mitAnlage.first { $0.ziel?.id == ziel.id }?.betrag, 60)
        XCTAssertEqual(mitAnlage.first { $0.posten?.id == anlage.id }?.betrag, 30)

        // Zwei solche Ziele teilen sich die zwei Drittel im Verhältnis ihrer Monatsanteile (100 € und 200 €).
        let zweites = Sparziel(name: "Rücklage Auto", zielbetrag: 2400, stand: 0, standAm: "2026-11", bis: "2027-10", freiwillig: true)
        let beide = AppDaten(posten: [posten("Gehalt", .einnahme, 3000), anlage], ziele: [ziel, zweites])
            .verteileMehr(90, ab: november + 1, jetzt: november, einmalig: true)
        XCTAssertEqual(beide.first { $0.ziel?.id == ziel.id }?.betrag, 20)
        XCTAssertEqual(beide.first { $0.ziel?.id == zweites.id }?.betrag, 40)
        XCTAssertEqual(beide.first { $0.posten?.id == anlage.id }?.betrag, 30)

        // Hinkt es hinterher, wächst der Monatsanteil von selbst.
        XCTAssertEqual(ohnePflicht().kursRate(bei: Kennzahlen(), jetzt: november + 6), 200)
    }

    func testTerminOhnePflichtErinnertUndStartetNeu() throws {
        let ziel = ohnePflicht(stand: 700)
        let daten = AppDaten(posten: [posten("Gehalt", .einnahme, 3000)], ziele: [ziel])
        let oktober = Monate.index(jahr: 2027, monat: 10)
        XCTAssertTrue(daten.terminOhnePflicht(jetzt: oktober - 2).isEmpty)
        let v = try XCTUnwrap(daten.terminOhnePflicht(jetzt: oktober - 1).first)
        XCTAssertTrue(v.text.contains("Kein Muss"))
        XCTAssertNotNil(daten.terminOhnePflicht(jetzt: oktober + 1).first)

        let neu = v.anwenden(daten)
        let z = try XCTUnwrap(neu.ziele.first)
        XCTAssertEqual(z.stand, 0)
        XCTAssertEqual(z.bis, "2028-10")
        XCTAssertTrue(z.freiwillig)
        XCTAssertTrue(neu.terminOhnePflicht(jetzt: oktober).isEmpty)
        // Ziele mit festem Termin erinnern so nicht.
        var pflicht = ziel
        pflicht.freiwillig = false
        XCTAssertTrue(AppDaten(ziele: [pflicht]).terminOhnePflicht(jetzt: oktober).isEmpty)
    }

    // MARK: Dateiformat

    func testAlteDateienOhneNeueFelder() throws {
        let json = #"{"version":2,"posten":[],"verlauf":[{"id":"2026-10","kontostand":100}],"ziele":[{"name":"Urlaub","zielbetrag":1000,"stand":0,"monatlich":0}]}"#
        let d = try JSONDecoder().decode(AppDaten.self, from: Data(json.utf8))
        XCTAssertNil(d.ziele.first?.bis)

        var mitTermin = Sparziel(name: "Urlaub", zielbetrag: 1000)
        mitTermin.bis = "2027-06"
        let wieder = try JSONDecoder().decode(Sparziel.self, from: JSONEncoder().encode(mitTermin))
        XCTAssertEqual(wieder.bisIndex, Monate.index(jahr: 2027, monat: 6))
        XCTAssertFalse(d.ziele.first?.freiwillig ?? true)
        mitTermin.freiwillig = true
        XCTAssertTrue(try JSONDecoder().decode(Sparziel.self, from: JSONEncoder().encode(mitTermin)).freiwillig)
    }

    // MARK: Was bis zum Gehalt noch abgeht (Menüleiste)

    func testNochBisGehalt() {
        let (daten, _, _) = gehaltDaten(gehaltTag: 28)
        let a = daten.abgleich()
        // 25.11.: Der 28.11.2026 ist ein Samstag, das Gehalt kommt Freitag, den 27. Bis dahin nur noch das Handy am 26.
        let vorher = daten.nochBisGehalt(jahr: 2026, monat: 11, tag: 25, mitRuecklagenkonto: true, abgleich: a)
        XCTAssertEqual(vorher.betrag, 30, accuracy: 0.01)
        XCTAssertEqual(vorher.gehaltTag, 27)
        XCTAssertEqual(vorher.bisTag, 27)
        XCTAssertEqual(vorher.gehaltText, "27. November")
        // Nach dem Gehalt beginnt die neue Runde: Miete und Sparraten am 1., Handy am 26. Dezember (2. Weihnachtstag,
        // Samstag – geht erst Montag, den 28., ab, zusammen mit dem Gehalt).
        let neu = daten.nochBisGehalt(jahr: 2026, monat: 11, tag: 28, mitRuecklagenkonto: true, abgleich: a)
        XCTAssertEqual(neu.betrag, 1430, accuracy: 0.01)
        XCTAssertEqual(neu.gehaltText, "28. Dezember")
        XCTAssertEqual(neu.punkte.map(\.tag), [1, 28])
        // Am Gehaltstag selbst zählt schon die neue Runde.
        XCTAssertEqual(daten.nochBisGehalt(jahr: 2026, monat: 11, tag: 27, mitRuecklagenkonto: true, abgleich: a).betrag, 1430,
                       accuracy: 0.01)
        // Ohne Gehalt zählt der Rest des Monats.
        var ohne = daten
        ohne.posten.removeAll { $0.art == .einnahme }
        let rest = ohne.nochBisGehalt(jahr: 2026, monat: 11, tag: 25, mitRuecklagenkonto: true, abgleich: ohne.abgleich())
        XCTAssertEqual(rest.betrag, 30, accuracy: 0.01)
        XCTAssertNil(rest.gehaltTag)
        XCTAssertEqual(rest.bisTag, 30)
        // Eine Abbuchung am Gehaltstag selbst zählt noch mit.
        var amGehaltstag = daten
        amGehaltstag.posten.append(posten("Kontoführung", .ausgabe, 9, tag: 27))
        let mit = amGehaltstag.nochBisGehalt(jahr: 2026, monat: 11, tag: 25, mitRuecklagenkonto: true, abgleich: amGehaltstag.abgleich())
        XCTAssertEqual(mit.betrag, 39, accuracy: 0.01)
        // Zeitstrahl auf „Heute“: ein Punkt je Tag, zusammen genau der Betrag.
        XCTAssertEqual(mit.punkte.map(\.tag), [26, 27])
        // Fällig am Samstag, dem eingetragenen Gehaltstag: geht erst Montag ab, also nach dem Gehalt.
        var amSamstag = daten
        amSamstag.posten.append(posten("Kontoführung", .ausgabe, 9, tag: 28))
        XCTAssertEqual(amSamstag.nochBisGehalt(jahr: 2026, monat: 11, tag: 25, mitRuecklagenkonto: true,
                                               abgleich: amSamstag.abgleich()).betrag, 30, accuracy: 0.01)
        XCTAssertEqual(mit.punkte.reduce(0.0) { $0 + $1.betrag }, mit.betrag, accuracy: 0.01)
        XCTAssertEqual(neu.punkte.reduce(0.0) { $0 + $1.betrag }, neu.betrag, accuracy: 0.01)
        XCTAssertEqual(neu.punkte.first?.tag, 1)
    }
}
