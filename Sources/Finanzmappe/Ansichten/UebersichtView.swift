import SwiftUI
import Charts

struct UebersichtView: View {
    @Environment(Store.self) private var store
    @Binding var auswahl: Bereich

    var body: some View {
        let heute = Monate.heute()
        Seite(kopf: Monate.begruessung(), titel: Monate.titel(jahr: heute.jahr, monat: heute.monat)) {
            Button("+ Posten") {
                NotificationCenter.default.post(name: .neuerPosten, object: nil)
            }
            .buttonStyle(.akzent)
            .keyboardShortcut("n", modifiers: .command)
        } inhalt: {
            GeradeWichtigKarte(auswahl: $auswahl)
            HeroKarte()
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 320), spacing: 18, alignment: .top)], alignment: .leading, spacing: 18) {
                NaechsteKarte(auswahl: $auswahl)
                HinweisSpalte()
            }
        }
    }
}

// MARK: - Gerade wichtig

/// Ein Punkt, um den du dich kümmern solltest.
private struct Hinweis: Identifiable {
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
}

/// Alle Hinweise an einer Stelle, nach Dringlichkeit sortiert – höchstens drei sichtbar.
/// Verschwindet ganz, wenn nichts ansteht.
private struct GeradeWichtigKarte: View {
    @Environment(Store.self) private var store
    @Binding var auswahl: Bereich
    private let autoAbschlussTage = Store.autoAbschlussTage
    @AppStorage("ausgeblendeterAbschlussHinweis") private var abschlussAusgeblendet = ""
    @AppStorage("umbuchungErledigt") private var umbuchungErledigt = ""
    @AppStorage("ruecklagenkontoAn") private var ruecklagenkontoAn = true
    @AppStorage("ruecklagenkontoName") private var kontoName = "Tagesgeld"
    @AppStorage("einrichtungUebersprungen") private var uebersprungenText = ""
    @AppStorage("aboCheckAm") private var aboCheckAm = ""
    @State private var alleZeigen = false
    @State private var zeigeAboCheck = false

    private var uebersprungen: Set<String> {
        Set(uebersprungenText.split(separator: ",").map(String.init))
    }

