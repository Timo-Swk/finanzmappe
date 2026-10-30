import SwiftUI
import Charts

struct UebersichtView: View {
    @Environment(Store.self) private var store
    @Binding var auswahl: Bereich
    @Binding var monatsabschlussVersatz: Int

    var body: some View {
        let heute = Monate.heute()
        Seite(kopf: Monate.begruessung(), titel: Monate.titel(jahr: heute.jahr, monat: heute.monat)) {
            Button("+ Posten") {
                NotificationCenter.default.post(name: .neuerPosten, object: nil)
            }
            .buttonStyle(.akzent)
            .keyboardShortcut("n", modifiers: .command)
        } inhalt: {
            AbschlussHinweisKarte {
                monatsabschlussVersatz = -1
                auswahl = .monat
            }
            EinrichtungsKarte(auswahl: $auswahl)
            WechselKarte()
            HStack(alignment: .top, spacing: 18) {
                HeroKarte()
                    .frame(maxWidth: .infinity)
                MonatsfortschrittKarte()
                    .frame(width: 300)
            }
            HStack(spacing: 18) {
                let k = store.kennzahlen
                KennzahlKachel(titel: "Einkünfte", wert: k.einnahmen.euro, symbol: "arrow.down", farbe: Theme.einnahmen)
                KennzahlKachel(titel: "Ausgaben", wert: k.ausgaben.euro, symbol: "arrow.up", farbe: Theme.fixkosten)
                KennzahlKachel(titel: "Sparquote", wert: "\(k.sparquote.prozent) · \(k.sparen.euroGerundet)", symbol: "chart.line.uptrend.xyaxis", farbe: Theme.sparen)
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 300), spacing: 18, alignment: .top)], alignment: .leading, spacing: 18) {
                NaechsteKarte(auswahl: $auswahl)
                KategorienKarte()
                HinweisSpalte(auswahl: $auswahl)
            }
        }
    }
}

// MARK: - Monatsabschluss-Hinweis

/// Erinnert am Monatsanfang daran, den Vormonat abzuschließen bzw. den Kontostand nachzutragen.
private struct AbschlussHinweisKarte: View {
    @Environment(Store.self) private var store
    @AppStorage("autoAbschlussTage") private var autoAbschlussTage = 5
    @AppStorage("ausgeblendeterAbschlussHinweis") private var ausgeblendet = ""
    let oeffnen: () -> Void

    var body: some View {
        if let hinweis = store.abschlussHinweis(nachTagen: autoAbschlussTage) {
            switch hinweis {
            case .offen(let e, let rest):
                karte(symbol: "calendar.badge.exclamationmark",
                      titel: "\(Monate.name(e.monat)) ist noch nicht abgeschlossen",
                      text: offenText(rest),
                      knopf: "Jetzt abschließen",
                      id: nil)
            case .automatisch(let e):
                if ausgeblendet != e.id {
                    karte(symbol: "checkmark.seal",
                          titel: "\(Monate.name(e.monat)) wurde automatisch abgeschlossen",
                          text: "Trag noch deine Kontostände vom Monatsende nach, damit Verlauf und Rücklagen-Check stimmen.",
                          knopf: "Stände nachtragen",
                          id: e.id)
                }
            }
        }
    }

    private func offenText(_ rest: Int?) -> String {
        let basis = "Trag deine Kontostände vom Monatsende ein."
        guard let rest else { return basis }
        if rest <= 0 { return basis + " Sonst schließt die App den Monat heute automatisch ab." }
        if rest == 1 { return basis + " Sonst schließt die App ihn morgen automatisch ab." }
        return basis + " Sonst schließt die App ihn in \(rest) Tagen automatisch ab."
    }

    private func karte(symbol: String, titel: String, text: String, knopf: String, id: String?) -> some View {
        HStack(alignment: .center, spacing: 16) {
            IconBadge(symbol: symbol, farbe: Theme.ruecklagen, groesse: 44)
            VStack(alignment: .leading, spacing: 3) {
                Text(titel)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Theme.text)
                Text(text)
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.gedaempft)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 12)
            Button(knopf, action: oeffnen)
                .buttonStyle(.akzent)
            if let id {
                Button {
                    ausgeblendet = id
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(Theme.gedaempft)
                        .frame(width: 28, height: 28)
                        .background(Theme.flaeche2, in: Circle())
                }
                .buttonStyle(.plain)
                .help("Hinweis ausblenden")
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.ruecklagen.opacity(0.10), in: RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: Theme.radius, style: .continuous)
            .strokeBorder(Theme.ruecklagen.opacity(0.3), lineWidth: 1))
    }
}

