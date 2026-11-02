import SwiftUI
import UniformTypeIdentifiers

enum Bereich: String, CaseIterable, Identifiable, Hashable {
    case uebersicht, kalender, posten, ziele, verlauf, daten

    var id: String { rawValue }

    var titel: String {
        switch self {
        case .uebersicht: return "Übersicht"
        case .kalender: return "Fälligkeiten"
        case .posten: return "Posten"
        case .ziele: return "Ziele"
        case .verlauf: return "Verlauf"
        case .daten: return "Einstellungen"
        }
    }

    var symbol: String {
        switch self {
        case .uebersicht: return "square.grid.2x2.fill"
        case .kalender: return "calendar"
        case .posten: return "list.bullet.rectangle"
        case .ziele: return "target"
        case .verlauf: return "chart.line.uptrend.xyaxis"
        case .daten: return "gearshape"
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
    /// Früher eigener Schalter – wird einmalig in „Mitteilungen“ übernommen.
    @AppStorage("abschlussErinnerung") private var abschlussErinnerung = false
    @AppStorage("postenReiter") private var postenReiter: PostenArt = .ausgabe
    @AppStorage("ruecklagenkontoAn") private var ruecklagenkontoAn = true
    @AppStorage("ruecklagenkontoName") private var ruecklagenkontoName = "Tagesgeld"
    @AppStorage("dauerauftragRuecklagen") private var dauerauftrag = 0.0
    @State private var abschluss: AbschlussAuftrag?
    @State private var dateiUeberFenster = false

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
                // Kontoauszug (CSV) einfach ins Fenster ziehen.
                .dropDestination(for: URL.self) { urls, _ in
                    guard let url = urls.first, ["csv", "txt"].contains(url.pathExtension.lowercased()) else { return false }
                    KontoauszugImport.einlesen(url, store: store)
                    return true
                } isTargeted: { dateiUeberFenster = $0 }
                .overlay {
                    // Sichtbare Anzeige, solange eine Datei übers Fenster gezogen wird.
                    if dateiUeberFenster {
                        ZStack {
                            Theme.hintergrund.opacity(0.85)
                            RoundedRectangle(cornerRadius: Theme.radius, style: .continuous)
                                .strokeBorder(Theme.akzentText, style: StrokeStyle(lineWidth: 3, dash: [10, 6]))
                                .padding(24)
                            VStack(spacing: 10) {
                                Image(systemName: "tray.and.arrow.down")
                                    .font(.system(size: 40))
                                    .foregroundStyle(Theme.akzentText)
                                Text("Kontoauszug hier loslassen")
                                    .font(.system(size: 20, weight: .semibold))
                                    .foregroundStyle(Theme.text)
                                Text("CSV aus dem Online-Banking – die Umsätze werden mit deinen Posten abgeglichen.")
                                    .foregroundStyle(Theme.gedaempft)
                            }
                        }
                        .allowsHitTesting(false)
                    }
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
        .onReceive(NotificationCenter.default.publisher(for: .neuerPosten)) { n in
            // Aus der Schnelleingabe der Menüleiste kommt ein schon vorausgefüllter Posten mit.
            let vorlage = (n.object as? Posten) ?? Posten.neu(art: auswahl == .posten ? postenReiter : .ausgabe)
            editor = EditorAuftrag(posten: vorlage, istNeu: true)
        }
        .onReceive(NotificationCenter.default.publisher(for: .bearbeitePosten)) { n in
            if let id = n.object as? UUID, let p = store.daten.posten.first(where: { $0.id == id }) {
                editor = EditorAuftrag(posten: p, istNeu: false)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .zeigeBereich)) { n in
            if let b = n.object as? Bereich { auswahl = b }
        }
        .background(Color.clear.sheet(item: $abschluss) { a in
            MonatsabschlussBlatt(jahr: a.jahr, monat: a.monat)
        })
        .onReceive(NotificationCenter.default.publisher(for: .monatAbschliessen)) { n in
            let index = (n.object as? String).flatMap { Monate.index(schluessel: $0) } ?? (Monate.aktuellerIndex() - 1)
            let t = Monate.ausIndex(index)
            abschluss = AbschlussAuftrag(jahr: t.jahr, monat: t.monat)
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
        .onAppear {
            if abschlussErinnerung {
                erinnerungenAn = true
                abschlussErinnerung = false
            }
        }
        .task(id: erinnerungsSchluessel) {
            await Erinnerungen.aktualisieren(posten: store.daten.posten, an: erinnerungenAn,
                                             ruecklagenkonto: ruecklagenkontoAn ? ruecklagenkontoName : nil,
                                             dauerauftrag: dauerauftrag,
                                             engpass: store.girokontoEngpass(mitRuecklagenkonto: ruecklagenkontoAn))
        }
    }

    private func monatePruefen() {
        store.pruefen()
        let geschlossen = store.automatischAbschliessen(nachTagen: Store.autoAbschlussTage)
        if !geschlossen.isEmpty {
            NSLog("Finanzmappe: automatisch abgeschlossen: \(geschlossen.joined(separator: ", "))")
        }
    }

    private var erinnerungsSchluessel: String {
        "\(store.daten.geaendert.timeIntervalSince1970)-\(erinnerungenAn)-\(ruecklagenkontoAn)-\(ruecklagenkontoName)-\(dauerauftrag)"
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
        case .uebersicht: UebersichtView(auswahl: $auswahl)
        case .kalender: KalenderView()
        case .posten: PostenListeView()
        case .ziele: ZieleView()
        case .verlauf: VerlaufView()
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

            ForEach([Bereich.uebersicht, .kalender, .posten, .ziele, .verlauf]) { b in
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
                Image(systemName: b.symbol)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(aktiv ? Theme.akzentText : Theme.gedaempft)
                    .frame(width: 18)
                Text(b.titel)
                    .font(.system(size: 13, weight: aktiv ? .semibold : .regular))
                    .foregroundStyle(aktiv ? Theme.text : Theme.gedaempft)
                Spacer(minLength: 4)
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