    var body: some View {
        let liste = hinweise
        if !liste.isEmpty {
            Karte(polsterung: 20) {
                HStack {
                    Image(systemName: "sparkles")
                        .foregroundStyle(Theme.akzentText)
                    Text("Gerade wichtig")
                        .font(.system(size: 15, weight: .semibold))
                    Spacer()
                    if liste.count > 3 {
                        Button(alleZeigen ? "Weniger zeigen" : "+\(liste.count - 3) weitere") {
                            withAnimation(.easeOut(duration: 0.2)) { alleZeigen.toggle() }
                        }
                        .buttonStyle(.plain)
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.gedaempft)
                    }
                }
                VStack(spacing: 8) {
                    ForEach(alleZeigen ? liste : Array(liste.prefix(3))) { h in
                        zeile(h)
                    }
                }
            }
            .sheet(isPresented: $zeigeAboCheck) {
                AboCheckBlatt()
            }
        }
    }

    private func zeile(_ h: Hinweis) -> some View {
        HStack(spacing: 14) {
            IconBadge(symbol: h.symbol, farbe: h.farbe, groesse: 32)
            VStack(alignment: .leading, spacing: 2) {
                Text(h.titel)
                    .font(.system(size: 14, weight: .medium))
                Text(h.text)
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.gedaempft)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 12)
            if let neben = h.nebenKnopf, let nebenAktion = h.nebenAktion {
                Button(neben, action: nebenAktion)
                    .buttonStyle(.plain)
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.gedaempft)
            }
            Button(h.knopf, action: h.aktion)
                .buttonStyle(.akzent)
                .help(h.hilfe ?? h.titel)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(Theme.flaeche2.opacity(0.6), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
    }

    /// Reihenfolge = Dringlichkeit.
    private var hinweise: [Hinweis] {
        var liste: [Hinweis] = []
        let heute = Monate.heute()

        // 1. Girokonto wird knapp
        if let e = store.girokontoEngpass(mitRuecklagenkonto: ruecklagenkontoAn) {
            let tipp = ruecklagenkontoAn ? "Hol rechtzeitig etwas vom \(kontoName) zurück" : "Plane einen Puffer ein"
            liste.append(Hinweis(
                id: "engpass", symbol: "exclamationmark.triangle", farbe: Theme.fehler,
                titel: "Girokonto wird am \(e.datumText) knapp",
                text: "Laut Plan voraussichtlich \(e.stand.euroGerundet). \(tipp) oder schieb eine Ausgabe.",
                knopf: "Kalender", aktion: { auswahl = .kalender },
                hilfe: "Gerechnet ab deinem letzten Kontostand, mit allen geplanten Zahlungen – und als ob du dein frei verfügbares Geld gleichmäßig ausgibst."))
        }

        // 2. Monatsabschluss
        if let abschluss = store.abschlussHinweis(nachTagen: autoAbschlussTage) {
            switch abschluss {
            case .offen(let e, let rest):
                liste.append(Hinweis(
                    id: "abschluss", symbol: "calendar.badge.exclamationmark", farbe: Theme.ruecklagen,
                    titel: "\(Monate.name(e.monat)) abschließen", text: offenText(rest),
                    knopf: "Abschließen", aktion: { abschliessen(e.id) }))
            case .automatisch(let e):
                if abschlussAusgeblendet != e.id {
                    var h = Hinweis(
                        id: "abschluss", symbol: "checkmark.seal", farbe: Theme.ruecklagen,
                        titel: "\(Monate.name(e.monat)) wurde automatisch abgeschlossen",
                        text: "Trag noch deine Kontostände vom Monatsende nach, damit Verlauf und Checks stimmen.",
                        knopf: "Nachtragen", aktion: { abschliessen(e.id) })
                    h.nebenKnopf = "Ausblenden"
                    h.nebenAktion = { abschlussAusgeblendet = e.id }
                    liste.append(h)
                }
            }
        }

        // 3. Umbuchung zum Monatsanfang
        let monatsSchluessel = Monate.schluessel(jahr: heute.jahr, monat: heute.monat)
        if ruecklagenkontoAn, heute.tag <= 10, umbuchungErledigt != monatsSchluessel,
           let u = store.daten.posten.umbuchung(jahr: heute.jahr, monat: heute.monat) {
            liste.append(Hinweis(
                id: "umbuchung", symbol: "arrow.left.arrow.right", farbe: Theme.ruecklagen,
                titel: "Umbuchen im \(Monate.name(heute.monat))", text: u.text(kontoName: kontoName),
                knopf: "Erledigt", aktion: { umbuchungErledigt = monatsSchluessel },
                hilfe: "Blendet den Hinweis für diesen Monat aus. Nach dem 10. verschwindet er von selbst."))
        }

        // 4. Wechsel-Check und Kündigungstermine
        for k in store.wechselKandidaten(uebersprungen: uebersprungen) {
            let betrag = "\(k.posten.name) · \(k.posten.betrag.euro) \(k.posten.rhythmus.kurz)"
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
        let jetzt = Monate.aktuellerIndex()
        let abos = store.daten.posten.laufendeAbos(jetzt: jetzt)
        if AboCheck.faellig(letzterCheck: aboCheckAm.isEmpty ? nil : aboCheckAm, jetzt: jetzt, anzahlAbos: abos.count) {
            let summe = abos.reduce(0.0) { $0 + $1.jahresbetrag }
            var h = Hinweis(
                id: "abocheck", symbol: "play.rectangle", farbe: Theme.abos,
                titel: "Abo-Check: \(abos.count) Abos kosten dich \(summe.euroGerundet) im Jahr",
                text: "Einmal im Jahr kurz durchgehen: Nutzt du alles noch?",
                knopf: "Durchgehen", aktion: { zeigeAboCheck = true },
                hilfe: "Abos und Mitgliedschaften. Was du kündigst, endet zum nächsten möglichen Termin.")
            h.nebenKnopf = "Alle behalten"
            h.nebenAktion = { aboCheckAm = monatsSchluessel }
            liste.append(h)
        }

        // 6. Vorschläge mit Ein-Klick-Annahme
        for v in store.vorschlaege(ruecklagenkontoAn: ruecklagenkontoAn, kontoName: kontoName,
                                   uebersprungen: uebersprungen) {
            let bisher = uebersprungen
            let merken = { uebersprungenText = (Array(bisher) + [v.id]).joined(separator: ",") }
            var h = Hinweis(
                id: v.id, symbol: v.symbol, farbe: Theme.sparen,
                titel: v.titel, text: v.text, knopf: v.knopf,
                aktion: { store.uebernehme(v); merken() },
                hilfe: "Übernimmt den Vorschlag in deine Posten. ⌘Z macht es rückgängig.")
            h.nebenKnopf = "Nein danke"
            h.nebenAktion = merken
            liste.append(h)
        }

        // 7. Einrichtung
        for p in store.einrichtungsPunkte(ruecklagenkontoAn: ruecklagenkontoAn, kontoName: kontoName,
                                          uebersprungen: uebersprungen) {
            var h = Hinweis(id: p.id, symbol: "checklist", farbe: Theme.akzentText,
                            titel: p.titel, text: p.text, knopf: p.knopf,
                            aktion: { ausfuehren(p.aktion) })
            if p.ueberspringbar {
                let bisher = uebersprungen
                h.nebenKnopf = "Überspringen"
                h.nebenAktion = { uebersprungenText = (Array(bisher) + [p.id]).joined(separator: ",") }
            }
            liste.append(h)
        }
        return liste
    }

    private func offenText(_ rest: Int?) -> String {
        let basis = "Trag deine Kontostände vom Monatsende ein."
        guard let rest else { return basis }
        if rest <= 0 { return basis + " Sonst schließt die App ihn heute automatisch ab." }
        if rest == 1 { return basis + " Sonst schließt die App ihn morgen automatisch ab." }
        return basis + " Sonst schließt die App ihn in \(rest) Tagen automatisch ab."
    }

    private func abschliessen(_ schluessel: String?) {
        NotificationCenter.default.post(name: .monatAbschliessen, object: schluessel)
    }

    private func ausfuehren(_ aktion: EinrichtungsPunkt.Aktion) {
        switch aktion {
        case .posten(let id):
            NotificationCenter.default.post(name: .bearbeitePosten, object: id)
        case .bereich(let b):
            auswahl = b
        case .postenListe(let art):
            UserDefaults.standard.set(art.rawValue, forKey: "postenReiter")
            auswahl = .posten
        case .abschluss:
            abschliessen(nil)
        }
    }
}

