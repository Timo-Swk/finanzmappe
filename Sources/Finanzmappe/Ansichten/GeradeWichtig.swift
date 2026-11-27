import SwiftUI

/// Ein Punkt, um den du dich kümmern solltest.
struct Hinweis: Identifiable {
    let id: String
    let symbol: String
    let farbe: Color
    let titel: String
    let text: String
    let knopf: String
    let aktion: () -> Void
    var nebenKnopf: String? = nil
    var nebenAktion: (() -> Void)? = nil
    var hilfe: String? = nil
    /// Punkte der Einrichtungs-Checkliste – stehen nur in der Übersicht, nicht in der Menüleiste.
    var einrichtung = false
}

/// Zustand des Menüleisten-Symbols (bewusst nur vier Symbole, damit sie eindeutig bleiben; kein Punkt dahinter).
enum MenueleistenLage {
    case normal, hinweis, abschluss, achtung

    var symbol: String {
        switch self {
        case .normal: return "chart.bar.fill"   // wird in der Menüleiste als `AppBalken` gemalt
        case .hinweis: return "lightbulb.fill"
        case .abschluss: return "checklist"
        case .achtung: return "exclamationmark.triangle.fill"
        }
    }
}

/// Wohin ein Hinweis-Knopf führt, wenn er nicht direkt etwas erledigt.
enum HinweisZiel {
    case bereich(Bereich)
    case posten(UUID)
    case postenListe(PostenArt)
    case abschluss(String?)
    case aboCheck
}

/// Was gerade ansteht – an einer Stelle gerechnet für „Gerade wichtig“ in der Übersicht,
/// das Menüleisten-Fenster und den Punkt am Menüleisten-Symbol.
struct GeradeWichtig: DynamicProperty {
    @Environment(Store.self) private var store
    @AppStorage("ausgeblendeterAbschlussHinweis") private var abschlussAusgeblendet = ""
    @AppStorage("umbuchungErledigt") private var umbuchungErledigt = ""
    /// Betrag des Dauerauftrags aufs Rücklagenkonto, den Timo bestätigt hat (0 = keiner).
    @AppStorage("dauerauftragRuecklagen") private var dauerauftrag = 0.0
    @AppStorage("ruecklagenkontoAn") private var ruecklagenkontoAn = true
    @AppStorage("ruecklagenkontoName") private var kontoName = "Tagesgeld"
    @AppStorage("einrichtungUebersprungen") private var uebersprungenText = ""
    @AppStorage("aboCheckAm") private var aboCheckAm = ""
    /// So viel soll am Monatsende (vor dem Gehalt) mindestens auf dem Girokonto sein, 0 = egal.
    @AppStorage("girokontoPuffer") private var puffer = 0.0
    /// Gehaltstermin, für den der Abschluss vor dem Gehalt erledigt ist (`VorDemGehalt.schluessel`).
    @AppStorage("restVorGehaltErledigt") private var restErledigt = ""

    /// Alle Einstellungen, von denen die Hinweise abhängen – Teil der Schlüssel für `Store.gemerkt`.
    private var einstellungen: String {
        "\(ruecklagenkontoAn)|\(kontoName)|\(uebersprungenText)|\(puffer)|\(dauerauftrag)"
    }

    private var uebersprungen: Set<String> {
        Set(uebersprungenText.split(separator: ",").map(String.init))
    }

    /// „Kontostand vor dem Gehalt“ steht an (nur mit Puffer), solange der Monat nicht schon von Hand abgeschlossen ist.
    var restVorGehalt: VorDemGehalt? {
        guard puffer > 0,
              let v = store.gemerkt("vorDemGehalt-\(einstellungen)", { store.vorDemGehalt(mitRuecklagenkonto: ruecklagenkontoAn) }),
              restErledigt != v.schluessel else { return nil }
        let t = Monate.ausIndex(v.abschlussIndex)
        if let e = store.eintrag(jahr: t.jahr, monat: t.monat), e.abgeschlossen, !e.automatisch, e.kontostand != nil {
            return nil
        }
        return v
    }

