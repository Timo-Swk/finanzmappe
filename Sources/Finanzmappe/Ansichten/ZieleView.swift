import SwiftUI

struct ZieleView: View {
    @Environment(Store.self) private var store
    @State private var bearbeiten: Sparziel?

    var body: some View {
        let k = store.kennzahlen
        Seite(kopf: "Ziele", titel: "Deine Sparziele") {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 320), spacing: 18, alignment: .top)], alignment: .leading, spacing: 18) {
                ForEach(store.daten.ziele) { ziel in
                    let aktuell = store.aktuell(ziel)
                    ZielKarte(ziel: aktuell, k: k) {
                        bearbeiten = aktuell
                    }
                }
                if !store.daten.ziele.contains(where: { $0.zielbetrag == nil }) {
                    Button {
                        bearbeiten = Sparziel.notgroschen()
                    } label: {
                        VorschlagInhalt(symbol: "shield.lefthalf.filled",
                                        titel: "Notgroschen anlegen",
                                        text: "Empfohlen: drei Monatsausgaben, aktuell \(Zahl.cent(k.ausgaben * 3).euro)")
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
        }
        .sheet(item: $bearbeiten) { ziel in
            ZielEditor(ziel: ziel, istNeu: !store.daten.ziele.contains { $0.id == ziel.id })
        }
        .onReceive(NotificationCenter.default.publisher(for: .neuesZiel)) { _ in
            bearbeiten = Sparziel(name: "", symbol: "target", zielbetrag: 1000)
        }
    }
}

// MARK: - Zielkarte

private struct ZielKarte: View {
    let ziel: Sparziel
    let k: Kennzahlen
    let bearbeiten: () -> Void

    var body: some View {
        let betrag = ziel.ziel(bei: k)
        let monate = ziel.monateBisZiel(bei: k)
        // Die ganze Karte ist der Knopf zum Bearbeiten (wie bei Apple) – kein eigener „Bearbeiten“-Knopf, der den Namen quetscht.
        Button(action: bearbeiten) {
            Karte(polsterung: 20) {
                HStack(spacing: 14) {
                    IconBadge(symbol: ziel.symbol, farbe: Theme.sparen, groesse: 40)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(ziel.name)
                            .font(.title3.weight(.semibold))
                        Text((ziel.zielbetrag == nil ? "3 Monatsausgaben" : "Eigenes Ziel")
                             + (ziel.bisIndex.map { " · bis \(Monate.titel(index: $0))" } ?? "")
                             + (ziel.freiwillig ? " · kein Muss"
                                : ziel.postenID != nil || ziel.monatlich >= 0.01 ? " · aktualisiert sich selbst"
                                : ziel.istWunsch ? " · aus dem Übrigen" : ""))
                            .font(.callout)
                            .foregroundStyle(Theme.gedaempft)
                    }
                    Spacer(minLength: 0)
                }
                HStack(alignment: .firstTextBaseline) {
                    Text(ziel.stand.euroGerundet)
                        .font(.zahl(26))
                        .monospacedDigit()
                    Text("von \(betrag.euroGerundet)")
                        .font(.body)
                        .foregroundStyle(Theme.gedaempft)
                    Spacer()
                    Text(ziel.anteil(bei: k).prozentGerundet)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(Theme.sparen)
                }
                Fortschrittsbalken(anteil: ziel.anteil(bei: k), farbe: Theme.sparen)
                Text(statusText(monate))
                    .font(.callout)
                    .foregroundStyle(Theme.gedaempft)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button("Bearbeiten …", action: bearbeiten)
        }
        .help("Zum Bearbeiten klicken")
    }

