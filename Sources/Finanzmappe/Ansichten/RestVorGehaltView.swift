import SwiftUI

/// Kurz vor dem Gehalt: Girokonto-Stand eintragen, die App zeigt, was über dem Puffer liegt,
/// und verteilt es auf die Ziele (und die Geldanlage). „Umgebucht ✓“ zählt es bei den Zielen dazu.
struct RestVorGehaltBlatt: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @AppStorage("ruecklagenkontoAn") private var ruecklagenkontoAn = true
    @AppStorage("girokontoPuffer") private var puffer = 0.0
    @AppStorage("restVorGehaltErledigt") private var erledigt = ""
    @State private var giroText = ""

    var body: some View {
        let jetzt = Monate.aktuellerIndex()
        let vorGehalt = store.vorDemGehalt(mitRuecklagenkonto: ruecklagenkontoAn)
        let rest: Double? = {
            guard let v = vorGehalt, let giro = Zahl.wert(giroText) else { return nil }
            return v.rest(girokonto: giro, puffer: puffer)
        }()
        let teile: [MehrSparen] = {
            guard let r = rest, r >= AppDaten.restMindestbetrag else { return [] }
            return store.daten.verteileMehr(r, ab: jetzt + 1, jetzt: jetzt, einmalig: true)
        }()
        NavigationStack {
            Form {
                Section {
                    TextField("Girokonto jetzt in €", text: $giroText, prompt: Text("z. B. 1.250,00"))
                        .multilineTextAlignment(.trailing)
                    if let v = vorGehalt {
                        LabeledContent("Geht bis zum Gehalt noch ab", value: (-v.abbuchungen).euro)
                        LabeledContent("Alltag bis dahin", value: (-v.alltag).euro)
                    }
                    LabeledContent("Dein Puffer", value: (-puffer).euro)
                } header: {
                    Text(vorGehalt.map { "Bevor am \($0.datumText) das Gehalt kommt" } ?? "Vor dem Gehalt")
                } footer: {
                    Text("Den Stand siehst du in deiner Banking-App – das neue Gehalt darf noch nicht drauf sein.")
                }
                if let r = rest {
                    Section {
                        if teile.isEmpty {
                            Text(r >= AppDaten.restMindestbetrag
                                 ? "Kein Ziel und keine Sparrate gefunden, in die der Rest passt."
                                 : "Diesmal bleibt nichts über dem Puffer – auch gut.")
                                .foregroundStyle(Theme.gedaempft)
                        } else {
                            ForEach(Array(teile.enumerated()), id: \.offset) { _, m in
                                LabeledContent(m.name, value: m.betrag.euroGerundet)
                            }
                        }
                    } header: {
                        Text("Übrig: \(r.euroGerundet)")
                    } footer: {
                        if !teile.isEmpty {
                            Text("Überweise die Beträge, dann „Umgebucht ✓“ – die App zählt sie bei deinen Zielen dazu. ⌘Z macht es rückgängig.")
                        }
                    }
                }
            }
            .formStyle(.grouped)
            .navigationTitle("Was ist übrig?")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Abbrechen") { dismiss() }
                        .keyboardShortcut(.cancelAction)
                }
                ToolbarItem(placement: .confirmationAction) {
                    if teile.isEmpty {
                        Button("Fertig") {
                            erledigt = vorGehalt?.schluessel ?? erledigt
                            dismiss()
                        }
                        .keyboardShortcut(.defaultAction)
                        .disabled(rest == nil)
                    } else {
                        Button("Umgebucht ✓") {
                            store.bucheRestUm(teile)
                            erledigt = vorGehalt?.schluessel ?? erledigt
                            dismiss()
                        }
                        .keyboardShortcut(.defaultAction)
                    }
                }
            }
        }
        .frame(minWidth: 440, idealWidth: 480, minHeight: 420, idealHeight: 480)
    }
}
