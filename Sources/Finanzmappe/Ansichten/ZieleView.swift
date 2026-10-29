import SwiftUI

struct ZieleView: View {
    @Environment(Store.self) private var store
    @State private var szenario = Szenario()
    @State private var bearbeiten: Sparziel?

    var body: some View {
        let echt = store.kennzahlen
        let k = szenario.kennzahlen(posten: store.daten.posten)
        let delta = Zahl.cent(k.frei - echt.frei)

        Seite(kopf: "Ziele & Szenarien", titel: "Was wäre, wenn …?") {
            if !szenario.istLeer {
                Button("Szenario zurücksetzen") { szenario = Szenario() }
                    .buttonStyle(.leise)
            }
        } inhalt: {
            HStack(alignment: .top, spacing: 18) {
                VStack(spacing: 18) {
                    ergebnisKarte(k: k, delta: delta)
                    reglerKarte
                }
                .frame(maxWidth: .infinity)

                VStack(spacing: 18) {
                    ForEach(store.daten.ziele) { ziel in
                        ZielKarte(ziel: ziel, k: k, zusaetzlich: szenario.mehrSparen) {
                            bearbeiten = ziel
                        }
                    }
                    if !store.daten.ziele.contains(where: { $0.zielbetrag == nil }) {
                        Button {
                            bearbeiten = Sparziel.notgroschen()
                        } label: {
                            VorschlagInhalt(symbol: "shield.lefthalf.filled",
                                            titel: "Notgroschen anlegen",
                                            text: "Empfohlen: drei Monatsausgaben, aktuell \(Zahl.cent(echt.ausgaben * 3).euro)")
                        }
                        .buttonStyle(.plain)
                    }
                    Button {
                        bearbeiten = Sparziel(name: "", symbol: "target", zielbetrag: 1000)
                    } label: {
                        VorschlagInhalt(symbol: "plus", titel: "Eigenes Sparziel anlegen",
                                        text: "z. B. Urlaub, neues Auto, Umzug")
                    }
                    .buttonStyle(.plain)
                }
                .frame(width: 340)
            }
        }
        .sheet(item: $bearbeiten) { ziel in
            ZielEditor(ziel: ziel, istNeu: !store.daten.ziele.contains { $0.id == ziel.id })
        }
    }

    // MARK: Ergebnis

