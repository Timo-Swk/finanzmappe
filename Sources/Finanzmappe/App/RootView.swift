import SwiftUI
import UniformTypeIdentifiers

enum Bereich: String, CaseIterable, Identifiable, Hashable {
    case uebersicht, kalender, monat, ziele, verlauf, einnahmen, ausgaben, sparen, daten

    var id: String { rawValue }

    var titel: String {
        switch self {
        case .uebersicht: return "Übersicht"
        case .kalender: return "Fälligkeiten"
        case .monat: return "Monatsabschluss"
        case .ziele: return "Ziele & Szenarien"
        case .verlauf: return "Verlauf"
        case .einnahmen: return "Einnahmen"
        case .ausgaben: return "Ausgaben"
        case .sparen: return "Sparen"
        case .daten: return "Daten & Einstellungen"
        }
    }

    var symbol: String {
        switch self {
        case .uebersicht: return "square.grid.2x2.fill"
        case .kalender: return "calendar"
        case .monat: return "checklist"
        case .ziele: return "target"
        case .verlauf: return "chart.line.uptrend.xyaxis"
        case .einnahmen: return "arrow.down.circle"
        case .ausgaben: return "arrow.up.circle"
        case .sparen: return "banknote"
        case .daten: return "gearshape"
        }
    }

    /// Posten-Art, falls der Bereich eine Postenliste ist.
    var art: PostenArt? {
        switch self {
        case .einnahmen: return .einnahme
        case .ausgaben: return .ausgabe
        case .sparen: return .sparen
        default: return nil
        }
    }
}

/// Was der Posten-Editor öffnen soll.
struct EditorAuftrag: Identifiable {
    let posten: Posten
    let istNeu: Bool
    var id: UUID { posten.id }
}

struct RootView: View {
    @Environment(Store.self) private var store
    @Environment(Updater.self) private var updater
    @State private var auswahl: Bereich = .uebersicht
    @State private var editor: EditorAuftrag?
    @AppStorage("willkommenErledigt") private var willkommenErledigt = false
    @AppStorage("erinnerungenAn") private var erinnerungenAn = false
    @AppStorage("erinnerungenAb") private var erinnerungenAb = 0.0
    @AppStorage("abschlussErinnerung") private var abschlussErinnerung = false
    @AppStorage("autoAbschlussTage") private var autoAbschlussTage = 5
    @AppStorage("ruecklagenkontoAn") private var ruecklagenkontoAn = true
    @AppStorage("ruecklagenkontoName") private var ruecklagenkontoName = "Tagesgeld"
    @State private var monatsabschlussVersatz = 0