// MARK: - Rücklagen-Check

/// Prüft anhand des letzten Tagesgeld-Stands, ob die Rücklagen für alle Jahreszahlungen reichen.
private struct RuecklagenKarte: View {
    @Environment(Store.self) private var store
    @AppStorage("ruecklagenkontoAn") private var an = true
    @AppStorage("ruecklagenkontoName") private var name = "Tagesgeld"
    let zumAbschluss: () -> Void

    var body: some View {
        if an {
            if let p = store.ruecklagenPrognose() {
                let jetzt = Monate.aktuellerIndex()
                Karte(polsterung: 18) {
                    VStack(alignment: .leading, spacing: 5) {
                        HStack {
                            Text("Rücklagen-Check · \(name)")
                                .font(.system(size: 12))
                                .foregroundStyle(Theme.gedaempft)
                            Spacer()
                            Image(systemName: p.ersterEngpass == nil ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                                .foregroundStyle(p.ersterEngpass == nil ? Theme.akzentText : Theme.ruecklagen)
                        }
                        if let e = p.ersterEngpass {
                            Text("Im \(Monate.titel(index: e.index)) fehlen voraussichtlich \((-e.stand).euroGerundet)")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(Theme.ruecklagen)
                            if let mehr = p.mehrProMonat(abIndex: jetzt) {
                                Text("Leg ab jetzt \(mehr.euro) im Monat mehr zurück, dann reicht es.")
                                    .font(.system(size: 12))
                                    .foregroundStyle(Theme.gedaempft)
                            }
                        } else {
                            Text("Reicht für alle Jahreszahlungen")
                                .font(.system(size: 14, weight: .semibold))
                            if let t = p.tiefster {
                                Text("Tiefster Stand: \(t.stand.euroGerundet) im \(Monate.titel(index: t.index))")
                                    .font(.system(size: 12))
                                    .monospacedDigit()
                                    .foregroundStyle(Theme.gedaempft)
                            }
                        }
                        if let stand = p.stand(amEndeVon: jetzt) {
                            Text("Ende \(Monate.name(Monate.heute().monat)) voraussichtlich \(stand.euroGerundet)")
                                .font(.system(size: 12))
                                .monospacedDigit()
                                .foregroundStyle(Theme.leise)
                        }
                    }
                }
            } else {
                Karte(polsterung: 18) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Rücklagen-Check · \(name)")
                            .font(.system(size: 12))
                            .foregroundStyle(Theme.gedaempft)
                        Text("Trag beim Monatsabschluss einmal deinen \(name)-Stand ein. Dann prüft die App, ob deine Rücklagen für alle Jahreszahlungen reichen.")
                            .font(.system(size: 13))
                            .fixedSize(horizontal: false, vertical: true)
                        Button("Zum Monatsabschluss →", action: zumAbschluss)
                            .buttonStyle(.plain)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(Theme.akzentText)
                    }
                }
            }
        }
    }
}

