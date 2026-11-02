import SwiftUI
import AppKit
import UniformTypeIdentifiers

/// Kontoauszug (CSV aus dem Online-Banking) per Knopf oder Hineinziehen einlesen –
/// im Monatsabschluss und in „Was ist übrig?“. Die Umsätze landen gleich in der Finanzmappe (⌘Z-fähig).
struct KontoauszugFeld: View {
    @Environment(Store.self) private var store
    @Binding var auszug: Kontoauszug?
    @State private var fehler: String?
    @State private var zielt = false

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: auszug == nil ? "tray.and.arrow.down" : "checkmark.circle.fill")
                .font(.system(size: 22))
                .foregroundStyle(auszug == nil ? (zielt ? Theme.akzentText : Theme.gedaempft) : Theme.einnahmen)
            VStack(alignment: .leading, spacing: 2) {
                if let a = auszug {
                    Text("Kontoauszug bis \(Tage.text(a.bis, mitJahr: true)) eingelesen")
                    Text("\(a.umsaetze.count) Umsätze ab \(Tage.text(a.von, mitJahr: true))")
                        .font(.system(size: 11))
                        .foregroundStyle(Theme.gedaempft)
                } else {
                    Text(zielt ? "Loslassen zum Einlesen" : "CSV-Datei hier in dieses Feld ziehen")
                        .fontWeight(.medium)
                    Text(fehler ?? "oder rechts auf „Datei auswählen …“ klicken. Sparkasse: Umsätze → Exportieren → Excel (CSV-CAMT V2)")
                        .font(.system(size: 11))
                        .foregroundStyle(fehler == nil ? Theme.gedaempft : Theme.fehler)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 8)
            Button(auszug == nil ? "Datei auswählen …" : "Andere Datei …") {
                if let url = KontoauszugImport.datei() { lies(url) }
            }
        }
        .padding(auszug == nil ? 14 : 6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(zielt ? Theme.akzent.opacity(0.18) : Color.clear,
                    in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay {
            // Gestrichelter Rahmen: zeigt deutlich, wohin die Datei gezogen wird.
            if auszug == nil {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(zielt ? Theme.akzentText : Theme.leise,
                                  style: StrokeStyle(lineWidth: zielt ? 2 : 1.5, dash: [6, 4]))
            }
        }
        .contentShape(Rectangle())
        .dropDestination(for: URL.self) { urls, _ in
            guard let url = urls.first else { return false }
            lies(url)
            return true
        } isTargeted: { zielt = $0 }
    }

    private func lies(_ url: URL) {
        do {
            auszug = try store.liesKontoauszug(von: url)
            fehler = nil
        } catch {
            fehler = error.localizedDescription
        }
    }
}

enum KontoauszugImport {
    static let typen: [UTType] = [.commaSeparatedText, .plainText, .text]

    /// Datei auswählen.
    @MainActor
    static func datei() -> URL? {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = typen
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.message = "Kontoauszug als CSV – bei der Sparkasse: Umsätze → Exportieren → Excel (CSV-CAMT V2)"
        panel.prompt = "Einlesen"
        guard panel.runModal() == .OK else { return nil }
        return panel.url
    }

    /// Einlesen außerhalb eines Blatts (Menü, Einstellungen, ins Fenster gezogen) – meldet das Ergebnis.
    @MainActor
    static func einlesen(_ url: URL, store: Store) {
        do {
            let a = try store.liesKontoauszug(von: url)
            store.meldung = store.zusammenfassung(a) + " Was dabei auffällt, steht in der Übersicht unter „Gerade wichtig“."
        } catch {
            store.meldung = "Kontoauszug: " + error.localizedDescription
        }
    }

    @MainActor
    static func waehlen(store: Store) {
        if let url = datei() { einlesen(url, store: store) }
    }
}
