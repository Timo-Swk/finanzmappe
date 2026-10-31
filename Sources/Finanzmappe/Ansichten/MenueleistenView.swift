import SwiftUI
import AppKit

/// Kleines Fenster, das sich über das Symbol in der Menüleiste öffnet.
struct MenueleistenView: View {
    @Environment(Store.self) private var store
    @Environment(\.openWindow) private var openWindow
    private let autoAbschlussTage = Store.autoAbschlussTage
    @AppStorage("ruecklagenkontoAn") private var ruecklagenkontoAn = true
    @AppStorage("ruecklagenkontoName") private var kontoName = "Tagesgeld"
    /// Wie in der Übersicht: „Ausblenden“ beim automatischen Abschluss gilt auch hier.
    @AppStorage("ausgeblendeterAbschlussHinweis") private var abschlussAusgeblendet = ""
    @State private var giroText = ""
    @State private var tagesgeldText = ""
    @State private var schnellText = ""
    @State private var angelegt: String?

    /// Monat, der gerade abgeschlossen werden sollte: offener/unvollständiger Vormonat
    /// oder – am letzten Tag – der laufende Monat.
    private var abschlussZiel: MonatsEintrag? {
        if let h = store.abschlussHinweis(nachTagen: autoAbschlussTage) {
            switch h {
            case .offen(let e, _): return e
            case .automatisch(let e): return abschlussAusgeblendet == e.id ? nil : e
            }
        }
        let heute = Monate.heute()
        if Monate.resttage() == 0 {
            let e = store.eintrag(jahr: heute.jahr, monat: heute.monat)
            if e?.abgeschlossen != true {
                return e ?? MonatsEintrag(id: Monate.schluessel(jahr: heute.jahr, monat: heute.monat))
            }
        }
        return nil
    }

    var body: some View {
        let k = store.kennzahlen
        let heute = Monate.heute()
        let naechste = store.daten.posten.naechsteBuchungen()
        let ziel = abschlussZiel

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

            if let ziel {
                abschlussBereich(ziel)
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
                        Text(b.posten.anzeigeName)
                            .font(.system(size: 13))
                            .lineLimit(1)
                        Spacer()
                        Text(b.betrag.euro)
                            .font(.system(size: 13, weight: .semibold))
                            .monospacedDigit()
                    }
                    .contentShape(Rectangle())
                    .onTapGesture {
                        oeffnen()
                        NotificationCenter.default.post(name: .bearbeitePosten, object: b.posten.id)
                    }
                }
            }

            // Steht ein Abschluss an, bekommt der den Cursor – sonst die Schnelleingabe.
            SchnelleingabeFeld(text: $schnellText, kompakt: true, autofokus: ziel == nil, fertig: { p in
                store.legeAn(p)
                angelegt = "„\(p.anzeigeName)“ angelegt"
            }, unvollstaendig: { p in
                oeffnen()
                NotificationCenter.default.post(name: .neuerPosten, object: p)
            })

            if let a = angelegt {
                HStack {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(Theme.akzentText)
                    Text(a)
                        .font(.system(size: 12))
                        .lineLimit(1)
                    Spacer()
                    Button("Rückgängig") {
                        store.rueckgaengig()
                        angelegt = nil
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Theme.akzentText)
                }
                .task(id: a) {
                    try? await Task.sleep(for: .seconds(6))
                    if angelegt == a { angelegt = nil }
                }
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

    // MARK: Monatsabschluss in 20 Sekunden

    private func abschlussBereich(_ e: MonatsEintrag) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("\(Monate.name(e.monat)) abschließen")
                .font(.system(size: 13, weight: .semibold))
            feld("Girokonto", text: $giroText)
            if ruecklagenkontoAn {
                feld(kontoName, text: $tagesgeldText)
                // Plan-Wert nur anbieten, nicht vorausfüllen – sonst prüft der Rücklagen-Check sich selbst.
                if tagesgeldText.isEmpty, let erwartet = store.erwartetesTagesgeld(jahr: e.jahr, monat: e.monat) {
                    HStack(spacing: 6) {
                        Spacer().frame(width: 80)
                        Text("Erwartet \(erwartet.euro)")
                            .monospacedDigit()
                            .foregroundStyle(Theme.gedaempft)
                        Button("Übernehmen") { tagesgeldText = Zahl.text(erwartet) }
                            .buttonStyle(.plain)
                            .fontWeight(.semibold)
                            .foregroundStyle(Theme.akzentText)
                    }
                    .font(.system(size: 11))
                }
            }
            Button {
                abschliessen(e)
            } label: {
                Text("Abschließen").frame(maxWidth: .infinity)
            }
            .buttonStyle(.akzent)
            .disabled(Zahl.wert(giroText) == nil && Zahl.wert(tagesgeldText) == nil)
        }
        .padding(12)
        .background(Theme.ruecklagen.opacity(0.10), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .task(id: e.id) {
            giroText = e.kontostand.map { Zahl.text($0) } ?? ""
            tagesgeldText = e.tagesgeld.map { Zahl.text($0) } ?? ""
        }
    }

    private func feld(_ titel: String, text: Binding<String>) -> some View {
        HStack {
            Text(titel)
                .font(.system(size: 12))
                .foregroundStyle(Theme.gedaempft)
                .frame(width: 80, alignment: .leading)
            TextField("Stand am Monatsende", text: text)
                .textFieldStyle(.roundedBorder)
                .font(.system(size: 13))
                .onSubmit {
                    if let ziel = abschlussZiel { abschliessen(ziel) }
                }
        }
    }

    private func abschliessen(_ e: MonatsEintrag) {
        store.schliesseMonat(jahr: e.jahr, monat: e.monat,
                             kontostand: Zahl.wert(giroText) ?? e.kontostand,
                             tagesgeld: ruecklagenkontoAn ? (Zahl.wert(tagesgeldText) ?? e.tagesgeld) : e.tagesgeld,
                             notiz: e.notiz)
        giroText = ""
        tagesgeldText = ""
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