// MARK: - Hero

private struct HeroKarte: View {
    @Environment(Store.self) private var store

    var body: some View {
        let k = store.kennzahlen
        let heute = Monate.heute()
        let tage = Double(Monate.anzahlTage(jahr: heute.jahr, monat: heute.monat))
        Karte(polsterung: 28, hintergrund: AnyShapeStyle(
            RadialGradient(colors: [Theme.heroVerlauf, Theme.flaeche], center: .topTrailing, startRadius: 0, endRadius: 520)
        )) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Frei verfügbar im \(Monate.name(heute.monat))")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(Theme.gedaempft)
                    Text(k.frei.euro)
                        .font(.zahl(60))
                        .monospacedDigit()
                        .foregroundStyle(k.frei >= 0 ? Theme.akzentText : Theme.fehler)
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                    Text(k.frei >= 0
                         ? "≈ \((k.frei / tage).euro) pro Tag · nach Fixkosten, Rücklagen und Sparen"
                         : "Du planst mehr aus, als reinkommt.")
                        .font(.system(size: 14))
                        .foregroundStyle(Theme.gedaempft)
                }
                Spacer(minLength: 12)
                Text("\(k.anteil(k.frei).prozent) deines Einkommens")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Theme.akzentText)
                    .padding(.horizontal, 11)
                    .padding(.vertical, 6)
                    .background(Theme.akzent.opacity(0.18), in: Capsule())
            }
            .padding(.bottom, 8)

            FlussBalken(segmente: [
                FlussSegment(id: "fix", titel: "Fixkosten", betrag: k.fixkosten, farbe: Theme.fixkosten),
                FlussSegment(id: "rueck", titel: "Rücklagen", betrag: k.ruecklagen, farbe: Theme.ruecklagen),
                FlussSegment(id: "spar", titel: "Sparen", betrag: k.sparen, farbe: Theme.sparen),
                FlussSegment(id: "frei", titel: "Frei", betrag: max(k.frei, 0), farbe: Theme.akzent),
            ])
            HStack(spacing: 8) {
                Chip(text: "Fixkosten \(k.fixkosten.euro)", farbe: Theme.fixkosten)
                Chip(text: "Rücklagen \(k.ruecklagen.euro)", farbe: Theme.ruecklagen)
                Chip(text: "Sparen \(k.sparen.euro)", farbe: Theme.sparen)
                Chip(text: "Frei \(max(k.frei, 0).euro)", farbe: Theme.akzent)
            }
        }
    }
}

