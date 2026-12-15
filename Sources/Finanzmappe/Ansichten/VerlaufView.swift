import SwiftUI
import Charts

/// „Deine Entwicklung“ als Blatt auf „Heute“ (seit v4.0 kein eigener Reiter mehr).
struct VerlaufBlatt: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            VerlaufView()
            Divider()
            HStack {
                Spacer()
                Button("Fertig") { dismiss() }
                    .keyboardShortcut(.defaultAction)
            }
            .padding(12)
            .background(Theme.hintergrund)
        }
        .frame(minWidth: 860, idealWidth: 960, minHeight: 640, idealHeight: 760)
    }
}

struct VerlaufView: View {
    @Environment(Store.self) private var store
    @AppStorage("ruecklagenkontoName") private var kontoName = "Tagesgeld"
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
            ListenAbschnitt(elemente: Array(e.reversed())) {
                Text("Monate")
                    .font(.headline)
            } zeile: { m in
                Button {
                    bearbeiten = m
                } label: {
                    MonatsZeile(eintrag: m, istAktuell: m.id == aktuell, kontoName: kontoName)
                }
                .buttonStyle(.plain)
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
                        .foregroundStyle(by: .value("Reihe", "Einnahmen"))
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
                "Einnahmen": Theme.einnahmen,
                "Ausgaben": Theme.fixkosten,
                "Sparen": Theme.sparen,
                "Frei": Theme.neutral,
            ])
            .chartLegend(position: .bottom)
            .frame(height: 240)
        }
        .frame(maxWidth: .infinity)
    }

    private func kontostandKarte(_ e: [MonatsEintrag]) -> some View {
        let giro = e.filter { $0.kontostand != nil }
        let tagesgeld = e.filter { $0.tagesgeld != nil }
        return Karte(titel: "Kontostände am Monatsende") {
            if giro.count < 2 && tagesgeld.count < 2 {
                LeerHinweis(text: "Sobald du zwei Monate mit Kontoständen abgeschlossen hast, erscheint hier die Kurve.")
                    .frame(height: 240, alignment: .topLeading)
            } else {
                Chart {
                    ForEach(giro) { m in
                        LineMark(x: .value("Monat", m.datum, unit: .month),
                                 y: .value("Stand", m.kontostand ?? 0))
                            .foregroundStyle(by: .value("Konto", "Girokonto"))
                            .symbol(.circle)
                    }
                    ForEach(tagesgeld) { m in
                        LineMark(x: .value("Monat", m.datum, unit: .month),
                                 y: .value("Stand", m.tagesgeld ?? 0))
                            .foregroundStyle(by: .value("Konto", kontoName))
                            .symbol(.circle)
                    }
                }
                .chartForegroundStyleScale([
                    "Girokonto": Theme.akzentText,
                    kontoName: Theme.ruecklagen,
                ])
                .chartLegend(position: .bottom)
                .frame(height: 240)
            }
        }
        .frame(maxWidth: .infinity)
    }
}

struct MonatsZeile: View {
    let eintrag: MonatsEintrag
    let istAktuell: Bool
    let kontoName: String

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 8) {
                    Text(eintrag.titel)
                        .font(.body.weight(.semibold))
                    if istAktuell {
                        Text("läuft")
                            .font(.caption.weight(.bold))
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
                    .font(.callout)
                    .monospacedDigit()
                    .foregroundStyle(Theme.gedaempft)
                if !eintrag.notiz.isEmpty {
                    Text(eintrag.notiz)
                        .font(.callout)
                        .foregroundStyle(Theme.leise)
                        .lineLimit(1)
                }
            }
            Spacer()
            if eintrag.kontostand != nil || eintrag.tagesgeld != nil {
                HStack(spacing: 18) {
                    if let t = eintrag.tagesgeld {
                        VStack(alignment: .trailing, spacing: 1) {
                            Text(t.euro)
                                .font(.body.weight(.semibold))
                                .monospacedDigit()
                            Text(kontoName)
                                .font(.subheadline)
                                .foregroundStyle(Theme.leise)
                        }
                    }
                    if let k = eintrag.kontostand {
                        VStack(alignment: .trailing, spacing: 1) {
                            Text(k.euro)
                                .font(.body.weight(.semibold))
                                .monospacedDigit()
                            Text("Girokonto")
                                .font(.subheadline)
                                .foregroundStyle(Theme.leise)
                        }
                    }
                }
            } else if !istAktuell {
                Text("Kontostand fehlt")
                    .font(.callout.weight(.semibold))
                    .foregroundStyle(Theme.akzentText)
            }
        }
        .padding(.vertical, 9)
        .padding(.horizontal, 14)
        .contentShape(Rectangle())
        .hoverHervorhebung()
    }
}

