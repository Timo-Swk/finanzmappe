import SwiftUI
import AppKit
import UniformTypeIdentifiers

struct JSONDokument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }

    var daten: Data

    init(daten: Data) {
        self.daten = daten
    }

    init(configuration: ReadConfiguration) throws {
        guard let d = configuration.file.regularFileContents else {
            throw CocoaError(.fileReadCorruptFile)
        }
        daten = d
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: daten)
    }
}

struct DatenView: View {
    @Environment(Store.self) private var store
    @Environment(Updater.self) private var updater

    @AppStorage("menueleisteAn") private var menueleisteAn = true
    @AppStorage("erinnerungenAn") private var erinnerungenAn = false
    @AppStorage("erinnerungenAb") private var erinnerungenAb = 0.0
    @AppStorage("abschlussErinnerung") private var abschlussErinnerung = false
    @AppStorage("autoAbschlussTage") private var autoAbschlussTage = 5
    @AppStorage("ruecklagenkontoAn") private var ruecklagenkontoAn = true
    @AppStorage("ruecklagenkontoName") private var kontoName = "Tagesgeld"

    @State private var tokenText = ""
    @State private var zeigeImporter = false
    @State private var importDatei: URL?
    @State private var zeigeExporter = false
    @State private var exportDokument: JSONDokument?
    @State private var loeschenBestaetigen = false

    var body: some View {
        Form {
            updateSection
            Section {
                Toggle("Rücklagen laufen über ein eigenes Konto", isOn: $ruecklagenkontoAn)
                if ruecklagenkontoAn {
                    TextField("Name des Kontos", text: $kontoName, prompt: Text("Tagesgeld"))
                }
            } header: {
                Text("Rücklagenkonto")
            } footer: {
                Text("Die Rücklagen für Jahres-, Quartals- und einmalige Zahlungen sowie markierte Sparposten fließen auf dieses Konto. Mit dem Stand vom Monatsabschluss prüft die App, ob das Geld für alle anstehenden Zahlungen reicht.")
            }
            Section {
                Picker("Offene Monate automatisch abschließen", selection: $autoAbschlussTage) {
                    Text("nach 3 Tagen").tag(3)
                    Text("nach 5 Tagen").tag(5)
                    Text("nach 10 Tagen").tag(10)
                    Text("nie").tag(0)
                }
                Toggle("Am Monatsersten an den Abschluss erinnern (10 Uhr)", isOn: $abschlussErinnerung)
            } header: {
                Text("Monatsabschluss")
            } footer: {
                Text("Hast du einen Monat bis dahin nicht selbst abgeschlossen, schließt die App ihn ab. Die Kontostände kannst du danach jederzeit nachtragen.")
            }
            Section("Menüleiste & Erinnerungen") {
                Toggle("Finanzmappe in der Menüleiste zeigen", isOn: $menueleisteAn)
                Toggle("Am Vorabend an Abbuchungen erinnern (18 Uhr)", isOn: $erinnerungenAn)
                if erinnerungenAn {
                    Picker("Erinnern ab", selection: $erinnerungenAb) {
                        Text("jedem Betrag").tag(0.0)
                        Text("50 €").tag(50.0)
                        Text("100 €").tag(100.0)
                        Text("250 €").tag(250.0)
                    }
                }
            }
            Section {
                LabeledContent("Ordner") {
                    Text(lesbarerPfad(store.datenOrdner))
                        .textSelection(.enabled)
                }
                HStack {
                    Button("Im Finder zeigen") {
                        NSWorkspace.shared.activateFileViewerSelecting([store.datenDatei])
                    }
                    Button("Anderen Ordner wählen …") {
                        ordnerWaehlen()
                    }
                    if !store.istStandardOrdner {
                        Button("Zurück zu Dokumente") {
                            store.speicherortZuruecksetzen()
                        }
                    }
                }
            } header: {
                Text("Speicherort")
            } footer: {
                Text("Deine Daten liegen in der Datei „\(Store.dateiname)“. Liegt der Ordner in iCloud Drive (z. B. weil „Dokumente“ mit iCloud synchronisiert wird), ist er automatisch auch dort gesichert.")
            }
            Section {
                Button("Sicherungsordner öffnen") {
                    try? FileManager.default.createDirectory(at: store.sicherungsOrdner, withIntermediateDirectories: true)
                    NSWorkspace.shared.open(store.sicherungsOrdner)
                }
                Button("Sicherung exportieren …") {
                    exportDokument = JSONDokument(daten: store.exportDaten())
                    zeigeExporter = true
                }
                Button("Sicherung importieren …") {
                    zeigeImporter = true
                }
            } header: {
                Text("Datensicherung")
            } footer: {
                Text("Die App legt jeden Tag automatisch eine Kopie im Unterordner „Sicherungen“ an und behält die letzten 30 – zusätzlich vor jedem Import oder Löschen.")
            }
            Section("Info") {
                LabeledContent("Posten", value: String(store.daten.posten.count))
                LabeledContent("Monate im Verlauf", value: String(store.daten.verlauf.count))
                LabeledContent("Sparziele", value: String(store.daten.ziele.count))
                LabeledContent("Zuletzt geändert",
                               value: store.daten.geaendert.formatted(.dateTime.day().month().year().hour().minute().locale(Monate.deutsch)))
            }
            Section {
                Button("Alle Daten löschen …", role: .destructive) {
                    loeschenBestaetigen = true
                }
            } footer: {
                Text("Vorher wird automatisch eine Sicherung angelegt.")
            }
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
        .background(Theme.hintergrund)
        .fileImporter(isPresented: $zeigeImporter, allowedContentTypes: [.json]) { ergebnis in
            switch ergebnis {
            case .success(let url): importDatei = url
            case .failure(let fehler): store.meldung = fehler.localizedDescription
            }
        }
        .fileExporter(isPresented: $zeigeExporter, document: exportDokument, contentType: .json,
                      defaultFilename: "Finanzmappe-Sicherung") { ergebnis in
            if case .failure(let fehler) = ergebnis {
                store.meldung = "Export fehlgeschlagen: \(fehler.localizedDescription)"
            }
        }
        .confirmationDialog("Aktuelle Daten durch die Sicherung ersetzen?",
                            isPresented: Binding(get: { importDatei != nil }, set: { if !$0 { importDatei = nil } }),
                            titleVisibility: .visible) {
            Button("Ersetzen", role: .destructive) {
                if let url = importDatei { store.importiere(von: url) }
                importDatei = nil
            }
        } message: {
            Text("Der bisherige Stand wird vorher gesichert.")
        }
        .confirmationDialog("Wirklich alle Daten löschen?", isPresented: $loeschenBestaetigen, titleVisibility: .visible) {
            Button("Alles löschen", role: .destructive) { store.allesLoeschen() }
        }
    }

    // MARK: Speicherort

    private func lesbarerPfad(_ url: URL) -> String {
        url.path(percentEncoded: false).replacingOccurrences(of: NSHomeDirectory(), with: "~")
    }

    private func ordnerWaehlen() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false
        panel.prompt = "Hier speichern"
        panel.message = "Wähle den Ordner, in dem die Finanzmappe ihre Daten ablegen soll."
        panel.directoryURL = store.datenOrdner.deletingLastPathComponent()
        if panel.runModal() == .OK, let url = panel.url {
            store.verschiebeSpeicherort(nach: url)
        }
    }