    private func ergebnisKarte(k: Kennzahlen, delta: Double) -> some View {
        let erstesZiel = store.daten.ziele.first
        return HStack(alignment: .top, spacing: 18) {
            Karte(polsterung: 24, hintergrund: AnyShapeStyle(
                RadialGradient(colors: [Theme.heroVerlauf, Theme.flaeche], center: .topTrailing, startRadius: 0, endRadius: 420)
            )) {
                Text("Frei verfügbar im Szenario")
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.gedaempft)
                Text(k.frei.euro)
                    .font(.zahl(46))
                    .monospacedDigit()
                    .foregroundStyle(k.frei >= 0 ? Theme.akzentText : Theme.fehler)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                Text("\(delta.euroMitVorzeichen) ggü. heute")
                    .font(.system(size: 12, weight: .semibold))
                    .monospacedDigit()
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .foregroundStyle(delta > 0 ? Theme.akzentText : (delta < 0 ? Theme.ruecklagen : Theme.gedaempft))
                    .background(delta > 0 ? Theme.akzent.opacity(0.18) : (delta < 0 ? Theme.ruecklagen.opacity(0.15) : Theme.flaeche2), in: Capsule())
            }
            .frame(maxWidth: .infinity)
            VStack(spacing: 12) {
                Karte(polsterung: 16) {
                    Text("Sparquote")
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.gedaempft)
                    Text(k.sparquote.prozent)
                        .font(.zahl(24))
                        .monospacedDigit()
                        .foregroundStyle(Theme.sparen)
                }
                Karte(polsterung: 16) {
                    Text(erstesZiel.map { "\($0.name) erreicht in" } ?? "Ziel erreicht in")
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.gedaempft)
                        .lineLimit(1)
                    Text(dauerText(erstesZiel?.monateBisZiel(bei: k, zusaetzlich: szenario.mehrSparen), hatZiel: erstesZiel != nil))
                        .font(.zahl(20))
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
            }
            .frame(width: 210)
        }
    }

    // MARK: Regler

    private var reglerKarte: some View {
        let kandidaten = store.daten.posten
            .filter { $0.aktiv && $0.art != .einnahme }
            .sorted { $0.monatsbetrag > $1.monatsbetrag }
        return Karte(titel: "Durchspielen", polsterung: 24) {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Mehr sparen pro Monat")
                    Spacer()
                    Text("+" + szenario.mehrSparen.euro)
                        .fontWeight(.semibold)
                        .monospacedDigit()
                }
                .font(.system(size: 14))
                Slider(value: $szenario.mehrSparen, in: 0...500, step: 10)
                    .tint(Theme.akzentText)
            }
            .padding(14)
            .background(Theme.flaeche2, in: RoundedRectangle(cornerRadius: 14, style: .continuous))

            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Mehr Einkommen (netto)")
                    Spacer()
                    Text("+" + szenario.mehrEinkommen.euro)
                        .fontWeight(.semibold)
                        .monospacedDigit()
                }
                .font(.system(size: 14))
                Slider(value: $szenario.mehrEinkommen, in: 0...1000, step: 25)
                    .tint(Theme.akzentText)
            }
            .padding(14)
            .background(Theme.flaeche2, in: RoundedRectangle(cornerRadius: 14, style: .continuous))

            Text("Posten weglassen – z. B. Vertrag gekündigt oder Kredit abbezahlt")
                .font(.system(size: 12))
                .foregroundStyle(Theme.gedaempft)
                .padding(.top, 4)
            FlowZeilen {
                ForEach(kandidaten) { p in
                    let weg = szenario.weggelassen.contains(p.id)
                    Button {
                        if weg {
                            szenario.weggelassen.remove(p.id)
                        } else {
                            szenario.weggelassen.insert(p.id)
                        }
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: weg ? "minus.circle.fill" : "circle")
                                .font(.system(size: 11, weight: .bold))
                            Text("\(p.name) · \(p.monatsbetrag.euroGerundet)")
                                .strikethrough(weg)
                        }
                        .font(.system(size: 12, weight: weg ? .semibold : .regular))
                        .padding(.horizontal, 11)
                        .padding(.vertical, 7)
                        .foregroundStyle(weg ? Theme.aufAkzent : Theme.text)
                        .background(weg ? Theme.akzent : Theme.flaeche2, in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func dauerText(_ monate: Int?, hatZiel: Bool) -> String {
        guard hatZiel else { return "Noch kein Ziel" }
        guard let m = monate else { return "Sparrate fehlt" }
        if m == 0 { return "Erreicht ✓" }
        if m < 12 { return m == 1 ? "1 Monat" : "\(m) Monaten" }
        let j = m / 12, r = m % 12
        return r == 0 ? "\(j) J." : "\(j) J. \(r) M."
    }
}

// MARK: - Zielkarte

private struct ZielKarte: View {
    let ziel: Sparziel
    let k: Kennzahlen
    let zusaetzlich: Double
    let bearbeiten: () -> Void

    var body: some View {
        let betrag = ziel.ziel(bei: k)
        let monate = ziel.monateBisZiel(bei: k, zusaetzlich: zusaetzlich)
        Karte(polsterung: 22) {
            HStack(spacing: 14) {
                IconBadge(symbol: ziel.symbol, farbe: Theme.sparen, groesse: 44)
                VStack(alignment: .leading, spacing: 2) {
                    Text(ziel.name)
                        .font(.system(size: 15, weight: .semibold))
                    Text(ziel.zielbetrag == nil ? "3 Monatsausgaben" : "Eigenes Ziel")
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.gedaempft)
                }
                Spacer()
                Button("Bearbeiten", action: bearbeiten)
                    .buttonStyle(.leise)
            }
            HStack(alignment: .firstTextBaseline) {
                Text(ziel.stand.euroGerundet)
                    .font(.zahl(26))
                    .monospacedDigit()
                Text("von \(betrag.euroGerundet)")
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.gedaempft)
                Spacer()
                Text(ziel.anteil(bei: k).prozentGerundet)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Theme.sparen)
            }
            Fortschrittsbalken(anteil: ziel.anteil(bei: k), farbe: Theme.sparen)
            Text(statusText(monate))
                .font(.system(size: 12))
                .foregroundStyle(Theme.gedaempft)
        }
    }

    private func statusText(_ monate: Int?) -> String {
        guard let m = monate else { return "Lege eine monatliche Sparrate fest, um zu sehen, wann du dein Ziel erreichst." }
        if m == 0 { return "Ziel erreicht – stark!" }
        let datum = Monate.kalender.date(byAdding: .month, value: m, to: Date()) ?? Date()
        let wann = datum.formatted(.dateTime.month(.wide).year().locale(Monate.deutsch))
        return "Mit \((ziel.monatlich + zusaetzlich).euro) im Monat erreichst du es im \(wann)."
    }
}