// MARK: - Einrichtungs-Checkliste

/// Offene Punkte, damit alle Berechnungen stimmen. Verschwindet, sobald alles erledigt ist.
private struct EinrichtungsKarte: View {
    @Environment(Store.self) private var store
    @Binding var auswahl: Bereich
    @AppStorage("ruecklagenkontoAn") private var ruecklagenkontoAn = true
    @AppStorage("ruecklagenkontoName") private var kontoName = "Tagesgeld"
    @AppStorage("einrichtungUebersprungen") private var uebersprungenText = ""

    private var uebersprungen: Set<String> {
        Set(uebersprungenText.split(separator: ",").map(String.init))
    }

    var body: some View {
        let punkte = store.einrichtungsPunkte(ruecklagenkontoAn: ruecklagenkontoAn, kontoName: kontoName,
                                              uebersprungen: uebersprungen)
        if !punkte.isEmpty {
            Karte(polsterung: 20) {
                HStack {
                    Image(systemName: "checklist")
                        .foregroundStyle(Theme.akzentText)
                    Text(punkte.count == 1 ? "Noch 1 Punkt, damit alles stimmt" : "Noch \(punkte.count) Punkte, damit alles stimmt")
                        .font(.system(size: 15, weight: .semibold))
                    Spacer()
                }
                VStack(spacing: 8) {
                    ForEach(punkte) { punkt in
                        HStack(spacing: 14) {
                            Circle()
                                .strokeBorder(Theme.leise, lineWidth: 1.5)
                                .frame(width: 18, height: 18)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(punkt.titel)
                                    .font(.system(size: 14, weight: .medium))
                                Text(punkt.text)
                                    .font(.system(size: 12))
                                    .foregroundStyle(Theme.gedaempft)
                            }
                            Spacer(minLength: 12)
                            if punkt.ueberspringbar {
                                Button("Überspringen") {
                                    uebersprungenText = (Array(uebersprungen) + [punkt.id]).joined(separator: ",")
                                }
                                .buttonStyle(.plain)
                                .font(.system(size: 12))
                                .foregroundStyle(Theme.gedaempft)
                            }
                            Button(punkt.knopf) { ausfuehren(punkt.aktion) }
                                .buttonStyle(.akzent)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .background(Theme.flaeche2.opacity(0.6), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                    }
                }
            }
        }
    }

    private func ausfuehren(_ aktion: EinrichtungsPunkt.Aktion) {
        switch aktion {
        case .posten(let id):
            NotificationCenter.default.post(name: .bearbeitePosten, object: id)
        case .bereich(let b):
            auswahl = b
        }
    }
}

// MARK: - Wechsel-Wecker

/// Erinnert an einen Anbietervergleich bei Strom, Internet, Handy und Versicherungen.
private struct WechselKarte: View {
    @Environment(Store.self) private var store
    @AppStorage("einrichtungUebersprungen") private var uebersprungenText = ""

    var body: some View {
        let kandidaten = store.wechselKandidaten(uebersprungen: Set(uebersprungenText.split(separator: ",").map(String.init)))
        if !kandidaten.isEmpty {
            Karte(polsterung: 20) {
                HStack(spacing: 10) {
                    IconBadge(symbol: "arrow.left.arrow.right", farbe: Theme.einnahmen, groesse: 32)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Wechsel-Check: Vergleichen lohnt sich")
                            .font(.system(size: 15, weight: .semibold))
                        Text("Bei Strom, Internet, Handy und Versicherungen zahlen Bestandskunden oft deutlich mehr als Neukunden.")
                            .font(.system(size: 12))
                            .foregroundStyle(Theme.gedaempft)
                    }
                    Spacer()
                }
                VStack(spacing: 8) {
                    ForEach(kandidaten) { k in
                        HStack(spacing: 14) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("\(k.posten.name) · \(k.posten.betrag.euro) \(k.posten.rhythmus.kurz)")
                                    .font(.system(size: 14, weight: .medium))
                                Text(k.grund)
                                    .font(.system(size: 12))
                                    .foregroundStyle(Theme.gedaempft)
                            }
                            Spacer(minLength: 12)
                            Button("Nicht erinnern") { store.wechselWeckerAus(k.posten) }
                                .buttonStyle(.plain)
                                .font(.system(size: 12))
                                .foregroundStyle(Theme.gedaempft)
                            Button("Verglichen ✓") { store.alsVerglichenMarkieren(k.posten) }
                                .buttonStyle(.akzent)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .background(Theme.flaeche2.opacity(0.6), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                    }
                }
                Text("„Verglichen“ heißt: geprüft, ob es günstiger geht – egal ob du gewechselt hast. Die App erinnert dich dann in einem Jahr bzw. vor der nächsten Verlängerung wieder. Hast du gewechselt, pass den Betrag im Posten an.")
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.leise)
            }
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

private struct MonatsfortschrittKarte: View {
    @Environment(Store.self) private var store

