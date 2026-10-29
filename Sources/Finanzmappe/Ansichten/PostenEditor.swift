import SwiftUI

struct PostenEditor: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var posten: Posten
    @State private var betragText: String
    @State private var loeschenBestaetigen = false
    let istNeu: Bool

    init(posten: Posten, istNeu: Bool) {
        _posten = State(initialValue: posten)
        _betragText = State(initialValue: posten.betrag == 0 ? "" : Zahl.text(posten.betrag))
        self.istNeu = istNeu
    }

    private var betrag: Double? { Zahl.wert(betragText) }

    private var kannSichern: Bool {
        !posten.name.trimmingCharacters(in: .whitespaces).isEmpty && betrag != nil
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Bezeichnung", text: $posten.name, prompt: Text("z. B. Handyvertrag"))
                    Picker("Art", selection: $posten.art) {
                        ForEach(PostenArt.allCases) { a in
                            Text(a.einzahl).tag(a)
                        }
                    }
                    Picker("Kategorie", selection: $posten.kategorie) {
                        ForEach(Kategorie.allCases) { k in
                            Label(k.titel, systemImage: k.symbol).tag(k)
                        }
                    }
                }

                Section {
                    TextField("Betrag in €", text: $betragText, prompt: Text("0,00"))
                        .multilineTextAlignment(.trailing)
                    Picker("Rhythmus", selection: $posten.rhythmus) {
                        ForEach(Rhythmus.allCases) { r in
                            Text(r.titel.capitalized).tag(r)
                        }
                    }
                    if posten.rhythmus != .monatlich {
                        Picker(posten.rhythmus == .jaehrlich ? "Fällig im" : "Erstmals fällig im",
                               selection: $posten.monat) {
                            Text("nicht festgelegt").tag(Int?.none)
                            ForEach(1...12, id: \.self) { m in
                                Text(Monate.name(m)).tag(Int?.some(m))
                            }
                        }
                    }
                    Picker(posten.rhythmus == .monatlich ? "Abbuchung am" : "Tag", selection: $posten.tag) {
                        Text("ohne festen Tag").tag(Int?.none)
                        ForEach(1...31, id: \.self) { d in
                            Text("\(String(d)).").tag(Int?.some(d))
                        }
                    }
                } header: {
                    Text("Betrag & Fälligkeit")
                } footer: {
                    if posten.rhythmus != .monatlich {
                        Text("Gib den tatsächlichen Betrag pro Zahlung ein – die App rechnet ihn automatisch auf den Monat um.")
                    }
                }

                if posten.rhythmus != .monatlich, let betrag {
                    Section("Umgerechnet") {
                        LabeledContent("Pro Monat zurücklegen") {
                            Text((betrag / Double(posten.rhythmus.monate)).euro)
                                .fontWeight(.semibold)
                                .monospacedDigit()
                        }
                        LabeledContent("Pro Jahr", value: (betrag * 12 / Double(posten.rhythmus.monate)).euro)
                        if !posten.faelligeMonate.isEmpty {
                            LabeledContent("Zahlungsmonate",
                                           value: posten.faelligeMonate.map { Monate.kurz($0) }.joined(separator: ", "))
                        }
                    }
                }

                Section {
                    Toggle("In Berechnung einbeziehen", isOn: $posten.aktiv)
                    TextField("Notiz", text: $posten.notiz, prompt: Text("optional"), axis: .vertical)
                        .lineLimit(1...4)
                } footer: {
                    Text("Ausgeschaltete Posten (z. B. pausierte Abos) bleiben gespeichert, zählen aber nicht mit.")
                }

                if !istNeu {
                    Section {
                        Button("Posten löschen", role: .destructive) {
                            loeschenBestaetigen = true
                        }
                    }
                }
            }
            .formStyle(.grouped)
            .navigationTitle(istNeu ? "Neuer Posten" : "Posten bearbeiten")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Abbrechen") { dismiss() }
                        .keyboardShortcut(.cancelAction)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Sichern") { sichern() }
                        .keyboardShortcut(.defaultAction)
                        .disabled(!kannSichern)
                }
            }
            .onChange(of: posten.rhythmus) { _, neu in
                if neu != .monatlich && posten.monat == nil {
                    posten.monat = Monate.heute().monat
                }
            }
            .confirmationDialog("„\(posten.name)“ löschen?",
                                isPresented: $loeschenBestaetigen,
                                titleVisibility: .visible) {
                Button("Löschen", role: .destructive) {
                    store.loesche(posten)
                    dismiss()
                }
            }
        }
        .frame(minWidth: 480, idealWidth: 520, minHeight: 560, idealHeight: 640)
    }

    private func sichern() {
        guard let betrag else { return }
        var p = posten
        p.betrag = betrag
        store.speichere(p.bereinigt)
        dismiss()
    }
}
