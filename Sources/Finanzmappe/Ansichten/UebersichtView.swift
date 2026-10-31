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
            .help("Neuer Posten (⌘N)")
        } inhalt: {
            GeradeWichtigKarte(auswahl: $auswahl)
            HeroKarte(auswahl: $auswahl)
            NaechsteKarte(auswahl: $auswahl)
        }
    }
}

// MARK: - Gerade wichtig

/// Alle Hinweise an einer Stelle, nach Dringlichkeit sortiert – höchstens drei sichtbar.
/// Verschwindet ganz, wenn nichts ansteht. Die Hinweise selbst rechnet `GeradeWichtig`.
private struct GeradeWichtigKarte: View {
    @Binding var auswahl: Bereich
    private var wichtig = GeradeWichtig()
    @State private var alleZeigen = false
    @State private var zeigeAboCheck = false
    @State private var zeigeRest = false

    init(auswahl: Binding<Bereich>) {
        _auswahl = auswahl
    }

    var body: some View {
        let liste = wichtig.hinweise(gehe: gehe)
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
            .sheet(isPresented: $zeigeRest) {
                RestVorGehaltBlatt()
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

    private func gehe(_ ziel: HinweisZiel) {
        switch ziel {
        case .bereich(let b):
            auswahl = b
        case .posten(let id):
            NotificationCenter.default.post(name: .bearbeitePosten, object: id)
        case .postenListe(let art):
            UserDefaults.standard.set(art.rawValue, forKey: "postenReiter")
            auswahl = .posten
        case .abschluss(let schluessel):
            NotificationCenter.default.post(name: .monatAbschliessen, object: schluessel)
        case .aboCheck:
            zeigeAboCheck = true
        case .restVorGehalt:
            zeigeRest = true
        }
    }
}

// MARK: - Hero

private struct HeroKarte: View {
    @Environment(Store.self) private var store
    @Binding var auswahl: Bereich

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
            AusblickZeilen(auswahl: $auswahl)
        }
    }
}

// MARK: - Ausblick

/// Ruhige Zeilen unter dem Hero: was in den nächsten Monaten kommt. Wo etwas zu tun ist, steht der Hinweis
/// in „Gerade wichtig“ – hier nicht noch einmal (nur, wenn er dort mit „Nein danke“ ausgeblendet wurde).
private struct AusblickZeilen: View {
    @Environment(Store.self) private var store
    @Binding var auswahl: Bereich
    @AppStorage("ruecklagenkontoAn") private var ruecklagenkontoAn = true
    @AppStorage("ruecklagenkontoName") private var kontoName = "Tagesgeld"
    @AppStorage("einrichtungUebersprungen") private var uebersprungenText = ""

    var body: some View {
        let jetzt = Monate.aktuellerIndex()
        let prognose = ruecklagenkontoAn ? store.ruecklagenPrognose() : nil
        let minus = prognose?.monate.first(where: { $0.stand < 0 && $0.index >= jetzt })
        // Die Warnung steht schon in „Gerade wichtig“ (als Vorschlag oder Hinweis) – außer nach „Nein danke“.
        let obenSichtbar = minus.map { e in
            !uebersprungenText.split(separator: ",").contains { $0 == "vorschlag-ruecklage-\(Monate.schluessel(index: e.index))" }
        } ?? false
        let ende = store.daten.posten.naechstesLaufzeitende()
        let grosse = store.daten.posten.anstehendeJahreszahlungen().max { $0.betrag < $1.betrag }
        if (prognose != nil && !obenSichtbar) || ende != nil || grosse != nil {
            VStack(alignment: .leading, spacing: 8) {
                Divider()
                    .padding(.vertical, 4)
                if let p = prognose, !obenSichtbar {
                    if let e = minus {
                        zeile(symbol: "exclamationmark.triangle.fill", farbe: Theme.ruecklagen,
                              text: "\(kontoName) reicht im \(Monate.titel(index: e.index)) nicht",
                              wert: "\((-e.stand).euroGerundet) fehlen",
                              hilfe: "Gerechnet ab deinem letzten \(kontoName)-Stand mit allen Rücklagen und Jahreszahlungen.") {
                            auswahl = .kalender
                        }
                    } else {
                        zeile(symbol: "checkmark.circle.fill", farbe: Theme.akzentText,
                              text: "\(kontoName) reicht für alle Jahreszahlungen",
                              wert: p.stand(amEndeVon: jetzt).map { "Ende \(Monate.name(Monate.heute().monat)) ≈ \($0.euroGerundet)" },
                              hilfe: "Gerechnet ab deinem letzten \(kontoName)-Stand mit allen Rücklagen und Jahreszahlungen.") {
                            auswahl = .kalender
                        }
                    }
                }
                if let ende {
                    zeile(symbol: "arrow.up.forward.circle", farbe: Theme.akzentText,
                          text: "Ab \(Monate.titel(index: ende.abIndex)) mehr frei · \(ende.posten.anzeigeName) endet",
                          wert: "+\(ende.posten.monatsbetrag.euroGerundet)/Mon.",
                          hilfe: "Zum Bearbeiten klicken") {
                        NotificationCenter.default.post(name: .bearbeitePosten, object: ende.posten.id)
                    }
                }
                if let g = grosse {
                    zeile(symbol: "calendar", farbe: Theme.ruecklagen,
                          text: "Größte Jahreszahlung · \(g.posten.anzeigeName) am \(g.datumText)",
                          wert: g.betrag.euroGerundet,
                          hilfe: "Die größte Zahlung der nächsten 12 Monate – kommt aus deinen Rücklagen.") {
                        NotificationCenter.default.post(name: .bearbeitePosten, object: g.posten.id)
                    }
                }
            }
        }
    }

    private func zeile(symbol: String, farbe: Color, text: String, wert: String?, hilfe: String,
                       aktion: @escaping () -> Void) -> some View {
        Button(action: aktion) {
            HStack(spacing: 10) {
                Image(systemName: symbol)
                    .font(.system(size: 12))
                    .foregroundStyle(farbe)
                    .frame(width: 16)
                Text(text)
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.gedaempft)
                    .lineLimit(1)
                Spacer(minLength: 12)
                if let wert {
                    Text(wert)
                        .font(.system(size: 13, weight: .medium))
                        .monospacedDigit()
                        .foregroundStyle(Theme.text)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(hilfe)
    }
}

// MARK: - Monatsfortschritt

/// Werte für den laufenden Monat: was planmäßig schon abgebucht ist (Tag vorbei) und was noch kommt.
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
            if (b.tag ?? 99) < h.tag { a += b.betrag }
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
                Button("Fälligkeiten →") { auswahl = .kalender }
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
                        Text(b.posten.anzeigeName)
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
