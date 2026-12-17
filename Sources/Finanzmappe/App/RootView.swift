import SwiftUI
import UniformTypeIdentifiers
import AppKit

enum Bereich: String, CaseIterable, Identifiable, Hashable {
    case uebersicht, kalender, posten, ziele, verlauf

    var id: String { rawValue }

    /// Die Reiter in der Fensterleiste, in dieser Reihenfolge (⌘1 bis ⌘3). Seit v4.0 nur noch drei:
    /// Fälligkeiten stehen auf „Heute“ (Monat wechseln mit ‹ ›), der Verlauf öffnet sich dort als Blatt.
    /// `kalender` und `verlauf` bleiben als Ziele für Hinweise bestehen und führen nach „Heute“.
    static let reiter: [Bereich] = [.uebersicht, .posten, .ziele]

    var titel: String {
        switch self {
        case .uebersicht: return "Heute"
        case .kalender: return "Fälligkeiten"
        case .posten: return "Plan"
        case .ziele: return "Ziele"
        case .verlauf: return "Verlauf"
        }
    }

    var symbol: String {
        switch self {
        case .uebersicht: return "sun.max"
        case .kalender: return "calendar"
        case .posten: return "list.bullet"
        case .ziele: return "flag"
        case .verlauf: return "chart.xyaxis.line"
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
            if let fehler = store.ladeFehler {
                LadeFehlerView(fehler: fehler)
            } else if store.istLeer && !willkommenErledigt {
                WillkommenView { willkommenErledigt = true }
            } else {
                NavigationStack {
                    inhalt
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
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
                        // Die Fensterleiste ist für alle Bereiche gleich (Reiter in der Mitte, „+“ rechts) –
                        // ändert sie sich beim Wechsel, springt die Reiter-Animation.
                        .navigationTitle("Finanzmappe")
                        .toolbar {
                            // Jedes Element zeichnet seine Kapsel selbst (`ohneLeistenGlas`, `leistenGlas`): Die
                            // gemeinsame Glas-Kapsel von macOS 26 saß mit eigenem Abstand um die Limetten-Pillen –
                            // Radien nicht konzentrisch, unter dem Update-Knopf ein dunkler Rand (Timo, 4.1.6).
                            ToolbarItem(placement: .principal) {
                                BereichsReiter(auswahl: $auswahl)
                            }
                            .ohneLeistenGlas()
                            ToolbarItem(placement: .primaryAction) {
                                EintragFeld()
                            }
                            .ohneLeistenGlas()
                            if updater.updateVerfuegbar {
                                ToolbarItem(placement: .navigation) {
                                    UpdateKnopf()
                                }
                                .ohneLeistenGlas()
                            }
                        }
                        .ohneFenstertitel()
                }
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
        .onReceive(NotificationCenter.default.publisher(for: .neuAnlegen)) { _ in
            if auswahl == .ziele {
                NotificationCenter.default.post(name: .neuesZiel, object: nil)
            } else {
                editor = EditorAuftrag(posten: Posten.neu(art: auswahl == .posten ? postenReiter : .ausgabe), istNeu: true)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .bearbeitePosten)) { n in
            if let id = n.object as? UUID, let p = store.daten.posten.first(where: { $0.id == id }) {
                editor = EditorAuftrag(posten: p, istNeu: false)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .zeigeBereich)) { n in
            guard let b = n.object as? Bereich else { return }
            switch b {
            case .kalender:
                auswahl = .uebersicht
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                    NotificationCenter.default.post(name: .zeigeFaelligkeiten, object: nil)
                }
            case .verlauf:
                auswahl = .uebersicht
                NotificationCenter.default.post(name: .zeigeVerlauf, object: nil)
            default:
                auswahl = b
            }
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
            // Ohne lesbare Datei die geplanten Mitteilungen nicht wegräumen.
            guard store.ladeFehler == nil else { return }
            await Erinnerungen.aktualisieren(posten: store.daten.posten, an: erinnerungenAn,
                                             ruecklagenkonto: ruecklagenkontoAn ? ruecklagenkontoName : nil,
                                             dauerauftrag: dauerauftrag,
                                             engpass: store.girokontoEngpass(mitRuecklagenkonto: ruecklagenkontoAn))
        }
    }

    private func monatePruefen() {
        store.tagPruefen()
        store.pruefen()
        let geschlossen = store.automatischAbschliessen(nachTagen: Store.autoAbschlussTage)
        if !geschlossen.isEmpty {
            NSLog("Finanzmappe: automatisch abgeschlossen: \(geschlossen.joined(separator: ", "))")
        }
    }

    private var erinnerungsSchluessel: String {
        "\(store.daten.geaendert.timeIntervalSince1970)-\(store.ladeFehler == nil)-\(erinnerungenAn)-\(ruecklagenkontoAn)-\(ruecklagenkontoName)-\(dauerauftrag)"
    }

    private var meldungSichtbar: Binding<Bool> {
        Binding(
            get: { store.meldung != nil },
            set: { if !$0 { store.meldung = nil } }
        )
    }

    /// Alle Bereiche bleiben aufgebaut; sichtbar ist nur der gewählte. So ist ein Reiterwechsel nur ein Umschalten –
    /// würde die Seite erst beim Klick gebaut, hinge die Glas-Animation der Reiter so lange fest (Timo, 3.1.2).
    /// Nebenbei bleibt z. B. der gewählte Monat in den Fälligkeiten erhalten.
    private var inhalt: some View {
        // Neuer Tag → Seiten neu aufbauen, damit „heute“, „Gerade wichtig“ und Fälligkeiten stimmen,
        // auch wenn das Fenster tagelang offen bleibt.
        ZStack {
            seite(.uebersicht) { UebersichtView() }
            seite(.posten) { PostenListeView() }
            seite(.ziele) { ZieleView() }
        }
        .id(store.tagesStand)
        // Weicher Übergang: alte Seite blendet aus, neue ein – zeitgleich mit dem Gleiten der Reiter-Markierung.
        .animation(.easeInOut(duration: 0.22), value: auswahl)
    }

    private func seite<V: View>(_ b: Bereich, @ViewBuilder _ ansicht: () -> V) -> some View {
        let sichtbar = auswahl == b
        return ansicht()
            .opacity(sichtbar ? 1 : 0)
            .allowsHitTesting(sichtbar)
            .accessibilityHidden(!sichtbar)
            .zIndex(sichtbar ? 1 : 0)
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
            .buttonStyle(.limette)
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

// MARK: - Reiter

/// Die drei Bereiche als Reiter in der Fensterleiste (Einstellungen haben ihr eigenes Fenster).
/// Der gewählte Reiter ist eine Limetten-Kapsel, die beim Wechsel hinübergleitet.
struct BereichsReiter: View {
    @Binding var auswahl: Bereich

    var body: some View {
        HStack(spacing: 2) {
            ForEach(Array(Bereich.reiter.enumerated()), id: \.element) { i, b in
                let gewaehlt = auswahl == b
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) { auswahl = b }
                } label: {
                    Label(b.titel, systemImage: b.symbol)
                        .labelStyle(.titleAndIcon)
                        .font(.callout.weight(gewaehlt ? .semibold : .medium))
                        .foregroundStyle(gewaehlt ? Theme.aufAkzent : Theme.gedaempft)
                        .padding(.horizontal, 12)
                        .frame(height: Theme.leistenHoehe - 2 * Theme.leistenRand)
                        // Jede Pille sitzt fest hinter ihrem eigenen Reiter. Ein gleitendes `matchedGeometryEffect`
                        // landete in der Fensterleiste (macOS 26) versetzt neben dem Reiter (Timo, 4.1.0).
                        .background(Capsule().fill(Theme.akzent).opacity(gewaehlt ? 1 : 0))
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .help("\(b.titel) (⌘\(i + 1))")
                .accessibilityAddTraits(gewaehlt ? .isSelected : [])
            }
        }
        // Rundum derselbe Rand wie die Pillen hoch sind gerundet: Kapsel in Kapsel = konzentrisch.
        .padding(Theme.leistenRand)
        .fixedSize()
        .leistenGlas()
    }
}

extension View {
    /// Ab macOS 15 ohne Titel in der Fensterleiste – die Reiter sagen schon, wo man ist.
    @ViewBuilder
    func ohneFenstertitel() -> some View {
        if #available(macOS 15.0, *) {
            self.toolbar(removing: .title)
        } else {
            self
        }
    }
}

struct Logo: View {
    var groesse: CGFloat = 30

