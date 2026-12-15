import SwiftUI

/// Welcher Monat abgeschlossen werden soll.
struct AbschlussAuftrag: Identifiable {
    let jahr: Int
    let monat: Int
    var id: String { MonatsEintrag.schluessel(jahr: jahr, monat: monat) }
}

/// Der Monatsabschluss – ein Blatt für alles: Girokonto-Stand von jetzt eintragen (so wie das Banking ihn zeigt),
/// die App rechnet aufs Monatsende um (genau mit Kontoauszug, kurz nach dem Monatswechsel sonst nach Plan).
/// Kommt das Gehalt in den nächsten Tagen oder ist es laut Kontoauszug gerade gekommen, verteilt sie mit Puffer
/// außerdem, was kurz davor übrig ist, auf die Ziele (`AbschlussRechnung`).
/// Geöffnet über „Gerade wichtig“, die Menüleiste oder den Rücklagen-Check (Notification `.monatAbschliessen`).
struct MonatsabschlussBlatt: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @AppStorage("ruecklagenkontoAn") private var ruecklagenkontoAn = true
    @AppStorage("ruecklagenkontoName") private var kontoName = "Tagesgeld"
    @AppStorage("girokontoPuffer") private var puffer = 0.0
    @AppStorage("restVorGehaltErledigt") private var restErledigt = ""

    let jahr: Int
    let monat: Int
    /// Stand vom Monatsende – nur, wenn sich der Stand von jetzt nicht umrechnen lässt.
    @State private var kontostandText = ""
    @State private var tagesgeldText = ""
    @State private var notiz = ""
    @State private var auszug: Kontoauszug?
    @State private var jetztText = ""
    /// Drei Schritte (v4.1): 1 Kontoauszug (optional), 2 Kontostand, 3 Rest verteilen und abschließen.
    @State private var schritt = 1

    private var index: Int { Monate.index(jahr: jahr, monat: monat) }

    private func gueltig(_ text: String) -> Bool {
        text.trimmingCharacters(in: .whitespaces).isEmpty || Zahl.wert(text) != nil
    }

    private func rechnung() -> AbschlussRechnung {
        store.daten.abschlussRechnung(index: index, jetzt: Zahl.wert(jetztText), auszug: auszug, puffer: puffer,
                                      erledigt: restErledigt, mitRuecklagenkonto: ruecklagenkontoAn,
                                      heute: Monate.heute())
    }

    var body: some View {
        let r = rechnung()
        let ende = Tage.monatsende(index)
        let laeuft = ende >= Tage.heute()
        let erwartet = ruecklagenkontoAn ? store.erwartetesTagesgeld(jahr: jahr, monat: monat) : nil
        NavigationStack {
            Form {
                Section {
                    SchrittLeiste(schritt: $schritt)
                }
                switch schritt {
                case 1: schrittAuszug
                case 2: schrittKontostand(r, ende: ende, laeuft: laeuft, erwartet: erwartet)
                default: schrittAbschluss(r, ende: ende)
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
                    if schritt < 3 {
                        Button(schritt == 1 && auszug == nil ? "Ohne Auszug weiter" : "Weiter") {
                            withAnimation { schritt += 1 }
                        }
                        .keyboardShortcut(.defaultAction)
                        .disabled(schritt == 2 && (!gueltig(kontostandText) || !gueltig(tagesgeldText) || !gueltig(jetztText)))
                    } else {
                        Button(r.teile.isEmpty ? "Abschließen" : "Umgebucht ✓") {
                            abschliessen(r)
                        }
                        .keyboardShortcut(.defaultAction)
                        .disabled(!gueltig(kontostandText) || !gueltig(tagesgeldText) || !gueltig(jetztText))
                    }
                }
            }
            // Kontoauszug eingelesen → gleich weiter zum Kontostand.
            .onChange(of: auszug != nil) { _, da in
                if da && schritt == 1 { withAnimation { schritt = 2 } }
            }
        }
        .frame(minWidth: 460, idealWidth: 500, minHeight: 420, idealHeight: schritt == 3 && r.rest != nil ? 600 : 480)
        .onAppear {
            let e = store.eintrag(jahr: jahr, monat: monat)
            kontostandText = e?.kontostand.map { Zahl.text($0) } ?? ""
            tagesgeldText = e?.tagesgeld.map { Zahl.text($0) } ?? ""
            notiz = e?.notiz ?? ""
        }
    }

    // MARK: Schritte

    @ViewBuilder
    private var schrittAuszug: some View {
        Section {
            KontoauszugFeld(auszug: $auszug)
        } header: {
            Text("Kontoauszug")
        } footer: {
            Text(auszug == nil
                 ? "Optional: Mit dem Kontoauszug rechnet die App genau aufs Monatsende zurück, findet dein Gehalt und gleicht die Umsätze mit deinen Posten ab."
                 : "Die Umsätze sind übernommen. Was dabei auffällt, steht danach auf „Heute“ unter „Für dich“.")
        }
    }

    @ViewBuilder
    private func schrittKontostand(_ r: AbschlussRechnung, ende: Int, laeuft: Bool, erwartet: Double?) -> some View {
        Section {
            if r.kannUmrechnen {
                TextField("Girokonto jetzt in €", text: $jetztText, prompt: Text("Stand laut Banking-App"))
                    .multilineTextAlignment(.trailing)
                if let g = r.gehalt {
                    LabeledContent("Gehalt schon da (\(Tage.text(g.tagNummer)))") {
                        Text("+ " + g.betrag.euro).monospacedDigit().foregroundStyle(Theme.einnahmen)
                    }
                    if let vor = r.vorGehalt {
                        LabeledContent("Stand kurz davor") { Text(vor.euro).monospacedDigit() }
                    }
                } else if let v = r.bisGehalt {
                    LabeledContent("Geht bis zum Gehalt noch ab") { Text((-v.abbuchungen).euro).monospacedDigit() }
                    LabeledContent("Alltag bis dahin") { Text((-v.alltag).euro).monospacedDigit() }
                }
                if let m = r.monatsende {
                    let titel: String = laeuft ? "Am Monatsende (geschätzt)"
                        : "Am \(Tage.text(ende)) (\(r.genau ? "zurückgerechnet" : "geschätzt"))"
                    LabeledContent(titel) {
                        Text(m.euro).monospacedDigit()
                    }
                } else if Zahl.wert(jetztText) != nil {
                    Text("Der Kontoauszug reicht nicht bis zum Monatsende zurück – trag den Stand vom \(Tage.text(ende)) bitte selbst ein.")
                        .font(.callout)
                        .foregroundStyle(Theme.gedaempft)
                    TextField("Girokonto am \(Tage.text(ende)) in €", text: $kontostandText, prompt: Text("z. B. 1.250,00"))
                        .multilineTextAlignment(.trailing)
                }
            } else {
                TextField("Girokonto am \(Tage.text(ende)) in €", text: $kontostandText, prompt: Text("z. B. 1.250,00"))
                    .multilineTextAlignment(.trailing)
            }
        } header: {
            Text(r.bisGehalt.map { "Girokonto – Gehalt kommt am \($0.datumText)" } ?? "Girokonto")
        } footer: {
            if !r.kannUmrechnen {
                Text("Der Monat liegt schon länger zurück: Trag den Stand vom Monatsende ein – oder geh zurück zu Schritt 1 und zieh den Kontoauszug hinein, dann reicht der Stand von jetzt.")
            } else if r.bisGehalt != nil {
                Text("Das neue Gehalt ist noch nicht drauf. Die App zieht ab, was bis dahin abgeht, und rechnet den Stand fürs Monatsende um.")
            } else if auszug == nil {
                Text("Die App rechnet nach Plan aufs Monatsende \(laeuft ? "voraus" : "zurück") – mit Kontoauszug auf den Cent genau.")
            }
        }
        if ruecklagenkontoAn {
            Section {
                // Das Rücklagenkonto bewegt sich kaum – aber am 1. kommt die Umbuchung dazu, darum der Stand vom Monatsende.
                let tagesgeldTitel: String = laeuft ? "\(kontoName) in €" : "\(kontoName) am \(Tage.text(ende)) in €"
                TextField(tagesgeldTitel, text: $tagesgeldText, prompt: Text("optional"))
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
    }

    @ViewBuilder
    private func schrittAbschluss(_ r: AbschlussRechnung, ende: Int) -> some View {
        if r.rest == nil {
            Section("Zusammenfassung") {
                if let k = r.monatsende ?? Zahl.wert(kontostandText) {
                    LabeledContent("Girokonto am \(Tage.text(ende))") { Text(k.euro).monospacedDigit() }
                } else {
                    Text("Ohne Kontostand – den kannst du später im Verlauf nachtragen.")
                        .foregroundStyle(Theme.gedaempft)
                }
                if ruecklagenkontoAn, let t = Zahl.wert(tagesgeldText) {
                    LabeledContent(kontoName) { Text(t.euro).monospacedDigit() }
                }
            }
        }
        if let rest = r.rest {
            Section {
                LabeledContent("Dein Puffer bleibt stehen") { Text(puffer.euro).monospacedDigit() }
                if r.teile.isEmpty {
                    Text(rest >= AppDaten.restMindestbetrag
                         ? "Kein Ziel und keine Sparrate gefunden, in die der Rest passt."
                         : "Diesmal bleibt nichts über dem Puffer – auch gut.")
                        .foregroundStyle(Theme.gedaempft)
                } else {
                    ForEach(Array(r.teile.enumerated()), id: \.offset) { _, m in
                        LabeledContent(m.name, value: m.betrag.euroGerundet)
                    }
                }
            } header: {
                Text("Übrig vor dem Gehalt: \(rest.euroGerundet)")
            } footer: {
                if !r.teile.isEmpty {
                    Text("Überweise die Beträge, dann „Umgebucht ✓“ – die App zählt sie bei deinen Zielen dazu und schließt den Monat ab. ⌘Z macht es rückgängig.")
                }
            }
        }
        Section {
            TextField("Notiz", text: $notiz, prompt: Text("optional, z. B. Urlaub oder Reparatur"), axis: .vertical)
                .lineLimit(1...3)
        } footer: {
            Text("Mehr ist nicht zu tun – die Abbuchungen kennt die App bereits. Vergisst du den Abschluss, erledigt sie ihn nach \(Store.autoAbschlussTage) Tagen selbst.")
        }
    }

    private func abschliessen(_ r: AbschlussRechnung) {
        let e = store.eintrag(jahr: jahr, monat: monat)
        let tagesgeld = ruecklagenkontoAn ? Zahl.wert(tagesgeldText) : e?.tagesgeld
        let kontostand = r.monatsende ?? Zahl.wert(kontostandText)
        let text = notiz.trimmingCharacters(in: .whitespacesAndNewlines)
        let jetzt = Zahl.wert(jetztText)
        if let s = r.erledigtSchluessel, let k = kontostand {
            store.abschlussVorGehalt(monatIndex: index, kontostand: k, tagesgeld: tagesgeld, teile: r.teile, notiz: text,
                                     info: r.info(jetzt: jetzt, mitUmbuchung: true, heute: Tage.heute()))
            restErledigt = s
        } else {
            store.schliesseMonat(jahr: jahr, monat: monat, kontostand: kontostand, tagesgeld: tagesgeld, notiz: text,
                                 info: r.info(jetzt: jetzt, mitUmbuchung: false, heute: Tage.heute()))
        }
        dismiss()
    }
}

/// Die drei Schritte oben im Monatsabschluss – anklickbar, um zurück (oder vor) zu springen.
private struct SchrittLeiste: View {
    @Binding var schritt: Int
    private let titel = ["Kontoauszug", "Kontostand", "Abschließen"]

    var body: some View {
        HStack(spacing: 6) {
            ForEach(0..<titel.count, id: \.self) { i in
                let nr = i + 1
                if i > 0 {
                    Rectangle()
                        .fill(Theme.rand)
                        .frame(height: 1)
                        .frame(maxWidth: 28)
                }
                Button {
                    withAnimation { schritt = nr }
                } label: {
                    HStack(spacing: 6) {
                        Text(nr < schritt ? "✓" : String(nr))
                            .font(.caption.weight(.bold))
                            .frame(width: 20, height: 20)
                            .background(nr <= schritt ? Theme.akzent : Theme.flaeche2, in: Circle())
                            .foregroundStyle(nr <= schritt ? Theme.aufAkzent : Theme.gedaempft)
                        Text(titel[i])
                            .font(.callout.weight(nr == schritt ? .semibold : .regular))
                            .foregroundStyle(nr == schritt ? Theme.text : Theme.gedaempft)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .frame(maxWidth: .infinity)
    }
}