private struct VorschlagInhalt: View {
    let symbol: String
    let titel: String
    let text: String

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: symbol)
                .font(.system(size: 18, weight: .bold))
                .foregroundStyle(Theme.akzentText)
                .frame(width: 44, height: 44)
                .background(Theme.akzent.opacity(0.15), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(titel)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Theme.text)
                Text(text)
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.gedaempft)
            }
            Spacer()
        }
        .padding(18)
        .frame(maxWidth: .infinity)
        .background(
            RoundedRectangle(cornerRadius: Theme.radius, style: .continuous)
                .strokeBorder(Theme.leise.opacity(0.5), style: StrokeStyle(lineWidth: 1.5, dash: [6, 5]))
        )
        .contentShape(Rectangle())
    }
}

// MARK: - Editor

struct ZielEditor: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var ziel: Sparziel
    @State private var automatisch: Bool
    @State private var zielText: String
    @State private var standText: String
    @State private var rateText: String
    @State private var loeschenBestaetigen = false
    let istNeu: Bool

    private let symbole = ["shield.lefthalf.filled", "target", "airplane", "car.fill", "house.fill", "gift.fill", "graduationcap.fill", "heart.fill"]

    init(ziel: Sparziel, istNeu: Bool) {
        _ziel = State(initialValue: ziel)
        _automatisch = State(initialValue: ziel.zielbetrag == nil)
        _zielText = State(initialValue: ziel.zielbetrag.map { Zahl.text($0) } ?? "")
        _standText = State(initialValue: ziel.stand == 0 ? "" : Zahl.text(ziel.stand))
        _rateText = State(initialValue: ziel.monatlich == 0 ? "" : Zahl.text(ziel.monatlich))
        self.istNeu = istNeu
    }

    private var gueltig: Bool {
        !ziel.name.trimmingCharacters(in: .whitespaces).isEmpty
            && (automatisch || Zahl.wert(zielText) != nil)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Name", text: $ziel.name, prompt: Text("z. B. Urlaub"))
                    Picker("Symbol", selection: $ziel.symbol) {
                        ForEach(symbole, id: \.self) { s in
                            Label(s, systemImage: s).labelStyle(.iconOnly).tag(s)
                        }
                    }
                }
                Section {
                    Toggle("Automatisch: drei Monatsausgaben", isOn: $automatisch)
                    if automatisch {
                        LabeledContent("Zielbetrag", value: Zahl.cent(store.kennzahlen.ausgaben * 3).euro)
                    } else {
                        TextField("Zielbetrag in €", text: $zielText, prompt: Text("z. B. 2.000"))
                            .multilineTextAlignment(.trailing)
                    }
                    TextField("Bereits angespart in €", text: $standText, prompt: Text("0"))
                        .multilineTextAlignment(.trailing)
                    TextField("Monatliche Sparrate in €", text: $rateText, prompt: Text("z. B. 100"))
                        .multilineTextAlignment(.trailing)
                } footer: {
                    Text("Den Stand aktualisierst du am besten beim Monatsabschluss.")
                }
                if !istNeu {
                    Section {
                        Button("Ziel löschen", role: .destructive) { loeschenBestaetigen = true }
                    }
                }
            }
            .formStyle(.grouped)
            .navigationTitle(istNeu ? "Neues Sparziel" : "Sparziel bearbeiten")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Abbrechen") { dismiss() }
                        .keyboardShortcut(.cancelAction)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Sichern") { sichern() }
                        .keyboardShortcut(.defaultAction)
                        .disabled(!gueltig)
                }
            }
            .confirmationDialog("„\(ziel.name)“ löschen?", isPresented: $loeschenBestaetigen, titleVisibility: .visible) {
                Button("Löschen", role: .destructive) {
                    store.loesche(ziel)
                    dismiss()
                }
            }
        }
        .frame(minWidth: 460, idealWidth: 500, minHeight: 440, idealHeight: 500)
    }

    private func sichern() {
        var z = ziel
        z.name = z.name.trimmingCharacters(in: .whitespacesAndNewlines)
        z.zielbetrag = automatisch ? nil : Zahl.wert(zielText)
        z.stand = Zahl.wert(standText) ?? 0
        z.monatlich = Zahl.wert(rateText) ?? 0
        store.speichere(z)
        dismiss()
    }
}
