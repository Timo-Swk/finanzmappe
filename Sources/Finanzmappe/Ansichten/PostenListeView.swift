import SwiftUI

struct PostenListeView: View {
    @Environment(Store.self) private var store
    let art: PostenArt
    @State private var blatt: ListenBlatt?

    private enum ListenBlatt: Identifiable {
        case bearbeiten(Posten)
        case betrag(Posten)
        var id: String {
            switch self {
            case .bearbeiten(let p): return "b-\(p.id)"
            case .betrag(let p): return "a-\(p.id)"
            }
        }
    }

    private struct Gruppe: Identifiable {
        var id: Kategorie { kategorie }
        let kategorie: Kategorie
        let posten: [Posten]
        var summe: Double {
            let h = Monate.heute()
            return posten.filter { $0.zaehlt(jahr: h.jahr, monat: h.monat) }.reduce(0.0) { $0 + $1.monatsbetrag }
        }
    }

    private var gruppen: [Gruppe] {
        let nachKategorie = Dictionary(grouping: store.posten(art: art), by: { $0.kategorie })
        return Kategorie.allCases.compactMap { k in
            guard let p = nachKategorie[k] else { return nil }
            // Laufende Posten zuerst, erledigte/beendete ans Ende.
            return Gruppe(kategorie: k, posten: p.sorted {
                if $0.istAbgelaufenHeute != $1.istAbgelaufenHeute { return !$0.istAbgelaufenHeute }
                return $0.monatsbetrag > $1.monatsbetrag
            })
        }
    }

    var body: some View {
        let k = store.kennzahlen
        Seite(kopf: "Posten", titel: art.titel) {
            Button("+ Posten") {
                blatt = .bearbeiten(Posten.neu(art: art))
            }
            .buttonStyle(.akzent)
        } inhalt: {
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

            if gruppen.isEmpty {
                Karte {
                    LeerHinweis(text: "Noch keine \(art.titel). Lege mit „+ Posten“ oder ⌘N den ersten an.")
                }
            }

            ForEach(gruppen) { g in
                Karte(polsterung: 18) {
                    HStack(spacing: 10) {
                        IconBadge(symbol: g.kategorie.symbol, farbe: g.kategorie.farbe, groesse: 30)
                        Text(g.kategorie.titel)
                            .font(.system(size: 15, weight: .semibold))
                        Spacer()
                        Text("\(g.summe.euro) pro Monat")
                            .font(.system(size: 13))
                            .monospacedDigit()
                            .foregroundStyle(Theme.gedaempft)
                    }
                    .padding(.horizontal, 4)
                    VStack(spacing: 6) {
                        ForEach(g.posten) { p in
                            zeile(p)
                        }
                    }
                }
            }

            if art == .ausgabe {
                Text("Jährliche und vierteljährliche Zahlungen gibst du mit ihrem echten Betrag ein – die App rechnet sie auf den Monat um.")
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.leise)
            }
        }
        .sheet(item: $blatt) { b in
            switch b {
            case .bearbeiten(let p):
                PostenEditor(posten: p, istNeu: !store.enthaelt(p.id))
            case .betrag(let p):
                BetragsaenderungView(posten: p)
            }
        }
    }

    private func zeile(_ p: Posten) -> some View {
        Button {
            blatt = .bearbeiten(p)
        } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(p.name)
                        .font(.system(size: 14, weight: .medium))
                        .strikethrough(!p.aktiv)
                    Text(p.faelligkeitText)
                        .font(.system(size: 12))
                        .foregroundStyle(p.fehltMonat ? Theme.ruecklagen : Theme.leise)
                    if !p.notiz.isEmpty {
                        Text(p.notiz)
                            .font(.system(size: 12))
                            .foregroundStyle(Theme.leise)
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: 8)
                VStack(alignment: .trailing, spacing: 2) {
                    Text(p.monatsbetrag.euro)
                        .font(.system(size: 14, weight: .semibold))
                        .monospacedDigit()
                    if p.rhythmus != .monatlich {
                        Text("\(p.betrag.euro) \(p.rhythmus.kurz)")
                            .font(.system(size: 12))
                            .monospacedDigit()
                            .foregroundStyle(Theme.leise)
                    }
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(Theme.flaeche2.opacity(0.6), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
            .opacity(p.aktiv && !p.istAbgelaufenHeute ? 1 : 0.55)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button("Bearbeiten") { blatt = .bearbeiten(p) }
            if !p.istEinmalig && !p.istAbgelaufenHeute {
                Button("Neuer Betrag ab …") { blatt = .betrag(p) }
            }
            Button("Duplizieren") { store.dupliziere(p) }
            Divider()
            Button("Löschen", role: .destructive) { store.loesche(p) }
        }
    }
}
