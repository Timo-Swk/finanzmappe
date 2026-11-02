import SwiftUI

/// Kurz vor dem Gehalt – der eine Kontostand im Monat: Girokonto eintragen (Tagesgeld per Klick aus dem Plan),
/// die App zeigt, was über dem Puffer liegt, verteilt es auf die Ziele (und die Geldanlage) und schließt
/// den Monat gleich mit ab. Der Stand wird dafür aufs Monatsende umgerechnet.
struct RestVorGehaltBlatt: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @AppStorage("ruecklagenkontoAn") private var ruecklagenkontoAn = true
    @AppStorage("ruecklagenkontoName") private var kontoName = "Tagesgeld"
    @AppStorage("girokontoPuffer") private var puffer = 0.0
    @AppStorage("restVorGehaltErledigt") private var erledigt = ""
    @State private var giroText = ""
    @State private var tagesgeldText = ""
    @State private var auszug: Kontoauszug?

    var body: some View {
        let jetzt = Monate.aktuellerIndex()
        let vorGehalt = store.vorDemGehalt(mitRuecklagenkonto: ruecklagenkontoAn)
        let giro = Zahl.wert(giroText)
        // Ist das Gehalt laut Kontoauszug schon da (z. B. vor einem Wochenende), rechnet die App es heraus.
        let gehaltDa: Umsatz? = auszug.flatMap { a in
            store.daten.gehaltImAuszug(a.umsaetze, von: Tage.heute() - 10, bis: a.bis)
        }
        let standVorGehalt: Double? = {
            guard let g = gehaltDa, let a = auszug, let giro else { return nil }
            return AuszugRueckrechnung(auszug: a).standVor(g, jetzt: giro)
        }()
        let rest: Double? = {
            guard let v = vorGehalt, let giro else { return nil }
            if let vor = standVorGehalt { return max(((vor - puffer) / 10).rounded(.down) * 10, 0) }
            return v.rest(girokonto: giro, puffer: puffer)
        }()
        let teile: [MehrSparen] = {
            guard let r = rest, r >= AppDaten.restMindestbetrag else { return [] }
            return store.daten.verteileMehr(r, ab: jetzt + 1, jetzt: jetzt, einmalig: true)
        }()
        let summe = teile.reduce(0.0) { $0 + $1.betrag }
        let abschluss = vorGehalt.map { Monate.ausIndex($0.abschlussIndex) }
        let erwartet = ruecklagenkontoAn ? abschluss.flatMap { store.erwartetesTagesgeld(jahr: $0.jahr, monat: $0.monat) } : nil
        NavigationStack {
            Form {
                Section {
                    KontoauszugFeld(auszug: $auszug)
                } footer: {
                    Text("Optional: Die App gleicht die Umsätze mit deinen Posten ab – und rechnet das Gehalt heraus, falls es schon da ist.")
                }
                Section {
                    TextField("Girokonto jetzt in €", text: $giroText, prompt: Text("z. B. 1.250,00"))
                        .multilineTextAlignment(.trailing)
                    if let g = gehaltDa {
                        LabeledContent("Gehalt schon da (\(Tage.text(g.tagNummer)))", value: "− " + g.betrag.euro)
                        if let vor = standVorGehalt {
                            LabeledContent("Stand kurz davor", value: vor.euro)
                        }
                    } else if let v = vorGehalt {
                        LabeledContent("Geht bis zum Gehalt noch ab", value: (-v.abbuchungen).euro)
                        LabeledContent("Alltag bis dahin", value: (-v.alltag).euro)
                    }
                    LabeledContent("Dein Puffer", value: (-puffer).euro)
                } header: {
                    Text(vorGehalt.map { "Bevor am \($0.datumText) das Gehalt kommt" } ?? "Vor dem Gehalt")
                } footer: {
                    Text(gehaltDa != nil
                         ? "Das Gehalt ist laut Kontoauszug schon eingegangen – die App rechnet es und alles danach heraus."
                         : "Den Stand siehst du in deiner Banking-App – das neue Gehalt darf noch nicht drauf sein.")
                }
                if ruecklagenkontoAn {
                    Section {
                        TextField("\(kontoName) in €", text: $tagesgeldText, prompt: Text("optional"))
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
                        if let v = vorGehalt, let giro, let a = abschluss {
                            Text((teile.isEmpty ? "" : "Überweise die Beträge, dann „Umgebucht ✓“ – die App zählt sie bei deinen Zielen dazu. ")
                                 + "Damit ist auch der \(Monate.name(a.monat)) abgeschlossen; als Stand am Monatsende rechnet die App mit \(monatsende(v, giro: giro, umgebucht: summe, gehaltDa: gehaltDa != nil).euroGerundet). ⌘Z macht es rückgängig.")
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
                    Button(teile.isEmpty ? "Abschließen" : "Umgebucht ✓") {
                        guard let v = vorGehalt, let giro else { return }
                        store.abschlussVorGehalt(monatIndex: v.abschlussIndex,
                                                 kontostand: monatsende(v, giro: giro, umgebucht: summe, gehaltDa: gehaltDa != nil),
                                                 tagesgeld: Zahl.wert(tagesgeldText), teile: teile)
                        erledigt = v.schluessel
                        dismiss()
                    }
                    .keyboardShortcut(.defaultAction)
                    .disabled(vorGehalt == nil || giro == nil || !gueltig(tagesgeldText))
                }
            }
        }
        .frame(minWidth: 460, idealWidth: 500, minHeight: 500, idealHeight: 640)
    }

    /// Stand am Ende des Abschlussmonats. Ist das Gehalt schon da, rechnet der Kontoauszug genau zurück
    /// (bzw. zählt der heutige Stand, wenn der Monat noch läuft) – sonst wie bisher nach Plan.
    private func monatsende(_ v: VorDemGehalt, giro: Double, umgebucht: Double, gehaltDa: Bool) -> Double {
        guard gehaltDa, let a = auszug else { return v.monatsende(girokonto: giro, umgebucht: umgebucht) }
        if v.abschlussIndex < v.heuteIndex,
           let s = AuszugRueckrechnung(auszug: a).stand(jetzt: giro, amEndeVon: Tage.monatsende(v.abschlussIndex)) {
            return s
        }
        return Zahl.cent(giro - umgebucht)
    }

    private func gueltig(_ text: String) -> Bool {
        text.trimmingCharacters(in: .whitespaces).isEmpty || Zahl.wert(text) != nil
    }
}