    var body: some View {
        // Wie das App-Symbol: Graphit mit drei Balken, der mittlere in Limette.
        RoundedRectangle(cornerRadius: groesse * 0.3, style: .continuous)
            .fill(Theme.hero)
            .frame(width: groesse, height: groesse)
            .overlay(alignment: .bottom) {
                HStack(alignment: .bottom, spacing: groesse * 0.09) {
                    Capsule().fill(Color.white).frame(width: groesse * 0.13, height: groesse * 0.26)
                    Capsule().fill(Theme.akzent).frame(width: groesse * 0.13, height: groesse * 0.46)
                    Capsule().fill(Color.white).frame(width: groesse * 0.13, height: groesse * 0.34)
                }
                .padding(.bottom, groesse * 0.24)
            }
    }
}

/// Erscheint in der Fensterleiste, sobald eine neue Version bereitliegt.
struct UpdateKnopf: View {
    @Environment(Updater.self) private var updater

    var body: some View {
        Button {
            Task { await updater.installieren() }
        } label: {
            Label(updater.laedt ? "Wird installiert …" : "Update \(updater.neueVersion ?? "")",
                  systemImage: "arrow.down.circle.fill")
                .labelStyle(.titleAndIcon)
                // So hoch wie Reiter und Eintragen-Feld (Knopf-Innenabstand oben/unten je 6).
                .frame(height: Theme.leistenHoehe - 12)
        }
        .buttonStyle(.limette)
        .disabled(updater.laedt)
        .help("Neue Version installieren")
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
                .buttonStyle(.limette)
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

// MARK: - Datei nicht lesbar

/// Statt einer leeren Mappe: Die Datei ließ sich beim Start nicht laden (`Store.ladeFehler`).
/// Bis das geklärt ist, speichert die App nichts – so kann die echte Datei nicht überschrieben werden.
struct LadeFehlerView: View {
    @Environment(Store.self) private var store
    let fehler: LadeFehler
    @State private var zeigeImporter = false

    var body: some View {
        VStack(spacing: 22) {
            Image(systemName: fehler.art == .nochInICloud ? "icloud.and.arrow.down" : "exclamationmark.triangle.fill")
                .font(.system(size: 44))
                .foregroundStyle(fehler.art == .nochInICloud ? Theme.akzentText : Theme.ruecklagen)
            VStack(spacing: 8) {
                Text(fehler.titel)
                    .font(.zahl(26))
                    .foregroundStyle(Theme.text)
                    .multilineTextAlignment(.center)
                Text(fehler.text)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(Theme.gedaempft)
                    .frame(maxWidth: 460)
                if let s = fehler.sicherung {
                    Text("Neueste Sicherung: \(datum(s.datum)) · \(s.anzahlPosten) Posten")
                        .font(.callout)
                        .foregroundStyle(Theme.leise)
                        .padding(.top, 4)
                }
            }
            if fehler.art == .nochInICloud {
                ProgressView().controlSize(.small)
            }
            HStack(spacing: 12) {
                if fehler.art != .nochInICloud, fehler.sicherung != nil {
                    Button("Sicherung laden") { store.sicherungLaden() }
                        .buttonStyle(.limette)
                }
                Button("Erneut versuchen") { store.erneutLaden() }
                    .buttonStyle(.bordered)
                if fehler.art == .fehlt {
                    Button("Mit leerer Mappe weitermachen") { store.leerWeitermachen() }
                        .buttonStyle(.bordered)
                }
            }
            .controlSize(.large)
            HStack(spacing: 16) {
                Button("Ordner im Finder zeigen") {
                    NSWorkspace.shared.activateFileViewerSelecting([store.datenDatei])
                }
                if fehler.art != .nochInICloud {
                    Button("Andere Sicherung wählen …") { zeigeImporter = true }
                }
            }
            .buttonStyle(.plain)
            .font(.callout)
            .foregroundStyle(Theme.akzentText)
            Text(fehler.detail)
                .font(.caption)
                .foregroundStyle(Theme.leise)
                .textSelection(.enabled)
        }
        .padding(48)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.hintergrund)
        .fileImporter(isPresented: $zeigeImporter, allowedContentTypes: [.json]) { ergebnis in
            if case .success(let url) = ergebnis { store.importiere(von: url) }
        }
        // Lädt iCloud die Datei nach, geht es von selbst weiter.
        .task(id: fehler.art) {
            guard fehler.art == .nochInICloud else { return }
            while !Task.isCancelled, store.ladeFehler?.art == .nochInICloud {
                try? await Task.sleep(for: .seconds(3))
                store.erneutLaden()
            }
        }
    }

    private func datum(_ d: Date) -> String {
        d.formatted(.dateTime.day().month(.wide).year().hour().minute().locale(Monate.deutsch))
    }
}
