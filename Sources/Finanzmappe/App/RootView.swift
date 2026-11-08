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
        case .uebersicht: return "square.grid.2x2"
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
    @State private var seitenAuswahl: Bereich? = .uebersicht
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
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        Group {
            if store.istLeer && !willkommenErledigt {
                WillkommenView { willkommenErledigt = true }
            } else {
                NavigationSplitView {
                    Seitenleiste(auswahl: $seitenAuswahl)
                } detail: {
                    inhalt
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        // Kontoauszug (CSV) einfach ins Fenster ziehen. Bewusst nur am Inhalt: Am ganzen
                        // NavigationSplitView schluckt die Ablage die Klicks in der Seitenleiste.
                        .dropDestination(for: URL.self) { urls, _ in
                            guard let url = urls.first, ["csv", "txt"].contains(url.pathExtension.lowercased()) else { return false }
                            KontoauszugImport.einlesen(url, store: store)
                            return true
                        } isTargeted: { dateiUeberFenster = $0 }
                        .overlay {
                            // Sichtbare Anzeige, solange eine Datei übers Fenster gezogen wird.
                            if dateiUeberFenster {
                                ZStack {
                                    Rectangle().fill(.regularMaterial)
                                    RoundedRectangle(cornerRadius: Theme.radius, style: .continuous)
                                        .strokeBorder(Theme.akzentText, style: StrokeStyle(lineWidth: 3, dash: [10, 6]))
                                        .padding(24)
                                    VStack(spacing: 10) {
                                        Image(systemName: "tray.and.arrow.down")
                                            .font(.system(size: 40))
                                            .foregroundStyle(Theme.akzentText)
                                        Text("Kontoauszug hier loslassen")
                                            .font(.title2.weight(.semibold))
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
        }
        // Seitenleiste ↔ Bereich: Die Liste braucht eine eigene (optionale) Auswahl, alles andere arbeitet mit `auswahl`.
        .onChange(of: seitenAuswahl) { _, neu in
            if let neu, neu != auswahl {
                auswahl = neu
            } else if neu == nil {
                seitenAuswahl = auswahl
            }
        }
        // Die Einstellungen haben ein eigenes Fenster (⌘,) – wer dorthin will, landet dort.
        .onChange(of: auswahl) { alt, neu in
            if neu == .daten {
                auswahl = alt == .daten ? .uebersicht : alt
                openSettings()
            } else if seitenAuswahl != neu {
                seitenAuswahl = neu
            }
        }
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
        // Ganz außen, damit auch Blätter (Editor, Monatsabschluss) das Grün bekommen.
        .tint(Theme.akzent)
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
                .font(.body.weight(.medium))
                .foregroundStyle(Theme.text)
            Button("Rückgängig") {
                withAnimation { store.rueckgaengig() }
            }
            .buttonStyle(.borderedProminent)
            Button {
                withAnimation { store.letzteAenderung = nil }
            } label: {
                Image(systemName: "xmark")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(Theme.gedaempft)
            }
            .buttonStyle(.plain)
            .help("Ausblenden")
        }
        .padding(.leading, 16)
        .padding(.trailing, 12)
        .padding(.vertical, 8)
        .background(.regularMaterial, in: Capsule())
        .overlay(Capsule().strokeBorder(Theme.rand.opacity(0.8), lineWidth: 0.5))
        .shadow(color: .black.opacity(0.18), radius: 14, y: 6)
    }
}

// MARK: - Seitenleiste

struct Seitenleiste: View {
    @Binding var auswahl: Bereich?
    @Environment(Updater.self) private var updater

    var body: some View {
        List(selection: $auswahl) {
            ForEach([Bereich.uebersicht, .kalender, .posten, .ziele, .verlauf]) { b in
                NavigationLink(value: b) {
                    Label(b.titel, systemImage: b.symbol)
                }
            }
        }
        .listStyle(.sidebar)
        .safeAreaInset(edge: .bottom) {
            if updater.updateVerfuegbar {
                UpdateKarte()
                    .padding(12)
            }
        }
        .navigationSplitViewColumnWidth(min: 180, ideal: 210, max: 280)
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
                .font(.callout.weight(.semibold))
                .foregroundStyle(Theme.text)
            Text(updater.neueVersion ?? "")
                .font(.callout)
                .foregroundStyle(Theme.gedaempft)
            Button(updater.laedt ? "Wird installiert …" : "Jetzt aktualisieren") {
                Task { await updater.installieren() }
            }
            .buttonStyle(.borderedProminent)
            .disabled(updater.laedt)
            .padding(.top, 6)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.flaeche, in: RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: Theme.radius, style: .continuous).strokeBorder(Theme.rand.opacity(0.8), lineWidth: 0.5))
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
                    .font(.body)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(Theme.gedaempft)
            }
            HStack(spacing: 12) {
                Button("Sicherung importieren …") {
                    zeigeImporter = true
                }
                .buttonStyle(.borderedProminent)
                Button("Mit leerer Mappe starten") {
                    fertig()
                }
                .buttonStyle(.bordered)
            }
            .controlSize(.large)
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