struct MonatEditor: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var eintrag: MonatsEintrag
    @State private var kontostandText: String
    @State private var tagesgeldText: String
    @State private var loeschenBestaetigen = false
    @AppStorage("ruecklagenkontoAn") private var ruecklagenkontoAn = true
    @AppStorage("ruecklagenkontoName") private var kontoName = "Tagesgeld"

    init(eintrag: MonatsEintrag) {
        _eintrag = State(initialValue: eintrag)
        _kontostandText = State(initialValue: eintrag.kontostand.map { Zahl.text($0) } ?? "")
        _tagesgeldText = State(initialValue: eintrag.tagesgeld.map { Zahl.text($0) } ?? "")
    }

    private func gueltig(_ t: String) -> Bool {
        t.trimmingCharacters(in: .whitespaces).isEmpty || Zahl.wert(t) != nil
    }

    private var eingabeGueltig: Bool {
        gueltig(kontostandText) && gueltig(tagesgeldText)
    }

    /// Wie der Stand oben zustande kam – und dass Ändern nichts neu verteilt.
    private func abschlussErklaerung(_ info: AbschlussInfo) -> String {
        var saetze: [String] = []
        if info.jetzt != nil {
            saetze.append(info.genau
                ? "Daraus hat die App den Stand am Monatsende mit dem Kontoauszug genau zurückgerechnet."
                : "Daraus hat die App den Stand am Monatsende nach Plan geschätzt.")
        }
        if !info.umgebucht.isEmpty {
            saetze.append("Die Umbuchungen sind schon bei deinen Zielen mitgezählt. Änderst du oben einen Kontostand, wird nichts neu verteilt.")
        }
        return saetze.joined(separator: " ")
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    LabeledContent("Einnahmen", value: eintrag.einnahmen.euro)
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
                    TextField("Girokonto in €", text: $kontostandText, prompt: Text("optional"))
                        .multilineTextAlignment(.trailing)
                    if ruecklagenkontoAn {
                        TextField("\(kontoName) in €", text: $tagesgeldText, prompt: Text("optional"))
                            .multilineTextAlignment(.trailing)
                    }
                    TextField("Notiz", text: $eintrag.notiz, prompt: Text("z. B. Urlaub oder Reparatur"), axis: .vertical)
                        .lineLimit(1...4)
                } header: {
                    Text("Tatsächlich")
                } footer: {
                    Text("Kontostände vom Monatsende. Mit einem Kontostand gilt ein vergangener Monat als abgeschlossen.")
                }
                if let info = eintrag.abschlussInfo {
                    Section {
                        if let jetzt = info.jetzt {
                            LabeledContent("Girokonto laut Banking", value: jetzt.euro)
                        }
                        if let gehalt = info.gehalt {
                            LabeledContent("Gehalt herausgerechnet", value: "− " + gehalt.euro)
                        }
                        ForEach(Array(info.umgebucht.enumerated()), id: \.offset) { _, t in
                            LabeledContent("Umgebucht auf \(t.name)", value: t.betrag.euroGerundet)
                        }
                    } header: {
                        Text("Beim Abschluss am \(Tage.text(info.tag))")
                    } footer: {
                        Text(abschlussErklaerung(info))
                    }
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
                        if ruecklagenkontoAn { e.tagesgeld = Zahl.wert(tagesgeldText) }
                        e.notiz = e.notiz.trimmingCharacters(in: .whitespacesAndNewlines)
                        // Nichts abzuhaken: Wer für einen vergangenen Monat einen Stand einträgt, hat ihn abgeschlossen.
                        if e.id < MonatsEintrag.schluessel(fuer: Date()), e.kontostand != nil || e.tagesgeld != nil {
                            e.abgeschlossen = true
                            e.automatisch = false
                        }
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
