import SwiftUI
import Charts

struct VerlaufView: View {
    @Environment(Store.self) private var store
    @State private var bearbeiten: MonatsEintrag?

    private var eintraege: [MonatsEintrag] {
        store.daten.verlauf.sorted { $0.id < $1.id }
    }

    var body: some View {
        let e = eintraege
        let aktuell = MonatsEintrag.schluessel(fuer: Date())
        Seite(kopf: "Verlauf", titel: "Deine Entwicklung") {
            if e.count < 2 {
                Karte {
                    LeerHinweis(text: "Der Verlauf füllt sich von selbst: Jeden Monat hält die App den Stand deiner Planung fest. Schließ deine Monate ab, dann siehst du hier auch deinen echten Kontostand.")
                }
            } else {
                HStack(alignment: .top, spacing: 18) {
                    planKarte(e)
                    kontostandKarte(e)
                }
            }
            Karte(titel: "Monate") {
                ForEach(Array(e.reversed())) { m in
                    Button {
                        bearbeiten = m
                    } label: {
                        MonatsZeile(eintrag: m, istAktuell: m.id == aktuell)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .sheet(item: $bearbeiten) { m in
            MonatEditor(eintrag: m)
        }
    }

    private func planKarte(_ e: [MonatsEintrag]) -> some View {
        Karte(titel: "Planung pro Monat") {
            Chart {
                ForEach(e) { m in
                    LineMark(x: .value("Monat", m.datum, unit: .month), y: .value("Betrag", m.einnahmen))
                        .foregroundStyle(by: .value("Reihe", "Einkünfte"))
                        .symbol(.circle)
                    LineMark(x: .value("Monat", m.datum, unit: .month), y: .value("Betrag", m.ausgaben))
                        .foregroundStyle(by: .value("Reihe", "Ausgaben"))
                        .symbol(.circle)
                    LineMark(x: .value("Monat", m.datum, unit: .month), y: .value("Betrag", m.sparen))
                        .foregroundStyle(by: .value("Reihe", "Sparen"))
                        .symbol(.circle)
                    LineMark(x: .value("Monat", m.datum, unit: .month), y: .value("Betrag", m.frei))
                        .foregroundStyle(by: .value("Reihe", "Frei"))
                        .symbol(.circle)
                }
            }
            .chartForegroundStyleScale([
                "Einkünfte": Theme.einnahmen,
                "Ausgaben": Theme.fixkosten,
                "Sparen": Theme.sparen,
                "Frei": Theme.akzentText,
            ])
            .chartLegend(position: .bottom)
            .frame(height: 240)
        }
        .frame(maxWidth: .infinity)
    }

    private func kontostandKarte(_ e: [MonatsEintrag]) -> some View {
        let mitStand = e.filter { $0.kontostand != nil }
        return Karte(titel: "Kontostand am Monatsende") {
            if mitStand.count < 2 {
                LeerHinweis(text: "Sobald du zwei Monate mit Kontostand abgeschlossen hast, erscheint hier die Kurve.")
                    .frame(height: 240, alignment: .topLeading)
            } else {
                Chart(mitStand) { m in
                    AreaMark(x: .value("Monat", m.datum, unit: .month),
                             y: .value("Kontostand", m.kontostand ?? 0))
                        .foregroundStyle(LinearGradient(colors: [Theme.akzentText.opacity(0.3), Theme.akzentText.opacity(0.02)],
                                                        startPoint: .top, endPoint: .bottom))
                    LineMark(x: .value("Monat", m.datum, unit: .month),
                             y: .value("Kontostand", m.kontostand ?? 0))
                        .foregroundStyle(Theme.akzentText)
                        .symbol(.circle)
                }
                .frame(height: 240)
            }
        }
        .frame(maxWidth: .infinity)
    }
}

private struct MonatsZeile: View {
    let eintrag: MonatsEintrag
    let istAktuell: Bool

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 8) {
                    Text(eintrag.titel)
                        .font(.system(size: 14, weight: .semibold))
                    if istAktuell {
                        Text("läuft")
                            .font(.system(size: 10, weight: .bold))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .foregroundStyle(Theme.aufAkzent)
                            .background(Theme.akzent, in: Capsule())
                    } else if eintrag.abgeschlossen {
                        Image(systemName: "checkmark.seal.fill")
                            .foregroundStyle(Theme.akzentText)
                    }
                }
                Text("Frei \(eintrag.frei.euro) · Sparen \(eintrag.sparen.euro)")
                    .font(.system(size: 12))
                    .monospacedDigit()
                    .foregroundStyle(Theme.gedaempft)
                if !eintrag.notiz.isEmpty {
                    Text(eintrag.notiz)
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.leise)
                        .lineLimit(1)
                }
            }
            Spacer()
            if let k = eintrag.kontostand {
                VStack(alignment: .trailing, spacing: 1) {
                    Text(k.euro)
                        .font(.system(size: 14, weight: .semibold))
                        .monospacedDigit()
                    Text("Kontostand")
                        .font(.system(size: 11))
                        .foregroundStyle(Theme.leise)
                }
            } else if !istAktuell {
                Text("Kontostand eintragen")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Theme.akzentText)
            }
        }
        .padding(.vertical, 10)
        .padding(.horizontal, 14)
        .background(Theme.flaeche2.opacity(0.6), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .contentShape(Rectangle())
    }
}

