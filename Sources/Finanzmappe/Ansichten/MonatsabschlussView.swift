import SwiftUI

/// Welcher Monat abgeschlossen werden soll.
struct AbschlussAuftrag: Identifiable {
    let jahr: Int
    let monat: Int
    var id: String { MonatsEintrag.schluessel(jahr: jahr, monat: monat) }
}

/// Monatsabschluss als kleines Blatt: Nichts abhaken – nur die Kontostände vom Monatsende eintragen.
/// Geöffnet über „Gerade wichtig“, die Checkliste oder den Rücklagen-Check (Notification `.monatAbschliessen`).
struct MonatsabschlussBlatt: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @AppStorage("ruecklagenkontoAn") private var ruecklagenkontoAn = true
    @AppStorage("ruecklagenkontoName") private var kontoName = "Tagesgeld"

    let jahr: Int
    let monat: Int
    @State private var kontostandText = ""
    @State private var tagesgeldText = ""
    @State private var notiz = ""

    private func gueltig(_ text: String) -> Bool {
        text.trimmingCharacters(in: .whitespaces).isEmpty || Zahl.wert(text) != nil
    }

    var body: some View {
        let erwartet = ruecklagenkontoAn ? store.erwartetesTagesgeld(jahr: jahr, monat: monat) : nil
        NavigationStack {
            Form {
                Section {
                    TextField("Girokonto in €", text: $kontostandText, prompt: Text("z. B. 1.250,00"))
                        .multilineTextAlignment(.trailing)
                    if ruecklagenkontoAn {
                        TextField("\(kontoName) in €", text: $tagesgeldText, prompt: Text("z. B. 3.400,00"))
                            .multilineTextAlignment(.trailing)
                        if let erwartet, tagesgeldText.isEmpty {
                            LabeledContent("Erwartet laut Plan") {
                                HStack(spacing: 10) {
                                    Text(erwartet.euro)
                                        .monospacedDigit()
                                    Button("Übernehmen") { tagesgeldText = Zahl.text(erwartet) }
                                }
                            }
                        }
                    }
                    TextField("Notiz", text: $notiz, prompt: Text("optional, z. B. Urlaub oder Reparatur"), axis: .vertical)
                        .lineLimit(1...3)
                } header: {
                    Text("Kontostände am Monatsende")
                } footer: {
                    Text("Mehr ist nicht zu tun – die Abbuchungen kennt die App bereits. Vergisst du den Abschluss, erledigt sie ihn nach \(Store.autoAbschlussTage) Tagen selbst. Ältere Monate änderst du im Verlauf.")
                }
            }
            .formStyle(.grouped)
            .navigationTitle("\(Monate.name(monat)) \(String(jahr)) abschließen")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Abbrechen") { dismiss() }
                        .keyboardShortcut(.cancelAction)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Abschließen") {
                        let e = store.eintrag(jahr: jahr, monat: monat)
                        store.schliesseMonat(jahr: jahr, monat: monat,
                                             kontostand: Zahl.wert(kontostandText),
                                             tagesgeld: ruecklagenkontoAn ? Zahl.wert(tagesgeldText) : e?.tagesgeld,
                                             notiz: notiz.trimmingCharacters(in: .whitespacesAndNewlines))
                        dismiss()
                    }
                    .keyboardShortcut(.defaultAction)
                    .disabled(!gueltig(kontostandText) || !gueltig(tagesgeldText))
                }
            }
        }
        .frame(minWidth: 440, idealWidth: 480, minHeight: 300, idealHeight: 340)
        .onAppear {
            let e = store.eintrag(jahr: jahr, monat: monat)
            kontostandText = e?.kontostand.map { Zahl.text($0) } ?? ""
            tagesgeldText = e?.tagesgeld.map { Zahl.text($0) } ?? ""
            notiz = e?.notiz ?? ""
        }
    }
}
