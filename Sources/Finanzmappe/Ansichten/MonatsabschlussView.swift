import SwiftUI

/// Welcher Monat abgeschlossen werden soll.
struct AbschlussAuftrag: Identifiable {
    let jahr: Int
    let monat: Int
    var id: String { MonatsEintrag.schluessel(jahr: jahr, monat: monat) }
}

/// Monatsabschluss als kleines Blatt: Nichts abhaken – nur die Kontostände vom Monatsende eintragen.
/// Geöffnet über „Gerade wichtig“, die Checkliste oder den Rücklagen-Check (Notification `.monatAbschliessen`).
///
/// Mit Kontoauszug (CSV) reicht der Stand, den das Banking gerade zeigt: Die App rechnet aufs Monatsende zurück.
/// Ist das Gehalt schon da, rechnet sie auch den Stand kurz davor aus und verteilt (mit Puffer) wie
/// „Was ist übrig?“ den Rest über dem Puffer auf die Ziele.
struct MonatsabschlussBlatt: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @AppStorage("ruecklagenkontoAn") private var ruecklagenkontoAn = true
    @AppStorage("ruecklagenkontoName") private var kontoName = "Tagesgeld"
    @AppStorage("girokontoPuffer") private var puffer = 0.0
    @AppStorage("restVorGehaltErledigt") private var restErledigt = ""

    let jahr: Int
    let monat: Int
    @State private var kontostandText = ""
    @State private var tagesgeldText = ""
    @State private var notiz = ""
    @State private var auszug: Kontoauszug?
    @State private var jetztText = ""

    private func gueltig(_ text: String) -> Bool {
        text.trimmingCharacters(in: .whitespaces).isEmpty || Zahl.wert(text) != nil
    }

    /// Alles, was sich aus Kontoauszug + Stand jetzt ergibt.
    private struct Rechnung {
        var monatsende: Double?
        var gehalt: Umsatz?
        var vorGehalt: Double?
        var rest: Double?
        var teile: [MehrSparen] = []
        var summe: Double { teile.reduce(0.0) { $0 + $1.betrag } }
    }

    private func rechnung() -> Rechnung {
        var r = Rechnung()
        guard let a = auszug else { return r }
        let index = Monate.index(jahr: jahr, monat: monat)
        let ende = Tage.monatsende(index)
        let heute = Tage.heute()
        let rueck = AuszugRueckrechnung(auszug: a)
        r.gehalt = store.daten.gehaltImAuszug(a.umsaetze, von: Tage.monatsanfang(index) + 19,
                                              bis: min(Tage.monatsanfang(index + 1) + 9, a.bis))
        guard let jetzt = Zahl.wert(jetztText) else { return r }
        r.monatsende = ende >= heute ? jetzt : rueck.stand(jetzt: jetzt, amEndeVon: ende)
        if let g = r.gehalt { r.vorGehalt = rueck.standVor(g, jetzt: jetzt) }
        if puffer > 0, let g = r.gehalt, let vor = r.vorGehalt, r.monatsende != nil,
           !AppDaten.schonErledigt(restErledigt, nahe: g.tagNummer) {
            let rest = max(((vor - puffer) / 10).rounded(.down) * 10, 0)
            r.rest = rest
            if rest >= AppDaten.restMindestbetrag {
                let jetztIndex = Monate.aktuellerIndex()
                r.teile = store.daten.verteileMehr(rest, ab: jetztIndex + 1, jetzt: jetztIndex, einmalig: true)
            }
        }
        return r
    }

    var body: some View {
        let erwartet = ruecklagenkontoAn ? store.erwartetesTagesgeld(jahr: jahr, monat: monat) : nil
        let r = rechnung()
        let ende = Tage.monatsende(Monate.index(jahr: jahr, monat: monat))
        NavigationStack {
            Form {
                Section {
                    KontoauszugFeld(auszug: $auszug)
                } footer: {
                    Text(auszug == nil
                         ? "Optional: Mit dem Kontoauszug reicht der Stand, den dein Banking gerade zeigt. Die App rechnet aufs Monatsende zurück, findet dein Gehalt und gleicht die Umsätze mit deinen Posten ab."
                         : "Die Umsätze sind übernommen. Was dabei auffällt, steht danach unter „Gerade wichtig“.")
                }
                Section {
                    if auszug != nil {
                        TextField("Girokonto jetzt in €", text: $jetztText, prompt: Text("Stand laut Banking-App"))
                            .multilineTextAlignment(.trailing)
                        if let m = r.monatsende {
                            LabeledContent(ende >= Tage.heute() ? "Stand heute" : "Am \(Tage.text(ende)) (zurückgerechnet)") {
                                Text(m.euro).monospacedDigit()
                            }
                        } else if Zahl.wert(jetztText) != nil {
                            Text("Der Kontoauszug reicht nicht bis zum Monatsende zurück – trag den Stand vom \(Tage.text(ende)) bitte selbst ein.")
                                .font(.system(size: 12))
                                .foregroundStyle(Theme.gedaempft)
                            TextField("Girokonto am Monatsende in €", text: $kontostandText, prompt: Text("z. B. 1.250,00"))
                                .multilineTextAlignment(.trailing)
                        }
                    } else {
                        TextField("Girokonto in €", text: $kontostandText, prompt: Text("z. B. 1.250,00"))
                            .multilineTextAlignment(.trailing)
                    }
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
                if let g = r.gehalt, auszug != nil {
                    Section {
                        LabeledContent("Gehalt am \(Tage.text(g.tagNummer))") {
                            Text("+ " + g.betrag.euro).monospacedDigit().foregroundStyle(Theme.einnahmen)
                        }
                        if let vor = r.vorGehalt {
                            LabeledContent("Stand kurz davor") { Text(vor.euro).monospacedDigit() }
                        }
                        if let rest = r.rest {
                            LabeledContent("Dein Puffer") { Text((-puffer).euro).monospacedDigit() }
                            if r.teile.isEmpty {
                                Text(rest >= AppDaten.restMindestbetrag
                                     ? "Kein Ziel und keine Sparrate gefunden, in die der Rest passt."
                                     : "Diesmal blieb nichts über dem Puffer – auch gut.")
                                    .foregroundStyle(Theme.gedaempft)
                            } else {
                                ForEach(Array(r.teile.enumerated()), id: \.offset) { _, m in
                                    LabeledContent(m.name, value: m.betrag.euroGerundet)
                                }
                            }
                        }
                    } header: {
                        Text(r.rest.map { "Übrig vor dem Gehalt: \($0.euroGerundet)" } ?? "Vor dem Gehalt")
                    } footer: {
                        if !r.teile.isEmpty {
                            Text("Das Gehalt hat die App herausgerechnet. Überweise die Beträge, dann „Umgebucht ✓“ – sie zählt sie bei deinen Zielen dazu und schließt den Monat ab. ⌘Z macht es rückgängig.")
                        } else if r.vorGehalt == nil {
                            Text("Gib oben den Stand ein, den dein Banking jetzt zeigt.")
                        }
                    }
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
                    Button(r.teile.isEmpty ? "Abschließen" : "Umgebucht ✓") {
                        abschliessen(r)
                    }
                    .keyboardShortcut(.defaultAction)
                    .disabled(!gueltig(kontostandText) || !gueltig(tagesgeldText) || !gueltig(jetztText))
                }
            }
        }
        .frame(minWidth: 460, idealWidth: 500, minHeight: 380, idealHeight: auszug == nil ? 440 : 600)
        .onAppear {
            let e = store.eintrag(jahr: jahr, monat: monat)
            kontostandText = e?.kontostand.map { Zahl.text($0) } ?? ""
            tagesgeldText = e?.tagesgeld.map { Zahl.text($0) } ?? ""
            notiz = e?.notiz ?? ""
        }
    }

    private func abschliessen(_ r: Rechnung) {
        let index = Monate.index(jahr: jahr, monat: monat)
        let e = store.eintrag(jahr: jahr, monat: monat)
        let tagesgeld = ruecklagenkontoAn ? Zahl.wert(tagesgeldText) : e?.tagesgeld
        let kontostand = auszug != nil ? (r.monatsende ?? Zahl.wert(kontostandText)) : Zahl.wert(kontostandText)
        let text = notiz.trimmingCharacters(in: .whitespacesAndNewlines)
        if let g = r.gehalt, r.rest != nil, let k = kontostand {
            // Läuft der Monat noch, fehlt das heute Umgebuchte am Monatsende schon.
            let laeuft = Tage.monatsende(index) >= Tage.heute()
            store.abschlussVorGehalt(monatIndex: index, kontostand: Zahl.cent(k - (laeuft ? r.summe : 0)),
                                     tagesgeld: tagesgeld, teile: r.teile, notiz: text)
            restErledigt = store.daten.gehaltsSchluessel(nahe: g.tagNummer)
        } else {
            store.schliesseMonat(jahr: jahr, monat: monat, kontostand: kontostand, tagesgeld: tagesgeld, notiz: text)
        }
        dismiss()
    }
}