struct MonatEditor: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var eintrag: MonatsEintrag
    @State private var kontostandText: String
    @State private var loeschenBestaetigen = false

    init(eintrag: MonatsEintrag) {
        _eintrag = State(initialValue: eintrag)
        _kontostandText = State(initialValue: eintrag.kontostand.map { Zahl.text($0) } ?? "")
    }

    private var eingabeGueltig: Bool {
        kontostandText.trimmingCharacters(in: .whitespaces).isEmpty || Zahl.wert(kontostandText) != nil
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    LabeledContent("Einkünfte", value: eintrag.einnahmen.euro)
                    LabeledContent("Fixkosten", value: eintrag.fixkosten.euro)
                    LabeledContent("Rücklagen", value: eintrag.ruecklagen.euro)
                    LabeledContent("Sparen", value: eintrag.sparen.euro)
                    LabeledContent("Frei verfügbar") {
                        Text(eintrag.frei.euro).fontWeight(.semibold)
                    }
                } header: {
                    Text("Geplant")
                } footer: {
                    Text("Diese Werte übernimmt die App automatisch aus deinen Posten.")
                }
                Section {
                    TextField("Kontostand in €", text: $kontostandText, prompt: Text("optional"))
                        .multilineTextAlignment(.trailing)
                    TextField("Notiz", text: $eintrag.notiz, prompt: Text("z. B. Urlaub oder Reparatur"), axis: .vertical)
                        .lineLimit(1...4)
                    Toggle("Monat abgeschlossen", isOn: $eintrag.abgeschlossen)
                } header: {
                    Text("Tatsächlich")
                }
                Section {
                    Button("Monat aus dem Verlauf löschen", role: .destructive) {
                        loeschenBestaetigen = true
                    }
                }
            }
            .formStyle(.grouped)
            .navigationTitle(eintrag.titel)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Abbrechen") { dismiss() }
                        .keyboardShortcut(.cancelAction)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Sichern") {
                        var e = eintrag
                        e.kontostand = Zahl.wert(kontostandText)
                        e.notiz = e.notiz.trimmingCharacters(in: .whitespacesAndNewlines)
                        store.speichere(e)
                        dismiss()
                    }
                    .keyboardShortcut(.defaultAction)
                    .disabled(!eingabeGueltig)
                }
            }
            .confirmationDialog("\(eintrag.titel) aus dem Verlauf löschen?",
                                isPresented: $loeschenBestaetigen,
                                titleVisibility: .visible) {
                Button("Löschen", role: .destructive) {
                    store.loesche(eintrag)
                    dismiss()
                }
            }
        }
        .frame(minWidth: 460, idealWidth: 500, minHeight: 520, idealHeight: 580)
    }
}