    var body: some View {
        Group {
            if store.istLeer && !willkommenErledigt {
                WillkommenView { willkommenErledigt = true }
            } else {
                HStack(spacing: 0) {
                    Seitenleiste(auswahl: $auswahl)
                    Rectangle()
                        .fill(Theme.rand.opacity(0.6))
                        .frame(width: 1)
                    inhalt
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
        }
        .background(Theme.hintergrund.ignoresSafeArea())
        .ignoresSafeArea(.container, edges: .top)
        .overlay(alignment: .bottom) {
            if let text = store.letzteAenderung {
                RueckgaengigLeiste(text: text)
                    .padding(.bottom, 22)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .task(id: text) {
                        try? await Task.sleep(for: .seconds(7))
                        if store.letzteAenderung == text {
                            withAnimation { store.letzteAenderung = nil }
                        }
                    }
            }
        }
        .animation(.spring(duration: 0.3), value: store.letzteAenderung)
        .sheet(item: $editor) { auftrag in
            PostenEditor(posten: auftrag.posten, istNeu: auftrag.istNeu)
        }
        .onReceive(NotificationCenter.default.publisher(for: .neuerPosten)) { _ in
            editor = EditorAuftrag(posten: Posten.neu(art: auswahl.art ?? .ausgabe), istNeu: true)
        }
        .onReceive(NotificationCenter.default.publisher(for: .bearbeitePosten)) { n in
            if let id = n.object as? UUID, let p = store.daten.posten.first(where: { $0.id == id }) {
                editor = EditorAuftrag(posten: p, istNeu: false)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .zeigeBereich)) { n in
            if let name = n.object as? String, let b = Bereich(rawValue: name) {
                auswahl = b
            }
        }
        .alert("Hinweis", isPresented: meldungSichtbar) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(store.meldung ?? "")
        }
        .task {
            await updater.automatischPruefen()
        }
        .task {
            // Monatswechsel erkennen und offene Vormonate ggf. abschließen, solange die App läuft.
            while !Task.isCancelled {
                monatePruefen()
                try? await Task.sleep(for: .seconds(300))
            }
        }
        .onChange(of: autoAbschlussTage) { _, _ in monatePruefen() }
        .onChange(of: auswahl) { _, neu in
            if neu != .monat { monatsabschlussVersatz = 0 }
        }
        .task(id: erinnerungsSchluessel) {
            await Erinnerungen.aktualisieren(posten: store.daten.posten, an: erinnerungenAn,
                                             abBetrag: erinnerungenAb, monatsabschluss: abschlussErinnerung,
                                             ruecklagenkonto: ruecklagenkontoAn ? ruecklagenkontoName : nil)
        }
    }

    private func monatePruefen() {
        store.pruefen()
        let geschlossen = store.automatischAbschliessen(nachTagen: autoAbschlussTage)
        if !geschlossen.isEmpty {
            NSLog("Finanzmappe: automatisch abgeschlossen: \(geschlossen.joined(separator: ", "))")
        }
    }

    private var erinnerungsSchluessel: String {
        "\(store.daten.geaendert.timeIntervalSince1970)-\(erinnerungenAn)-\(erinnerungenAb)-\(abschlussErinnerung)-\(ruecklagenkontoAn)-\(ruecklagenkontoName)"
    }

    private var meldungSichtbar: Binding<Bool> {
        Binding(
            get: { store.meldung != nil },
            set: { if !$0 { store.meldung = nil } }
        )
    }

    @ViewBuilder
    private var inhalt: some View {
        switch auswahl {
        case .uebersicht: UebersichtView(auswahl: $auswahl, monatsabschlussVersatz: $monatsabschlussVersatz)
        case .kalender: KalenderView()
        case .monat: MonatsabschlussView(startVersatz: monatsabschlussVersatz)
        case .ziele: ZieleView()
        case .verlauf: VerlaufView()
        case .einnahmen: PostenListeView(art: .einnahme)
        case .ausgaben: PostenListeView(art: .ausgabe)
        case .sparen: PostenListeView(art: .sparen)
        case .daten: DatenView()
        }
    }
}

// MARK: - Rückgängig-Leiste

private struct RueckgaengigLeiste: View {
    @Environment(Store.self) private var store
    let text: String

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: "trash")
                .foregroundStyle(Theme.gedaempft)
            Text(text)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(Theme.text)
            Button("Rückgängig") {
                withAnimation { store.rueckgaengig() }
            }
            .buttonStyle(.akzent)
            Button {
                withAnimation { store.letzteAenderung = nil }
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(Theme.gedaempft)
            }
            .buttonStyle(.plain)
            .help("Ausblenden")
        }
        .padding(.leading, 16)
        .padding(.trailing, 12)
        .padding(.vertical, 8)
        .background(Theme.flaeche, in: Capsule())
        .overlay(Capsule().strokeBorder(Theme.rand))
        .shadow(color: .black.opacity(0.25), radius: 18, y: 8)
    }
}

// MARK: - Seitenleiste

