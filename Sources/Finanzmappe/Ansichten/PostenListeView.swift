import SwiftUI
import Charts

/// Alle Posten in einem Bereich – Einnahmen, Ausgaben und Sparen als Reiter.
struct PostenListeView: View {
    @Environment(Store.self) private var store
    @AppStorage("postenReiter") private var art: PostenArt = .ausgabe
    /// Nur für „Neuer Betrag ab …“; Bearbeiten und Anlegen laufen über den gemeinsamen Editor im Hauptfenster.
    @State private var betragAendern: Posten?
    @State private var zeigeBeendet = false

    private struct Gruppe: Identifiable {
        var id: Kategorie { kategorie }
        let kategorie: Kategorie
        let posten: [Posten]
        var summe: Double {
            let h = Monate.heute()
            return posten.filter { $0.zaehlt(jahr: h.jahr, monat: h.monat) }.reduce(0.0) { $0 + $1.monatsbetrag }
        }
    }

    /// Laufende Posten nach Kategorie; Beendetes (abbezahlt, erledigt, alter Betrag) steht gesammelt unten.
    private var gruppen: [Gruppe] {
        let laufend = store.posten(art: art).filter { !$0.istAbgelaufenHeute }
        let nachKategorie = Dictionary(grouping: laufend, by: { $0.kategorie })
        return Kategorie.allCases.compactMap { k in
            guard let p = nachKategorie[k] else { return nil }
            return Gruppe(kategorie: k, posten: p.sorted { $0.monatsbetrag > $1.monatsbetrag })
        }
    }

    private var beendet: [Posten] {
        store.posten(art: art).filter(\.istAbgelaufenHeute).sorted { $0.name < $1.name }
    }

    var body: some View {
        let k = store.kennzahlen
        Seite(kopf: "Plan", titel: art.titel) {
            Picker("Art", selection: $art) {
                ForEach(PostenArt.allCases) { a in
                    Text("\(a.titel) · \(store.posten(art: a).filter { !$0.istAbgelaufenHeute }.count)").tag(a)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(maxWidth: 460)

            HStack(spacing: 18) {
                switch art {
                case .ausgabe:
                    KennzahlKachel(titel: "Fixkosten pro Monat", wert: k.fixkosten.euro, symbol: "repeat", farbe: Theme.fixkosten)
                    KennzahlKachel(titel: "Rücklage für Jahreszahlungen", wert: k.ruecklagen.euro, symbol: "calendar.badge.clock", farbe: Theme.ruecklagen)
                    KennzahlKachel(titel: "Gesamt pro Jahr", wert: (k.ausgaben * 12).euroGerundet, symbol: "sum", farbe: Theme.neutral)
                case .einnahme:
                    KennzahlKachel(titel: "Pro Monat", wert: k.einnahmen.euro, symbol: "arrow.down", farbe: Theme.einnahmen)
                    KennzahlKachel(titel: "Pro Jahr", wert: (k.einnahmen * 12).euroGerundet, symbol: "sum", farbe: Theme.neutral)
                case .sparen:
                    KennzahlKachel(titel: "Pro Monat", wert: k.sparen.euro, symbol: "banknote", farbe: Theme.sparen)
                    KennzahlKachel(titel: "Sparquote", wert: k.sparquote.prozent, symbol: "percent", farbe: Theme.sparen)
                    KennzahlKachel(titel: "Pro Jahr", wert: (k.sparen * 12).euroGerundet, symbol: "sum", farbe: Theme.neutral)
                }
            }

            if art == .ausgabe {
                KategorienKarte()
            }

            if gruppen.isEmpty {
                Karte {
                    LeerHinweis(text: "Noch keine \(art.titel). Lege mit „+“ oben oder ⌘N den ersten an.")
                }
            }

            ForEach(gruppen) { g in
                ListenAbschnitt(elemente: g.posten) {
                    HStack(spacing: 8) {
                        IconBadge(symbol: g.kategorie.symbol, farbe: g.kategorie.farbe, groesse: 20)
                        Text(g.kategorie.titel)
                            .font(.headline)
                        Spacer()
                        Text("\(g.summe.euro) pro Monat")
                            .font(.callout)
                            .monospacedDigit()
                            .foregroundStyle(Theme.gedaempft)
                    }
                } zeile: { p in
                    zeile(p)
                }
            }

            if !beendet.isEmpty {
                Button {
                    withAnimation(.easeOut(duration: 0.2)) { zeigeBeendet.toggle() }
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: zeigeBeendet ? "chevron.down" : "chevron.right")
                            .font(.subheadline.weight(.bold))
                        Text("Beendet · \(beendet.count)")
                            .font(.body.weight(.semibold))
                        Text("abbezahlt, erledigt oder durch neuen Betrag ersetzt")
                            .font(.callout)
                            .foregroundStyle(Theme.leise)
                    }
                    .foregroundStyle(Theme.gedaempft)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                if zeigeBeendet {
                    ListenAbschnitt(elemente: beendet) {
                        EmptyView()
                    } zeile: { p in
                        zeile(p)
                    }
                }
            }

            if art == .ausgabe {
                // Unter der Liste, damit die Posten oben bleiben (seit v4.1 hier statt auf „Heute“).
                Jahresvorschau()
                Text("Jährliche und vierteljährliche Zahlungen gibst du mit ihrem echten Betrag ein – die App rechnet sie auf den Monat um.")
                    .font(.callout)
                    .foregroundStyle(Theme.leise)
            }
        }
        .sheet(item: $betragAendern) { p in
            BetragsaenderungView(posten: p)
        }
    }

    private func zeile(_ p: Posten) -> some View {
        Button {
            NotificationCenter.default.post(name: .bearbeitePosten, object: p.id)
        } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(p.anzeigeName)
                        .font(.body.weight(.medium))
                        .strikethrough(!p.aktiv)
                    Text(p.faelligkeitText)
                        .font(.callout)
                        .foregroundStyle(p.fehltMonat ? Theme.ruecklagen : Theme.leise)
                    if !p.notiz.isEmpty {
                        Text(p.notiz)
                            .font(.callout)
                            .foregroundStyle(Theme.leise)
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: 8)
                VStack(alignment: .trailing, spacing: 2) {
                    Text(p.monatsbetrag.euro)
                        .font(.body.weight(.semibold))
                        .monospacedDigit()
                    if p.rhythmus != .monatlich {
                        Text("\(p.betrag.euro) \(p.rhythmus.kurz)")
                            .font(.callout)
                            .monospacedDigit()
                            .foregroundStyle(Theme.leise)
                    }
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .opacity(p.aktiv && !p.istAbgelaufenHeute ? 1 : 0.55)
            .contentShape(Rectangle())
            .hoverHervorhebung()
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button("Bearbeiten …") { NotificationCenter.default.post(name: .bearbeitePosten, object: p.id) }
            if !p.istEinmalig && !p.istAbgelaufenHeute {
                Button("Neuer Betrag ab …") { betragAendern = p }
            }
            Button("Duplizieren") { store.dupliziere(p) }
            Divider()
            Button("Löschen", role: .destructive) { store.loesche(p) }
        }
    }
}

// MARK: - Kategorien

struct KategorienKarte: View {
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
                                .font(.caption)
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
                            .font(.body)
                        }
                    }
                }
            }
        }
    }
}

