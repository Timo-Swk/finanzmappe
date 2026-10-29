import SwiftUI
import AppKit

/// Kleines Fenster, das sich über das Symbol in der Menüleiste öffnet.
struct MenueleistenView: View {
    @Environment(Store.self) private var store
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        let k = store.kennzahlen
        let stand = MonatsStand(store: store)
        let heute = Monate.heute()
        let naechste = store.daten.posten.naechsteBuchungen()
        let morgen = naechste.filter { tageBis($0.datum) == 1 }

        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Finanzmappe · \(Monate.name(heute.monat))")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Theme.gedaempft)
                Spacer()
                Text(Monate.resttage() == 1 ? "noch 1 Tag" : "noch \(Monate.resttage()) Tage")
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.leise)
            }

            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Frei verfügbar")
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.gedaempft)
                    Text(k.frei.euro)
                        .font(.zahl(32))
                        .monospacedDigit()
                        .foregroundStyle(k.frei >= 0 ? Theme.akzentText : Theme.fehler)
                    Text("≈ \((k.frei / Double(Monate.anzahlTage(jahr: heute.jahr, monat: heute.monat))).euro) pro Tag")
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.gedaempft)
                }
                Spacer()
                ZStack {
                    Fortschrittsring(anteil: stand.anteil, farbe: Theme.fixkosten, linie: 8)
                    Text(stand.anteil.prozentGerundet)
                        .font(.system(size: 13, weight: .bold))
                        .monospacedDigit()
                }
                .frame(width: 64, height: 64)
            }

            Divider()

            VStack(alignment: .leading, spacing: 9) {
                Text("ALS NÄCHSTES")
                    .font(.system(size: 11, weight: .semibold))
                    .tracking(0.6)
                    .foregroundStyle(Theme.leise)
                if naechste.isEmpty {
                    LeerHinweis(text: "Keine anstehenden Abbuchungen.")
                }
                ForEach(Array(naechste.prefix(3))) { b in
                    HStack(spacing: 10) {
                        Text(wann(b.datum))
                            .font(.system(size: 12, weight: tageBis(b.datum) <= 1 ? .semibold : .regular))
                            .foregroundStyle(tageBis(b.datum) <= 1 ? Theme.ruecklagen : Theme.gedaempft)
                            .frame(width: 58, alignment: .leading)
                        Text(b.posten.name)
                            .font(.system(size: 13))
                            .lineLimit(1)
                        Spacer()
                        Text(b.betrag.euro)
                            .font(.system(size: 13, weight: .semibold))
                            .monospacedDigit()
                    }
                }
            }

            if !morgen.isEmpty {
                let summe = morgen.reduce(0.0) { $0 + $1.betrag }
                Text("Morgen werden \(summe.euro) abgebucht.")
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.akzentText)
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Theme.akzent.opacity(0.12), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }

            HStack(spacing: 8) {
                Button {
                    oeffnen()
                } label: {
                    Text("App öffnen").frame(maxWidth: .infinity)
                }
                .buttonStyle(.akzent)
                Button {
                    oeffnen()
                    NotificationCenter.default.post(name: .neuerPosten, object: nil)
                } label: {
                    Text("+ Posten").frame(maxWidth: .infinity)
                }
                .buttonStyle(.leise)
            }
        }
        .padding(18)
        .frame(width: 340)
    }

    private func oeffnen() {
        openWindow(id: "haupt")
        NSApp.activate(ignoringOtherApps: true)
    }

    private func tageBis(_ datum: Date) -> Int {
        let start = Monate.kalender.startOfDay(for: Date())
        let ziel = Monate.kalender.startOfDay(for: datum)
        return Monate.kalender.dateComponents([.day], from: start, to: ziel).day ?? 0
    }

    private func wann(_ datum: Date) -> String {
        switch tageBis(datum) {
        case 0: return "heute"
        case 1: return "morgen"
        default: return datum.formatted(.dateTime.day().month(.abbreviated).locale(Monate.deutsch))
        }
    }
}