    // MARK: Updates

    private var updateSection: some View {
        Section {
            LabeledContent("Installierte Version", value: updater.aktuelleVersion)
            if updater.hatSchluessel {
                HStack {
                    Button(updater.pruefend ? "Prüfe …" : "Nach Updates suchen") {
                        Task { await updater.pruefen(manuell: true) }
                    }
                    .disabled(updater.pruefend)
                    if updater.updateVerfuegbar {
                        Button(updater.laedt ? "Wird installiert …" : "\(updater.neueVersion ?? "") installieren") {
                            Task { await updater.installieren() }
                        }
                        .buttonStyle(.akzent)
                        .disabled(updater.laedt)
                    }
                }
                if updater.updateVerfuegbar && !updater.neueNotizen.isEmpty {
                    Text(updater.neueNotizen)
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.gedaempft)
                }
                Button("GitHub-Schlüssel entfernen", role: .destructive) {
                    updater.schluesselEntfernen()
                }
            } else {
                SecureField("GitHub-Lese-Schlüssel", text: $tokenText, prompt: Text("github_pat_…"))
                Button("Schlüssel speichern") {
                    updater.schluesselSpeichern(tokenText)
                    tokenText = ""
                }
                .disabled(tokenText.trimmingCharacters(in: .whitespaces).isEmpty)
                Link("Schlüssel auf GitHub erstellen",
                     destination: URL(string: "https://github.com/settings/personal-access-tokens/new")!)
            }
            if let m = updater.meldung {
                Text(m)
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.gedaempft)
            }
        } header: {
            Text("Updates")
        } footer: {
            Text("Neue Versionen werden auf GitHub gebaut. Der Schlüssel braucht nur Leserechte auf das Repository „finanzmappe“ und liegt nur auf diesem Mac.")
        }
    }
}