    // MARK: Menüleiste

    /// Monat, den das Menüleisten-Fenster gerade zum Abschließen anbietet: offener/unvollständiger Vormonat
    /// oder – am letzten Tag – der laufende Monat. „Ausblenden“ aus der Übersicht gilt auch hier.
    var abschlussZiel: MonatsEintrag? {
        if let h = store.abschlussHinweis(nachTagen: Store.autoAbschlussTage) {
            switch h {
            case .offen(let e, _): return restVorGehalt?.abschlussIndex == e.index ? nil : e
            case .automatisch(let e): return abschlussAusgeblendet == e.id ? nil : e
            }
        }
        let heute = Monate.heute()
        // Am Monatsletzten nicht, wenn gerade „Kontostand vor dem Gehalt“ ansteht – der schließt den Monat mit ab.
        if Monate.resttage() == 0, restVorGehalt == nil {
            let e = store.eintrag(jahr: heute.jahr, monat: heute.monat)
            if e?.abgeschlossen != true {
                return e ?? MonatsEintrag(id: Monate.schluessel(jahr: heute.jahr, monat: heute.monat))
            }
        }
        return nil
    }

    /// Hinweise fürs Menüleisten-Fenster: ohne Monatsabschluss (der hat dort sein eigenes Feld)
    /// und ohne Einrichtungs-Checkliste.
    func fuerMenueleiste(gehe: @escaping (HinweisZiel) -> Void) -> [Hinweis] {
        hinweise(gehe: gehe).filter { $0.id != "abschluss" && !$0.einrichtung }
    }

    /// Punkt am Menüleisten-Symbol: Im Fenster steht etwas, um das du dich kümmern solltest.
    var stehtEtwasAn: Bool {
        abschlussZiel != nil || !fuerMenueleiste(gehe: { _ in }).isEmpty
    }

    /// Welches Symbol die Menüleiste zeigt: Warndreieck bei Gefahr fürs Geld, Liste mit Haken, wenn ein
    /// Abschluss ansteht, Glühbirne bei einem anderen Hinweis, sonst die Balken.
    var menueleistenLage: MenueleistenLage {
        let ids = fuerMenueleiste(gehe: { _ in }).map(\.id)
        if ids.contains(where: { $0 == "engpass" || $0 == "ruecklagen-luecke" || $0.hasPrefix("vorschlag-ruecklage-") }) {
            return .achtung
        }
        if abschlussZiel != nil || ids.contains("rest-vor-gehalt") { return .abschluss }
        return ids.isEmpty ? .normal : .hinweis
    }

    // MARK: Alle Hinweise