    var body: some View {
        let stand = MonatsStand(store: store)
        let rest = Monate.resttage()
        Karte(polsterung: 24) {
            HStack {
                Text("Monatsfortschritt")
                    .font(.system(size: 15, weight: .semibold))
                Spacer()
                Text(rest == 0 ? "letzter Tag" : (rest == 1 ? "noch 1 Tag" : "noch \(rest) Tage"))
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.gedaempft)
            }
            ZStack {
                Fortschrittsring(anteil: stand.anteil, farbe: Theme.fixkosten, linie: 13)
                VStack(spacing: 0) {
                    Text(stand.anteil.prozentGerundet)
                        .font(.zahl(30))
                        .monospacedDigit()
                    Text("abgebucht")
                        .font(.system(size: 11))
                        .foregroundStyle(Theme.gedaempft)
                }
            }
            .frame(width: 140, height: 140)
            .frame(maxWidth: .infinity)
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Abgebucht").font(.system(size: 12)).foregroundStyle(Theme.gedaempft)
                    Text(stand.abgebucht.euro).font(.system(size: 15, weight: .semibold)).monospacedDigit()
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text("Noch offen").font(.system(size: 12)).foregroundStyle(Theme.gedaempft)
                    Text(stand.offen.euro).font(.system(size: 15, weight: .semibold)).monospacedDigit()
                        .foregroundStyle(Theme.ruecklagen)
                }
            }
        }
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

// MARK: - Kategorien

private struct KategorienKarte: View {
    @Environment(Store.self) private var store

    var body: some View {
        let summen = store.daten.posten.summenNachKategorie(art: .ausgabe)
        let gesamt = summen.reduce(0.0) { $0 + $1.betrag }
        Karte(titel: "Ausgaben nach Kategorie") {
            if summen.isEmpty {
                LeerHinweis(text: "Noch keine Ausgaben erfasst.")
            } else {
                HStack(alignment: .center, spacing: 20) {
                    ZStack {
                        Chart(summen) { e in
                            SectorMark(angle: .value("Betrag", e.betrag),
                                       innerRadius: .ratio(0.66),
                                       angularInset: 1.5)
                                .cornerRadius(3)
                                .foregroundStyle(e.kategorie.farbe)
                        }
                        VStack(spacing: 0) {
                            Text(gesamt.euroGerundet)
                                .font(.zahl(17))
                                .monospacedDigit()
                            Text("pro Monat")
                                .font(.system(size: 10))
                                .foregroundStyle(Theme.gedaempft)
                        }
                    }
                    .frame(width: 128, height: 128)
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(summen.prefix(6)) { e in
                            HStack(spacing: 8) {
                                RoundedRectangle(cornerRadius: 3)
                                    .fill(e.kategorie.farbe)
                                    .frame(width: 8, height: 8)
                                Text(e.kategorie.kurzTitel)
                                    .lineLimit(1)
                                Spacer(minLength: 6)
                                Text(e.betrag.euroGerundet)
                                    .monospacedDigit()
                                    .foregroundStyle(Theme.gedaempft)
                            }
                            .font(.system(size: 13))
                        }
                    }
                }
            }
        }
    }
}

// MARK: - Hinweise

private struct HinweisSpalte: View {
    @Environment(Store.self) private var store
    @Binding var auswahl: Bereich

    var body: some View {
        let grosse = store.daten.posten.anstehendeJahreszahlungen().max { $0.betrag < $1.betrag }
        VStack(spacing: 12) {
            RuecklagenKarte { auswahl = .monat }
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