// MARK: - Monatsfortschritt

/// Werte für den laufenden Monat: was planmäßig schon abgebucht ist und was noch kommt.
struct MonatsStand {
    let geplant: Double
    let abgebucht: Double
    var offen: Double { Zahl.cent(geplant - abgebucht) }
    var anteil: Double { geplant > 0 ? abgebucht / geplant : 0 }

    init(store: Store) {
        let h = Monate.heute()
        let buchungen = store.daten.posten.buchungen(jahr: h.jahr, monat: h.monat).filter { !$0.istEinnahme }
        var g = 0.0, a = 0.0
        for b in buchungen {
            g += b.betrag
            let vergangen = (b.tag ?? 99) < h.tag
            if vergangen || store.istBestaetigt(b.posten.id, jahr: h.jahr, monat: h.monat) {
                a += b.betrag
            }
        }
        geplant = Zahl.cent(g)
        abgebucht = Zahl.cent(a)
    }
}

// MARK: - Als Nächstes

private struct NaechsteKarte: View {
    @Environment(Store.self) private var store
    @Binding var auswahl: Bereich

    var body: some View {
        let alle = store.daten.posten.naechsteBuchungen()
        let gezeigt = Array(alle.prefix(4))
        let rest = Array(alle.dropFirst(4).prefix(12))
        Karte {
            HStack {
                Text("Als Nächstes")
                    .font(.system(size: 15, weight: .semibold))
                Spacer()
                Button("Kalender →") { auswahl = .kalender }
                    .buttonStyle(.plain)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Theme.akzentText)
            }
            let stand = MonatsStand(store: store)
            if stand.geplant > 0 {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("Diesen Monat noch \(stand.offen.euro) offen")
                            .font(.system(size: 12, weight: .medium))
                            .monospacedDigit()
                        Spacer()
                        Text("\(stand.abgebucht.euro) abgebucht")
                            .font(.system(size: 12))
                            .monospacedDigit()
                            .foregroundStyle(Theme.gedaempft)
                    }
                    Fortschrittsbalken(anteil: stand.anteil, farbe: Theme.fixkosten)
                }
            }
            if gezeigt.isEmpty {
                LeerHinweis(text: "Keine anstehenden Abbuchungen mit festem Tag.")
            }
            ForEach(gezeigt) { b in
                HStack(spacing: 12) {
                    IconBadge(symbol: b.posten.kategorie.symbol, farbe: b.posten.kategorie.farbe)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(b.posten.name)
                            .font(.system(size: 14, weight: .medium))
                            .lineLimit(1)
                        Text(relativ(b))
                            .font(.system(size: 12))
                            .foregroundStyle(istMorgenOderHeute(b) ? Theme.ruecklagen : Theme.gedaempft)
                    }
                    Spacer()
                    Text(b.betrag.euro)
                        .font(.system(size: 14, weight: .semibold))
                        .monospacedDigit()
                }
                .oeffnetEditor(fuer: b.posten.id)
            }
            if !rest.isEmpty {
                let summe = rest.reduce(0.0) { $0 + $1.betrag }
                HStack(spacing: 12) {
                    Text("+\(rest.count)")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(Theme.gedaempft)
                        .frame(width: 36, height: 36)
                        .background(Theme.flaeche2, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                    Text("Weitere bis \(rest.last?.kurzText ?? "")")
                        .font(.system(size: 13))
                        .foregroundStyle(Theme.gedaempft)
                    Spacer()
                    Text(summe.euro)
                        .font(.system(size: 14, weight: .semibold))
                        .monospacedDigit()
                }
            }
        }
    }

    private func tageBis(_ b: DatierteBuchung) -> Int {
        let start = Monate.kalender.startOfDay(for: Date())
        let ziel = Monate.kalender.startOfDay(for: b.datum)
        return Monate.kalender.dateComponents([.day], from: start, to: ziel).day ?? 0
    }

    private func istMorgenOderHeute(_ b: DatierteBuchung) -> Bool {
        tageBis(b) <= 1
    }

    private func relativ(_ b: DatierteBuchung) -> String {
        switch tageBis(b) {
        case 0: return "heute"
        case 1: return "morgen · \(b.kurzText)"
        default: return b.kurzText
        }
    }
}