    /// Reihenfolge = Dringlichkeit.
    func hinweise(gehe: @escaping (HinweisZiel) -> Void) -> [Hinweis] {
        var liste: [Hinweis] = []
        let heute = Monate.heute()
        let uebersprungen = self.uebersprungen
        let kontoName = self.kontoName

        // 1. Girokonto wird knapp
        if let e = store.gemerkt("engpass-\(einstellungen)", { store.girokontoEngpass(mitRuecklagenkonto: ruecklagenkontoAn) }) {
            let tipp = ruecklagenkontoAn ? "Hol rechtzeitig etwas vom \(kontoName) zurück" : "Plane einen Puffer ein"
            liste.append(Hinweis(
                id: "engpass", symbol: "exclamationmark.triangle", farbe: Theme.fehler,
                titel: e.titel,
                text: "\(e.text) \(tipp) oder schieb eine Ausgabe.",
                knopf: "Fälligkeiten", aktion: { gehe(.bereich(.kalender)) },
                hilfe: "Gerechnet ab deinem letzten Kontostand, mit allen geplanten Zahlungen – und als ob du dein frei verfügbares Geld gleichmäßig ausgibst."))
        }

        // 2. Monatsabschluss
        // (Steht „Kontostand vor dem Gehalt“ für denselben Monat an, reicht der.)
        let vorGehaltIndex = restVorGehalt?.abschlussIndex
        if let abschluss = store.abschlussHinweis(nachTagen: Store.autoAbschlussTage), !Self.betrifft(abschluss, vorGehaltIndex) {
            switch abschluss {
            case .offen(let e, let rest):
                liste.append(Hinweis(
                    id: "abschluss", symbol: "calendar.badge.exclamationmark", farbe: Theme.ruecklagen,
                    titel: "\(Monate.name(e.monat)) abschließen", text: Self.offenText(rest),
                    knopf: "Abschließen", aktion: { gehe(.abschluss(e.id)) }))
            case .automatisch(let e):
                if abschlussAusgeblendet != e.id {
                    var h = Hinweis(
                        id: "abschluss", symbol: "checkmark.seal", farbe: Theme.ruecklagen,
                        titel: "\(Monate.name(e.monat)) wurde automatisch abgeschlossen",
                        text: "Trag noch deinen Kontostand nach – die App rechnet ihn aufs Monatsende um, damit Verlauf und Checks stimmen.",
                        knopf: "Nachtragen", aktion: { gehe(.abschluss(e.id)) })
                    h.nebenKnopf = "Ausblenden"
                    h.nebenAktion = { abschlussAusgeblendet = e.id }
                    liste.append(h)
                }
            }
        }

        // 3. Umbuchung zum Monatsanfang – mit Dauerauftrag nur, wenn wirklich etwas zu tun ist
        let monatsSchluessel = Monate.schluessel(jahr: heute.jahr, monat: heute.monat)
        let monatJetzt = Monate.index(jahr: heute.jahr, monat: heute.monat)
        if ruecklagenkontoAn,
           let u = store.gemerkt("umbuchung-\(einstellungen)", {
               store.daten.posten.umbuchungsHinweis(jahr: heute.jahr, monat: heute.monat, tag: heute.tag,
                                                    dauerauftrag: dauerauftrag)
           }),
           u.monatIndex != monatJetzt || umbuchungErledigt != monatsSchluessel {
            let fuerDiesenMonat = u.monatIndex == monatJetzt
            let erledigt: () -> Void = { if fuerDiesenMonat { umbuchungErledigt = monatsSchluessel } }
            var h: Hinweis
            switch u.dauerauftrag {
            case .einrichten(let betrag):
                h = Hinweis(
                    id: "umbuchung", symbol: "arrow.left.arrow.right", farbe: Theme.ruecklagen,
                    titel: u.titel(kontoName: kontoName), text: u.text(kontoName: kontoName),
                    knopf: "Läuft schon", aktion: { dauerauftrag = betrag },
                    hilfe: "Die App merkt sich deinen Dauerauftrag über \(betrag.euro) und meldet sich nur noch, wenn Geld zurück aufs Girokonto muss oder sich der Betrag ändert.")
                h.nebenKnopf = "Diesmal erledigt"
                h.nebenAktion = erledigt
            case .aendern(_, let auf):
                let knopf = u.zurueck > 0 ? "Erledigt" : (auf < 0.01 ? "Gelöscht" : "Angepasst")
                h = Hinweis(
                    id: "umbuchung", symbol: "arrow.left.arrow.right", farbe: Theme.ruecklagen,
                    titel: u.titel(kontoName: kontoName), text: u.text(kontoName: kontoName),
                    knopf: knopf, aktion: { dauerauftrag = auf; if u.zurueck > 0 { erledigt() } },
                    hilfe: "Hat sich bei deinen Rücklagen etwas geändert (neue Jahreszahlung, Sparposten), muss der Dauerauftrag mitziehen – sonst stimmt die Rechnung fürs \(kontoName) nicht mehr.")
            case .passt:
                h = Hinweis(
                    id: "umbuchung", symbol: "arrow.left.arrow.right", farbe: Theme.ruecklagen,
                    titel: u.titel(kontoName: kontoName), text: u.text(kontoName: kontoName),
                    knopf: "Erledigt", aktion: erledigt,
                    hilfe: "Blendet den Hinweis für diesen Monat aus. Nach dem 10. verschwindet er von selbst.")
            }
            liste.append(h)
        }

        // 3b. Kurz vor dem Gehalt: der Monatsabschluss – ein Stand von jetzt schließt den Monat ab und verteilt,
        //     was über dem Puffer liegt (darunter wird nur abgeschlossen). Dasselbe Blatt wie sonst auch.
        let jetztIndex = Monate.aktuellerIndex()
        if let v = restVorGehalt {
            let monat = Monate.name(Monate.ausIndex(v.abschlussIndex).monat)
            var h = Hinweis(
                id: "rest-vor-gehalt", symbol: "calendar.badge.exclamationmark", farbe: Theme.sparen,
                titel: "\(monat) abschließen",
                text: "Gehalt kommt am \(v.datumText). Trag ein, was dein Banking jetzt zeigt – was über deinem Puffer von \(puffer.euroGerundet) liegt, verteilt die App auf deine Ziele.",
                knopf: "Abschließen", aktion: { gehe(.abschluss(Monate.schluessel(index: v.abschlussIndex))) },
                hilfe: "Die App zieht ab, was bis zum Gehalt noch abgebucht wird, lässt deinen Puffer stehen und rechnet den Stand fürs Monatsende um.")
            h.nebenKnopf = "Diesmal nicht"
            h.nebenAktion = { restErledigt = v.schluessel }
            liste.append(h)
        }

        // 3a. Rücklagenkonto reicht nicht – nur, wenn die App keine Extra-Rücklage vorschlagen kann
        //     (sonst steht der Vorschlag weiter unten; „Nein danke“ dort gilt auch hier).
        let vorschlaege = store.gemerkt("vorschlaege-\(einstellungen)") {
            store.vorschlaege(ruecklagenkontoAn: ruecklagenkontoAn, kontoName: kontoName,
                              uebersprungen: uebersprungen, puffer: puffer, dauerauftrag: dauerauftrag)
        }
        if ruecklagenkontoAn, let p = store.gemerkt("prognose-\(einstellungen)", { store.ruecklagenPrognose() }),
           let e = p.monate.first(where: { $0.stand < 0 && $0.index >= jetztIndex }),
           !vorschlaege.contains(where: { $0.id.hasPrefix("vorschlag-ruecklage-") }),
           !uebersprungen.contains("vorschlag-ruecklage-\(Monate.schluessel(index: e.index))") {
            let mehr = Zahl.cent(-e.stand / Double(max(e.index - jetztIndex + 1, 1)))
            liste.append(Hinweis(
                id: "ruecklagen-luecke", symbol: "banknote", farbe: Theme.ruecklagen,
                titel: "\(kontoName) reicht im \(Monate.titel(index: e.index)) nicht",
                text: "Es fehlen voraussichtlich \((-e.stand).euroGerundet). Leg ab jetzt \(mehr.euro) im Monat mehr zurück, dann reicht es.",
                knopf: "Fälligkeiten", aktion: { gehe(.bereich(.kalender)) },
                hilfe: "Gerechnet ab deinem letzten \(kontoName)-Stand mit allen Rücklagen und Jahreszahlungen."))
        }

        // 3b. Schlussrate einer Finanzierung noch nicht eingeplant – erst ein Jahr vor Fälligkeit
        for p in store.daten.posten where p.aktiv && !p.istEinmalig && p.ersetztDurch == nil {
            guard let sr = p.schlussrate, let ende = p.endeIndex, ende >= jetztIndex,
                  let ab = p.schlussrateHinweisAb, jetztIndex >= ab,
                  store.schlussrateZahlung(p) == .offen else { continue }
            let ansparen = p.schlussrateProMonat(ab: jetztIndex).map { " Ansparen hieße \($0.euro) im Monat." } ?? ""
            var h = Hinweis(
                id: "schlussrate-\(p.id.uuidString)", symbol: "flag.checkered", farbe: Theme.ruecklagen,
                titel: "Schlussrate \(sr.euroGerundet) für „\(p.anzeigeName)“ noch nicht eingeplant",
                text: "Fällig im \(Monate.titel(index: ende + 1)).\(ansparen)",
                knopf: "Ansparen", aktion: { store.schlussrateAnsparen(p) },
                hilfe: "Legt einen Sparposten an, der die Schlussrate bis zur Fälligkeit über deine Rücklagen anspart. ⌘Z macht es rückgängig.")
            h.nebenKnopf = "Anschluss"
            h.nebenAktion = { store.anschlussEinplanen(p) }
            liste.append(h)
        }

        // 4. Wechsel-Check und Kündigungstermine
        for k in store.gemerkt("wechsel-\(einstellungen)", { store.wechselKandidaten(uebersprungen: uebersprungen) }) {
            let betrag = "\(k.posten.anzeigeName) · \(k.posten.betrag.euro) \(k.posten.rhythmus.kurz)"
            if k.kuendigung {
                var h = Hinweis(
                    id: "wechsel-\(k.id.uuidString)", symbol: "calendar.badge.clock", farbe: Theme.ruecklagen,
                    titel: "Behalten oder kündigen? \(betrag)",
                    text: k.grund,
                    knopf: "Behalten ✓", aktion: { store.alsVerglichenMarkieren(k.posten) },
                    hilfe: "Der Vertrag läuft weiter. Die App erinnert dich vor dem nächsten Kündigungstermin wieder.")
                h.nebenKnopf = "Gekündigt"
                h.nebenAktion = { store.kuendige([k.posten]) }
                liste.append(h)
                continue
            }
            var h = Hinweis(
                id: "wechsel-\(k.id.uuidString)", symbol: "arrow.triangle.2.circlepath", farbe: Theme.einnahmen,
                titel: "Vergleichen: \(betrag)",
                text: k.grund,
                knopf: "Verglichen ✓", aktion: { store.alsVerglichenMarkieren(k.posten) },
                hilfe: "Heißt: geprüft, ob es günstiger geht – egal ob du gewechselt hast. Die App erinnert dich in einem Jahr bzw. vor der nächsten Verlängerung wieder.")
            h.nebenKnopf = "Nicht erinnern"
            h.nebenAktion = { store.wechselWeckerAus(k.posten) }
            liste.append(h)
        }

        // 5. Abo-Check, einmal im Jahr
        let abos = store.daten.posten.laufendeAbos(jetzt: jetztIndex)
        if AboCheck.faellig(letzterCheck: aboCheckAm.isEmpty ? nil : aboCheckAm, jetzt: jetztIndex, anzahlAbos: abos.count) {
            let summe = abos.reduce(0.0) { $0 + $1.jahresbetrag }
            var h = Hinweis(
                id: "abocheck", symbol: "play.rectangle", farbe: Theme.abos,
                titel: "Abo-Check: \(abos.count) Abos kosten dich \(summe.euroGerundet) im Jahr",
                text: "Einmal im Jahr kurz durchgehen: Nutzt du alles noch?",
                knopf: "Durchgehen", aktion: { gehe(.aboCheck) },
                hilfe: "Abos und Mitgliedschaften. Was du kündigst, endet zum nächsten möglichen Termin.")
            h.nebenKnopf = "Alle behalten"
            h.nebenAktion = { aboCheckAm = monatsSchluessel }
            liste.append(h)
        }

        // 5b. Kontoauszug: Eine Abbuchung, die sonst jeden Monat (bzw. beim letzten Mal) kam, blieb aus
        if !store.daten.umsaetze.isEmpty {
            let fehlend = store.gemerkt("fehlend-\(einstellungen)") {
                store.daten.fehlendeAbbuchungen(store.abgleich, jetzt: jetztIndex)
            }
            for f in fehlend where !uebersprungen.contains(f.id) {
                let p = f.posten
                let merke = { uebersprungenText = (Array(uebersprungen) + [f.id]).joined(separator: ",") }
                let bisher = p.rhythmus == .monatlich
                    ? "Sonst stand die Zahlung über \(p.betrag.euro) jeden Monat im Kontoauszug."
                    : "Im \(Monate.titel(index: f.zuletzt ?? f.monat)) stand die Zahlung über \(p.betrag.euro) noch im Kontoauszug."
                var h = Hinweis(
                    id: f.id, symbol: "questionmark.circle", farbe: Theme.ruecklagen,
                    titel: "„\(p.anzeigeName)“ wurde im \(Monate.titel(index: f.monat)) nicht abgebucht",
                    text: "\(bisher) Gekündigt oder ausgelaufen?",
                    knopf: "Ist beendet", aktion: { store.beende(p, nachMonat: f.monat - 1); merke() },
                    hilfe: "Der Posten endet dann mit dem Vormonat. ⌘Z macht es rückgängig.")
                h.nebenKnopf = "Passt so"
                h.nebenAktion = merke
                liste.append(h)
            }
        }

        // 6. Vorschläge mit Ein-Klick-Annahme (auch aus dem Kontoauszug)
        for v in vorschlaege {
            let merken = { uebersprungenText = (Array(uebersprungen) + [v.id]).joined(separator: ",") }
            var h = Hinweis(
                id: v.id, symbol: v.symbol, farbe: Theme.sparen,
                titel: v.titel, text: v.text, knopf: v.knopf,
                aktion: { store.uebernehme(v); merken() },
                hilfe: v.hilfe ?? "Übernimmt den Vorschlag in deine Posten. ⌘Z macht es rückgängig.")
            h.nebenKnopf = "Nein danke"
            h.nebenAktion = merken
            liste.append(h)
        }

        // 7. Einrichtung
        let einrichtung = store.gemerkt("einrichtung-\(einstellungen)") {
            store.einrichtungsPunkte(ruecklagenkontoAn: ruecklagenkontoAn, kontoName: kontoName, uebersprungen: uebersprungen)
        }
        for p in einrichtung {
            let ziel: HinweisZiel
            switch p.aktion {
            case .posten(let id): ziel = .posten(id)
            case .bereich(let b): ziel = .bereich(b)
            case .postenListe(let art): ziel = .postenListe(art)
            case .abschluss: ziel = .abschluss(nil)
            }
            var h = Hinweis(id: p.id, symbol: "checklist", farbe: Theme.akzentText,
                            titel: p.titel, text: p.text, knopf: p.knopf,
                            aktion: { gehe(ziel) }, einrichtung: true)
            if p.ueberspringbar {
                h.nebenKnopf = "Überspringen"
                h.nebenAktion = { uebersprungenText = (Array(uebersprungen) + [p.id]).joined(separator: ",") }
            }
            liste.append(h)
        }
        return liste
    }

    private static func betrifft(_ a: Store.AbschlussHinweis, _ index: Int?) -> Bool {
        guard let index, case .offen(let e, _) = a else { return false }
        return e.index == index
    }

    private static func offenText(_ rest: Int?) -> String {
        let basis = "Trag deine Kontostände vom Monatsende ein."
        guard let rest else { return basis }
        if rest <= 0 { return basis + " Sonst schließt die App ihn heute automatisch ab." }
        if rest == 1 { return basis + " Sonst schließt die App ihn morgen automatisch ab." }
        return basis + " Sonst schließt die App ihn in \(rest) Tagen automatisch ab."
    }
}
