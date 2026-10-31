import SwiftUI

/// Einmal im Jahr alle Abos durchgehen: behalten oder kündigen.
/// Gekündigtes endet zum nächsten möglichen Termin – sonst ist nichts zu tun.
struct AboCheckBlatt: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @AppStorage("aboCheckAm") private var aboCheckAm = ""

    @State private var kuendigen: Set<UUID> = []

    var body: some View {
        let jetzt = Monate.aktuellerIndex()
        let abos = store.daten.posten.laufendeAbos(jetzt: jetzt)
        let summe = abos.reduce(0.0) { $0 + $1.jahresbetrag }
        let ersparnis = abos.filter { kuendigen.contains($0.id) }.reduce(0.0) { $0 + $1.jahresbetrag }
        NavigationStack {
            Form {
                Section {
                    ForEach(abos) { p in
                        HStack(spacing: 12) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(p.anzeigeName)
                                Text(betragText(p))
                                    .font(.caption)
                                    .monospacedDigit()
                                    .foregroundStyle(.secondary)
                                if kuendigen.contains(p.id) {
                                    Text("Letzte Zahlung im \(Monate.titel(index: p.letzterMonatNachKuendigung(ab: jetzt)))")
                                        .font(.caption)
                                        .foregroundStyle(Theme.ruecklagen)
                                }
                            }
                            Spacer()
                            Picker("", selection: auswahl(p.id)) {
                                Text("Behalten").tag(false)
                                Text("Kündigen").tag(true)
                            }
                            .pickerStyle(.segmented)
                            .labelsHidden()
                            .fixedSize()
                        }
                    }
                } header: {
                    Text("Zusammen \(summe.euro) im Jahr")
                } footer: {
                    if ersparnis > 0 {
                        Text("Du sparst \(ersparnis.euro) im Jahr. Kündige beim Anbieter – die App rechnet ab dem Ende nicht mehr damit.")
                    } else {
                        Text("Nutzt du alles noch regelmäßig? Was du hier auf „Kündigen“ stellst, endet zum nächsten möglichen Termin. In einem Jahr fragt die App wieder.")
                    }
                }
            }
            .formStyle(.grouped)
            .navigationTitle("Abo-Check")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Abbrechen") { dismiss() }
                        .keyboardShortcut(.cancelAction)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Fertig") {
                        store.kuendige(abos.filter { kuendigen.contains($0.id) })
                        let h = Monate.heute()
                        aboCheckAm = Monate.schluessel(jahr: h.jahr, monat: h.monat)
                        dismiss()
                    }
                    .keyboardShortcut(.defaultAction)
                }
            }
        }
        .frame(minWidth: 480, idealWidth: 540, minHeight: 420, idealHeight: 560)
    }

    private func auswahl(_ id: UUID) -> Binding<Bool> {
        Binding(get: { kuendigen.contains(id) },
                set: { an in
                    if an { kuendigen.insert(id) } else { kuendigen.remove(id) }
                })
    }

    private func betragText(_ p: Posten) -> String {
        if p.rhythmus == .monatlich {
            return "\(p.betrag.euro) im Monat · \(p.jahresbetrag.euro) im Jahr"
        }
        return "\(p.betrag.euro) \(p.rhythmus.kurz) · \(p.jahresbetrag.euro) im Jahr"
    }
}
