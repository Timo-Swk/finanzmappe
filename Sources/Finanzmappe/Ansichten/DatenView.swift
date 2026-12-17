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
    @AppStorage("ruecklagenkontoAn") private var ruecklagenkontoAn = true
    @AppStorage("ruecklagenkontoName") private var kontoName = "Tagesgeld"
    @AppStorage("dauerauftragRuecklagen") private var dauerauftrag = 0.0
    @AppStorage("girokontoPuffer") private var puffer = 0.0

    @State private var tokenText = ""
    @State private var zeigeImporter = false
    @State private var importDatei: URL?
    @State private var zeigeExporter = false
    @State private var exportDokument: JSONDokument?
    @State private var loeschenBestaetigen = false
    @State private var zurueckBestaetigen = false
    @State private var deinstallierenBestaetigen = false
    /// Meldungen aus den Einstellungen erscheinen hier im Fenster, nicht im Hauptfenster dahinter.
    @State private var hinweis: String?

    var body: some View {
        Form {
            updateSection
            Section {
                TextField("Puffer am Monatsende", value: $puffer,
                          format: .currency(code: "EUR").precision(.fractionLength(0)).locale(Monate.deutsch),
                          prompt: Text("0 €"))
                    .multilineTextAlignment(.trailing)
            } header: {
                Text("Girokonto")
            } footer: {
                Text("So viel soll kurz vor dem Gehalt mindestens noch auf dem Girokonto sein. Was darüber liegt, verteilt die App ein paar Tage vor dem Gehalt auf deine Ziele. Liegt das Konto darunter, schlägt sie nicht vor, mehr zu sparen – gewarnt wird nur vor dem Minus. 0 € = kein Puffer.")
            }
            Section {
                if let bis = store.daten.umsaetzeBis {
                    LabeledContent("Eingelesen") {
                        Text("\(store.daten.umsaetze.count) Umsätze bis \(Tage.text(bis, mitJahr: true))")
                            .monospacedDigit()
                    }
                }
                HStack {
                    Button("Kontoauszug einlesen …") { hier { KontoauszugImport.waehlen(store: store) } }
                    if !store.daten.umsaetze.isEmpty {
                        Button("Umsätze löschen") { store.umsaetzeLoeschen() }
                            .help("Entfernt alle eingelesenen Umsätze aus der Finanzmappe. ⌘Z macht es rückgängig.")
                    }
                }
            } header: {
                Text("Kontoauszug")
            } footer: {
                Text("Sparkasse: Umsätze → Exportieren → „Excel (CSV-CAMT V2)“ (V8 geht auch). Am einfachsten ziehst du die Datei beim Monatsabschluss hinein. Die App gleicht die Umsätze mit deinen Posten ab und meldet neue Beträge, fehlende Abbuchungen und nicht eingeplante Zahlungen. Die Umsätze bleiben nur in deiner Finanzmappe-Datei auf diesem Mac (höchstens 18 Monate).")
            }
            Section {
                Toggle("Rücklagen laufen über ein eigenes Konto", isOn: $ruecklagenkontoAn)
                if ruecklagenkontoAn {
                    TextField("Name des Kontos", text: $kontoName, prompt: Text("Tagesgeld"))
                    if dauerauftrag >= 0.01 {
                        LabeledContent("Dauerauftrag") {
                            HStack(spacing: 10) {
                                Text("\(dauerauftrag.euro) zum 1.")
                                    .monospacedDigit()
                                Button("Vergessen") { dauerauftrag = 0 }
                                    .help("Die App erinnert dich dann wieder jeden Monat ans Umbuchen.")
                            }
                        }
                    }
                }
            } header: {
                Text("Rücklagenkonto")
            } footer: {
                Text("Die Rücklagen für Jahres-, Quartals- und einmalige Zahlungen sowie markierte Sparposten fließen auf dieses Konto. Mit dem Stand vom Monatsabschluss prüft die App, ob das Geld für alle anstehenden Zahlungen reicht.")
            }
            Section {
                Toggle("Finanzmappe in der Menüleiste zeigen", isOn: $menueleisteAn)
                    .onChange(of: menueleisteAn) { Autostart.abgleichen() }
                Toggle("Mitteilungen", isOn: $erinnerungenAn)
            } header: {
                Text("Menüleiste & Mitteilungen")
            } footer: {
                Text("Mit Menüleiste startet die Finanzmappe beim Anmelden von selbst und bleibt oben, wenn du das Fenster schließt (abschalten: Systemeinstellungen → Allgemein → Anmeldeobjekte). Mitteilungen nur, wenn es zählt: am Vorabend vor Jahres-, Quartals- und einmaligen Zahlungen (18 Uhr), wenn das Girokonto laut Plan knapp wird, und am Monatsersten zum Abschluss und Umbuchen (10 Uhr). Monatliche Abbuchungen kennst du – dafür kommt keine Mitteilung. Offene Monate schließt die App nach \(Store.autoAbschlussTage) Tagen selbst ab.")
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
                            hier { store.speicherortZuruecksetzen() }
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
            Section {
                Button("Alle Daten löschen …", role: .destructive) {
                    loeschenBestaetigen = true
                }
            } footer: {
                Text("Vorher wird automatisch eine Sicherung angelegt.")
            }
            if Deinstallation.moeglich {
                Section {
                    Button("Finanzmappe restlos deinstallieren …", role: .destructive) {
                        deinstallierenBestaetigen = true
                    }
                } footer: {
                    Text("Entfernt die App mit Einstellungen, Autostart, Mitteilungen, GitHub-Schlüssel, aufgehobener Vorversion und macOS-Freigaben. Deine Finanzdaten und Sicherungen bleiben, außer du wählst ausdrücklich, sie mitzulöschen.")
                }
            }
        }
        .formStyle(.grouped)
        .appFormular()
        .background(Theme.hintergrund)
        .fileImporter(isPresented: $zeigeImporter, allowedContentTypes: [.json]) { ergebnis in
            switch ergebnis {
            case .success(let url): importDatei = url
            case .failure(let fehler): hinweis = fehler.localizedDescription
            }
        }
        .fileExporter(isPresented: $zeigeExporter, document: exportDokument, contentType: .json,
                      defaultFilename: "Finanzmappe-Sicherung") { ergebnis in
            if case .failure(let fehler) = ergebnis {
                hinweis = "Export fehlgeschlagen: \(fehler.localizedDescription)"
            }
        }
        .confirmationDialog("Aktuelle Daten durch die Sicherung ersetzen?",
                            isPresented: Binding(get: { importDatei != nil }, set: { if !$0 { importDatei = nil } }),
                            titleVisibility: .visible) {
            Button("Ersetzen", role: .destructive) {
                if let url = importDatei { hier { store.importiere(von: url) } }
                importDatei = nil
            }
        } message: {
            Text("Der bisherige Stand wird vorher gesichert.")
        }
        .confirmationDialog("Zurück zu Version \(updater.vorherigeVersion ?? "")?", isPresented: $zurueckBestaetigen,
                            titleVisibility: .visible) {
            Button("Zurück zu \(updater.vorherigeVersion ?? "")") {
                // Die ältere Version kennt neuere Felder nicht und lässt sie beim Speichern weg – vorher sichern.
                store.sichern(anlass: "Zurueck")
                updater.vorherigeWiederherstellen()
            }
        } message: {
            Text("Die Finanzmappe startet danach in der Version vor dem letzten Update neu. Deine Daten bleiben, wie sie sind, eine Sicherung wird vorher angelegt. Das nächste Update bietet sie dir wieder an.")
        }
        .confirmationDialog("Finanzmappe restlos deinstallieren?", isPresented: $deinstallierenBestaetigen,
                            titleVisibility: .visible) {
            Button("Deinstallieren, Daten behalten", role: .destructive) {
                deinstallieren(mitDaten: false)
            }
            Button("Deinstallieren und Finanzdaten löschen", role: .destructive) {
                deinstallieren(mitDaten: true)
            }
        } message: {
            Text("Die App beendet sich und entfernt sich mit allem, was zu ihr gehört. Deine Finanzdaten liegen in „\(lesbarerPfad(store.datenOrdner))“ – behältst du sie, kannst du sie später wieder einlesen.")
        }
        .confirmationDialog("Wirklich alle Daten löschen?", isPresented: $loeschenBestaetigen, titleVisibility: .visible) {
            Button("Alles löschen", role: .destructive) { hier { store.allesLoeschen() } }
        }
        .alert("Hinweis", isPresented: Binding(get: { hinweis != nil }, set: { if !$0 { hinweis = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(hinweis ?? "")
        }
    }

    /// Führt eine Aktion aus und zeigt ihre Meldung hier statt im Hauptfenster.
    private func hier(_ aktion: () -> Void) {
        aktion()
        if let m = store.meldung {
            hinweis = m
            store.meldung = nil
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
            hier { store.verschiebeSpeicherort(nach: url) }
        }
    }

    private func deinstallieren(mitDaten: Bool) {
        do {
            try Deinstallation.ausfuehren(datenOrdner: store.datenOrdner, mitDaten: mitDaten)
        } catch {
            hinweis = "Deinstallieren fehlgeschlagen: \(error.localizedDescription)"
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
                        .buttonStyle(.limette)
                        .disabled(updater.laedt)
                    }
                }
                if let alt = updater.vorherigeVersion, updater.kannInstallieren {
                    Button("Zurück zu Version \(alt) …") { zurueckBestaetigen = true }
                        .help("Falls mit dem letzten Update etwas nicht stimmt: holt die vorherige Version zurück.")
                }
                if updater.updateVerfuegbar && !updater.neueNotizen.isEmpty {
                    Text(updater.neueNotizen)
                        .font(.callout)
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
                    .foregroundStyle(Theme.akzentText)
            }
            if let m = updater.meldung {
                Text(m)
                    .font(.callout)
                    .foregroundStyle(Theme.gedaempft)
            }
        } header: {
            Text("Updates")
        } footer: {
            Text("Neue Versionen werden auf GitHub gebaut und getestet. Die vorherige Version hebt die App auf, falls du zurück willst. Der Schlüssel braucht nur Leserechte auf das Repository „finanzmappe“ und liegt nur auf diesem Mac.")
        }
    }
}