// MARK: - Hinweise

private struct HinweisSpalte: View {
    @Environment(Store.self) private var store

    var body: some View {
        let grosse = store.daten.posten.anstehendeJahreszahlungen().max { $0.betrag < $1.betrag }
        VStack(spacing: 12) {
            RuecklagenKarte { NotificationCenter.default.post(name: .monatAbschliessen, object: nil) }
            if let ende = store.daten.posten.naechstesLaufzeitende() {
                Karte(polsterung: 18) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Bald mehr frei")
                            .font(.system(size: 12))
                            .foregroundStyle(Theme.gedaempft)
                        Text("Ab \(Monate.titel(index: ende.abIndex))")
                            .font(.system(size: 15, weight: .semibold))
                        HStack(alignment: .firstTextBaseline) {
                            Text("\(ende.posten.name) endet")
                                .font(.system(size: 12))
                                .foregroundStyle(Theme.gedaempft)
                                .lineLimit(1)
                            Spacer()
                            Text("+\(ende.posten.monatsbetrag.euroGerundet)/Mon.")
                                .font(.zahl(20))
                                .monospacedDigit()
                                .foregroundStyle(Theme.akzentText)
                        }
                        if let sr = ende.posten.schlussrate {
                            Divider().padding(.vertical, 4)
                            if store.spartSchlussrateAn(ende.posten) {
                                Text("Schlussrate \(sr.euroGerundet) im \(Monate.titel(index: ende.abIndex)) – wird angespart.")
                                    .font(.system(size: 12))
                                    .foregroundStyle(Theme.gedaempft)
                            } else {
                                Text("Achtung: Schlussrate \(sr.euroGerundet) im \(Monate.titel(index: ende.abIndex)) ist noch nicht eingeplant.")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(Theme.ruecklagen)
                                HStack {
                                    if let pm = ende.posten.schlussrateProMonat(ab: Monate.aktuellerIndex()) {
                                        Text("Ansparen: \(pm.euro)/Monat")
                                            .font(.system(size: 12))
                                            .monospacedDigit()
                                            .foregroundStyle(Theme.gedaempft)
                                    }
                                    Spacer()
                                    Button("Anschluss") { store.anschlussEinplanen(ende.posten) }
                                        .buttonStyle(.leise)
                                        .help("Schlussrate weiterfinanzieren: Die Rate läuft danach weiter, es wird nichts frei.")
                                    Button("Ansparen") { store.schlussrateAnsparen(ende.posten) }
                                        .buttonStyle(.akzent)
                                }
                            }
                        }
                    }
                }
            }
            if let g = grosse {
                Karte(polsterung: 18) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Nächste große Zahlung")
                            .font(.system(size: 12))
                            .foregroundStyle(Theme.gedaempft)
                        Text(g.posten.name)
                            .font(.system(size: 15, weight: .semibold))
                        HStack(alignment: .firstTextBaseline) {
                            Text(g.datumText)
                                .font(.system(size: 12))
                                .foregroundStyle(Theme.gedaempft)
                            Spacer()
                            Text(g.betrag.euroGerundet)
                                .font(.zahl(20))
                                .monospacedDigit()
                                .foregroundStyle(Theme.ruecklagen)
                        }
                    }
                }
            }
        }
    }
}