    private func statusText(_ monate: Int?) -> String {
        if ziel.freiwillig, let b = ziel.bisIndex {
            let bis = Monate.titel(index: b)
            let fehlt = ziel.ziel(bei: k) - ziel.stand
            if fehlt <= 0.5 { return "Voll – bereit für \(bis)." }
            guard let rate = ziel.kursRate(bei: k, jetzt: Monate.aktuellerIndex()) else {
                return "Termin \(bis) – \(ziel.stand.euroGerundet) angespart. Kein Muss."
            }
            return "Bis \(bis) fehlen noch \(fehlt.euroGerundet) – rund \(rate.euroGerundet) im Monat. Die bekommt es beim Monatsabschluss aus dem, was über deinem Puffer übrig bleibt."
        }
        if let b = ziel.bisIndex, monate != 0 {
            let jetzt = Monate.aktuellerIndex()
            let bis = Monate.titel(index: b)
            guard b > jetzt else {
                return "Termin \(bis) – es fehlen noch \((ziel.ziel(bei: k) - ziel.stand).euroGerundet)."
            }
            if let m = monate, m <= b - jetzt {
                return "Mit \(ziel.monatlich.euro) im Monat klappt es bis \(bis)."
            }
            if let rate = ziel.noetigeRate(bei: k, jetzt: jetzt) {
                return "Bis \(bis) braucht es \(rate.euroGerundet) im Monat – die App schlägt dir die passende Sparrate vor."
            }
        }
        guard let m = monate else {
            return ziel.istWunsch
                ? "Ohne Sparrate: Bleibt beim Monatsabschluss etwas über deinem Puffer übrig, bekommt dieses Ziel davon etwas ab."
                : "Lege eine monatliche Sparrate fest, um zu sehen, wann du dein Ziel erreichst."
        }
        if m == 0 { return "Ziel erreicht – stark!" }
        let datum = Monate.kalender.date(byAdding: .month, value: m, to: Date()) ?? Date()
        let wann = datum.formatted(.dateTime.month(.wide).year().locale(Monate.deutsch))
        return "Mit \(ziel.monatlich.euro) im Monat erreichst du es im \(wann)."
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
                .background(Theme.akzent.opacity(0.15), in: RoundedRectangle(cornerRadius: 44 * 0.24, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(titel)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Theme.text)
                Text(text)
                    .font(.callout)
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
    @State private var hatTermin: Bool
    @State private var freiwillig: Bool
    @State private var terminMonat: Int
    @State private var terminJahr: Int
    let istNeu: Bool

    private let symbole = ["shield.lefthalf.filled", "target", "airplane", "car.fill", "house.fill", "gift.fill", "graduationcap.fill", "heart.fill"]

    init(ziel: Sparziel, istNeu: Bool) {
        _ziel = State(initialValue: ziel)
        _automatisch = State(initialValue: ziel.zielbetrag == nil)
        _zielText = State(initialValue: ziel.zielbetrag.map { Zahl.text($0) } ?? "")
        _standText = State(initialValue: ziel.stand == 0 ? "" : Zahl.text(ziel.stand))
        _rateText = State(initialValue: ziel.monatlich == 0 ? "" : Zahl.text(ziel.monatlich))
        let h = Monate.heute()
        let termin = ziel.bisIndex.map { Monate.ausIndex($0) } ?? (jahr: h.jahr + 1, monat: h.monat)
        _hatTermin = State(initialValue: ziel.bis != nil)
        _freiwillig = State(initialValue: ziel.freiwillig)
        _terminMonat = State(initialValue: termin.monat)
        _terminJahr = State(initialValue: termin.jahr)
        self.istNeu = istNeu
    }

    private var sparposten: [Posten] {
        store.daten.posten.filter { $0.art == .sparen && (!$0.istAbgelaufenHeute || $0.id == ziel.postenID) }
    }

    /// Wählbare Jahre: dieses Jahr bis +10, plus ein bereits gespeichertes.
    private var jahre: [Int] {
        let h = Monate.heute().jahr
        var liste = Array(h...(h + 10))
        if !liste.contains(terminJahr) { liste.insert(terminJahr, at: 0) }
        return liste.sorted()
    }

    /// Termin ohne Pflicht: keine feste Sparrate, nur aus dem Übrigen.
    private var ohnePflicht: Bool { hatTermin && freiwillig && !automatisch }

    /// Rate, die das Ziel mit den Eingaben im Editor bis zum Termin bräuchte
    /// (ohne Pflicht: der Monatsanteil, den es beim Monatsabschluss aus dem Übrigen bekommt).
    private var noetigeRate: Double? {
        guard hatTermin, !automatisch, let betrag = Zahl.wert(zielText) else { return nil }
        var z = ziel
        z.zielbetrag = betrag
        z.stand = Zahl.wert(standText) ?? 0
        z.bis = Monate.schluessel(jahr: terminJahr, monat: terminMonat)
        z.freiwillig = ohnePflicht
        let jetzt = Monate.aktuellerIndex()
        return ohnePflicht ? z.kursRate(bei: store.kennzahlen, jetzt: jetzt)
                           : z.noetigeRate(bei: store.kennzahlen, jetzt: jetzt)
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
                    TextField("Aktueller Stand in €", text: $standText, prompt: Text("0"))
                        .multilineTextAlignment(.trailing)
                    if !automatisch {
                        Toggle("Bis zu einem Termin", isOn: $hatTermin)
                        if hatTermin {
                            Picker("Fertig im", selection: $terminMonat) {
                                ForEach(1...12, id: \.self) { m in Text(Monate.name(m)).tag(m) }
                            }
                            Picker("Jahr", selection: $terminJahr) {
                                ForEach(jahre, id: \.self) { j in Text(String(j)).tag(j) }
                            }
                            Toggle("Kein Muss – ohne feste Sparrate", isOn: $freiwillig)
                            if let rate = noetigeRate {
                                LabeledContent(ohnePflicht ? "Im Schnitt" : "Nötig ab nächstem Monat",
                                               value: "\(rate.euro) im Monat")
                            }
                        }
                    }
                    if !ohnePflicht {
                        Picker("Sparrate", selection: $ziel.postenID) {
                            Text("Selbst eintragen").tag(UUID?.none)
                            ForEach(sparposten) { p in
                                Text("\(p.anzeigeName) · \(p.monatsbetrag.euro)/Monat").tag(UUID?.some(p.id))
                            }
                        }
                        if ziel.postenID == nil {
                            TextField("Monatliche Sparrate in €", text: $rateText, prompt: Text("z. B. 100"))
                                .multilineTextAlignment(.trailing)
                        }
                    }
                } footer: {
                    if ohnePflicht {
                        Text("Kein Muss: Die App plant keine Sparrate ein. Bleibt beim Monatsabschluss etwas über deinem Girokonto-Puffer übrig, bekommt dieses Ziel davon seinen Monatsanteil bis zum Termin – nach Zielen mit festem Termin und dem Notgroschen, aber vor Zielen ohne Termin. Ab dem Monat vor dem Termin erinnert dich „Gerade wichtig“, danach startet es aufs nächste Jahr neu.")
                    } else if hatTermin && !automatisch {
                        Text("Mit Termin rechnet die App jeden Monat selbst aus, wie viel du brauchst, und schlägt in „Gerade wichtig“ die passende Sparrate vor – auch einen neuen Sparposten, falls noch keiner gewählt ist.")
                    } else if ziel.postenID != nil {
                        Text("Der Stand wächst jeden Monat automatisch um die Rate dieses Sparpostens. Weicht er mal ab, trag einfach den echten Stand ein.")
                    } else if (Zahl.wert(rateText) ?? 0) >= 0.01 {
                        Text("Der Stand wächst jeden Monat von selbst um diese Rate – zum Beispiel für Gutscheine vom Arbeitgeber. Vom Girokonto geht dabei nichts ab. Kommt das Geld vom Konto, wähle oben einen Sparposten.")
                    } else if automatisch {
                        Text("Ohne Sparrate füllt die App den Notgroschen aus dem, was beim Monatsabschluss über deinem Girokonto-Puffer übrig bleibt – gleich nach Zielen mit Termin.")
                    } else {
                        Text("Ohne Sparrate ist es ein Wunsch: Bleibt beim Monatsabschluss etwas über deinem Girokonto-Puffer übrig, bekommt er die Hälfte davon – nach Zielen mit Termin und dem Notgroschen. Mehrere Wünsche kommen der Reihe nach dran.")
                    }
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
        .frame(minWidth: 460, idealWidth: 500, minHeight: 480, idealHeight: 580)
    }

    private func sichern() {
        var z = ziel
        z.name = z.name.trimmingCharacters(in: .whitespacesAndNewlines)
        z.zielbetrag = automatisch ? nil : Zahl.wert(zielText)
        z.bis = hatTermin && !automatisch ? Monate.schluessel(jahr: terminJahr, monat: terminMonat) : nil
        z.freiwillig = ohnePflicht
        z.stand = Zahl.wert(standText) ?? 0
        let h = Monate.heute()
        z.standAm = Monate.schluessel(jahr: h.jahr, monat: h.monat)
        if ohnePflicht {
            z.postenID = nil
            z.monatlich = 0
        } else if let pid = z.postenID, let p = store.daten.posten.first(where: { $0.id == pid }) {
            z.monatlich = Zahl.cent(p.monatsbetrag)
        } else {
            z.monatlich = Zahl.wert(rateText) ?? 0
        }
        store.speichere(z)
        dismiss()
    }
}