struct Seitenleiste: View {
    @Binding var auswahl: Bereich
    @Environment(Store.self) private var store
    @Environment(Updater.self) private var updater

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 10) {
                Logo(groesse: 30)
                Text("Finanzmappe")
                    .font(.zahl(16))
                    .foregroundStyle(Theme.text)
            }
            .padding(.horizontal, 8)
            .padding(.bottom, 18)

            ForEach([Bereich.uebersicht, .kalender, .monat, .ziele, .verlauf]) { b in
                eintrag(b)
            }

            Text("POSTEN")
                .font(.system(size: 11, weight: .semibold))
                .tracking(0.6)
                .foregroundStyle(Theme.leise)
                .padding(.horizontal, 12)
                .padding(.top, 20)
                .padding(.bottom, 6)

            ForEach([Bereich.einnahmen, .ausgaben, .sparen]) { b in
                eintrag(b)
            }

            Spacer(minLength: 16)

            if updater.updateVerfuegbar {
                UpdateKarte()
                    .padding(.bottom, 10)
            }
            eintrag(.daten)
        }
        .padding(.horizontal, 12)
        .padding(.top, 46)
        .padding(.bottom, 16)
        .frame(width: 236)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(Theme.seitenleiste)
    }

    private func eintrag(_ b: Bereich) -> some View {
        let aktiv = auswahl == b
        return Button {
            auswahl = b
        } label: {
            HStack(spacing: 10) {
                if let art = b.art {
                    Circle()
                        .fill(art.farbe)
                        .frame(width: 8, height: 8)
                        .frame(width: 18)
                } else {
                    Image(systemName: b.symbol)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(aktiv ? Theme.akzentText : Theme.gedaempft)
                        .frame(width: 18)
                }
                Text(b.titel)
                    .font(.system(size: 13, weight: aktiv ? .semibold : .regular))
                    .foregroundStyle(aktiv ? Theme.text : Theme.gedaempft)
                Spacer(minLength: 4)
                if let art = b.art {
                    Text(String(store.posten(art: art).count))
                        .font(.system(size: 12))
                        .monospacedDigit()
                        .foregroundStyle(Theme.leise)
                }
            }
            .padding(.horizontal, 12)
            .frame(height: 34)
            .background(aktiv ? Theme.flaeche2 : Color.clear, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

struct Logo: View {
    var groesse: CGFloat = 30

    var body: some View {
        RoundedRectangle(cornerRadius: groesse * 0.3, style: .continuous)
            .fill(Theme.akzent)
            .frame(width: groesse, height: groesse)
            .overlay(
                Image(systemName: "chart.bar.fill")
                    .font(.system(size: groesse * 0.5, weight: .bold))
                    .foregroundStyle(Theme.aufAkzent)
            )
    }
}

struct UpdateKarte: View {
    @Environment(Updater.self) private var updater

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Update verfügbar")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Theme.text)
            Text(updater.neueVersion ?? "")
                .font(.system(size: 12))
                .foregroundStyle(Theme.gedaempft)
            Button(updater.laedt ? "Wird installiert …" : "Jetzt aktualisieren") {
                Task { await updater.installieren() }
            }
            .buttonStyle(.akzent)
            .disabled(updater.laedt)
            .padding(.top, 6)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.flaeche, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Theme.rand.opacity(0.7)))
    }
}

// MARK: - Willkommen

struct WillkommenView: View {
    @Environment(Store.self) private var store
    let fertig: () -> Void
    @State private var zeigeImporter = false

    var body: some View {
        VStack(spacing: 22) {
            Logo(groesse: 64)
            VStack(spacing: 8) {
                Text("Willkommen bei der Finanzmappe")
                    .font(.zahl(30))
                    .foregroundStyle(Theme.text)
                Text("Deine Daten bleiben auf diesem Mac – im Ordner Dokumente/Finanzmappe.\nStarte mit deiner Sicherung oder lege deine Posten selbst an.")
                    .font(.system(size: 14))
                    .multilineTextAlignment(.center)
                    .foregroundStyle(Theme.gedaempft)
            }
            HStack(spacing: 12) {
                Button("Sicherung importieren …") {
                    zeigeImporter = true
                }
                .buttonStyle(.akzent)
                Button("Mit leerer Mappe starten") {
                    fertig()
                }
                .buttonStyle(.leise)
            }
        }
        .padding(48)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.hintergrund)
        .fileImporter(isPresented: $zeigeImporter, allowedContentTypes: [.json]) { ergebnis in
            if case .success(let url) = ergebnis {
                store.importiere(von: url)
                if !store.istLeer { fertig() }
            }
        }
    }
}
