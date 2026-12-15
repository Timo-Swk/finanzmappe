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
    @State private var weg: Weg
    @State private var terminMonat: Int
    @State private var terminJahr: Int
    let istNeu: Bool

    /// Wie das Ziel voll werden soll – eine Frage statt mehrerer Schalter (v4.1). Gespeichert wird wie bisher
    /// über `bis`, `freiwillig`, `postenID` und `monatlich`.
    enum Weg: Hashable {
        /// Feste Sparrate: Sparposten vom Girokonto oder selbst eingetragene Rate.
        case rate
        /// Bis zu einem Termin, die App rechnet die nötige Rate aus (Autopilot).
        case termin
        /// Bis zu einem Termin, aber nur aus dem, was beim Abschluss übrig bleibt („kein Muss“).
        case terminFrei
        /// Ohne Rate und Termin: Wunsch bzw. Notgroschen aus dem Übrigen.
        case uebrig
    }

    private let symbole = ["shield.lefthalf.filled", "target", "airplane", "car.fill", "house.fill", "gift.fill", "graduationcap.fill", "heart.fill"]

    init(ziel: Sparziel, istNeu: Bool) {
        _ziel = State(initialValue: ziel)
        _automatisch = State(initialValue: ziel.zielbetrag == nil)
        _zielText = State(initialValue: ziel.zielbetrag.map { Zahl.text($0) } ?? "")
        _standText = State(initialValue: ziel.stand == 0 ? "" : Zahl.text(ziel.stand))
        _rateText = State(initialValue: ziel.monatlich == 0 ? "" : Zahl.text(ziel.monatlich))
        let h = Monate.heute()
        let termin = ziel.bisIndex.map { Monate.ausIndex($0) } ?? (jahr: h.jahr + 1, monat: h.monat)
        let weg: Weg
        if ziel.bis != nil && ziel.zielbetrag != nil {
            weg = ziel.freiwillig ? .terminFrei : .termin
        } else if ziel.postenID != nil || ziel.monatlich >= 0.01 {
            weg = .rate
        } else {
            weg = .uebrig
        }
        _weg = State(initialValue: weg)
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

    /// Der Notgroschen (automatisch drei Monatsausgaben) hat keinen Termin.
    private var gewaehlterWeg: Weg {
        automatisch && (weg == .termin || weg == .terminFrei) ? .rate : weg
    }

    private var hatTermin: Bool { gewaehlterWeg == .termin || gewaehlterWeg == .terminFrei }

    /// Termin ohne Pflicht: keine feste Sparrate, nur aus dem Übrigen.
    private var ohnePflicht: Bool { gewaehlterWeg == .terminFrei }

    /// Sparrate wählen (Sparposten oder selbst eingetragen) – bei fester Rate und beim Termin mit Autopilot.
    private var mitRate: Bool { gewaehlterWeg == .rate || gewaehlterWeg == .termin }

    /// Rate, die das Ziel mit den Eingaben im Editor bis zum Termin bräuchte
    /// (ohne Pflicht: der Monatsanteil, den es beim Monatsabschluss aus dem Übrigen bekommt).
    private var noetigeRate: Double? {
        guard hatTermin, let betrag = Zahl.wert(zielText) else { return nil }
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
                }
                Section {
                    Picker("Wie soll das Ziel voll werden?", selection: $weg) {
                        Text("Mit einer festen Sparrate").tag(Weg.rate)
                        if !automatisch {
                            Text("Bis zu einem Termin – die App rechnet die Rate aus").tag(Weg.termin)
                            Text("Bis zu einem Termin, wenn etwas übrig bleibt").tag(Weg.terminFrei)
                        }
                        Text("Mit dem, was übrig bleibt").tag(Weg.uebrig)
                    }
                    .pickerStyle(.radioGroup)
                    if hatTermin {
                        Picker("Fertig im", selection: $terminMonat) {
                            ForEach(1...12, id: \.self) { m in Text(Monate.name(m)).tag(m) }
                        }
                        Picker("Jahr", selection: $terminJahr) {
                            ForEach(jahre, id: \.self) { j in Text(String(j)).tag(j) }
                        }
                        if let rate = noetigeRate {
                            LabeledContent(ohnePflicht ? "Im Schnitt" : "Nötig ab nächstem Monat",
                                           value: "\(rate.euro) im Monat")
                        }
                    }
                    if mitRate {
                        Picker("Sparrate", selection: $ziel.postenID) {
                            Text("Selbst eintragen").tag(UUID?.none)
                            ForEach(sparposten) { p in
                                Text("\(p.anzeigeName) · \(p.monatsbetrag.euro)/Monat").tag(UUID?.some(p.id))
                            }
                        }
                        if ziel.postenID == nil {
                            TextField("Monatliche Sparrate in €", text: $rateText,
                                      prompt: Text(gewaehlterWeg == .termin ? "optional" : "z. B. 100"))
                                .multilineTextAlignment(.trailing)
                        }
                    }
                } footer: {
                    Text(wegErklaerung)
                }
                if !istNeu {
                    Section {
                        Button("Ziel löschen", role: .destructive) { loeschenBestaetigen = true }
                    }
                }
            }
            .formStyle(.grouped)
            .onChange(of: automatisch) { _, an in
                // Der Notgroschen hat keinen Termin.
                if an && (weg == .termin || weg == .terminFrei) { weg = .rate }
            }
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

    private var wegErklaerung: String {
        switch gewaehlterWeg {
        case .rate:
            if ziel.postenID != nil {
                return "Der Stand wächst jeden Monat um die Rate dieses Sparpostens. Weicht er mal ab, trag einfach den echten Stand ein."
            }
            return "Der Stand wächst jeden Monat von selbst um diese Rate, zum Beispiel für Gutscheine vom Arbeitgeber. Vom Girokonto geht dabei nichts ab. Kommt das Geld vom Konto, wähle oben einen Sparposten."
        case .termin:
            return "Die App rechnet jeden Monat aus, wie viel bis zum Termin nötig ist, und schlägt dir die passende Sparrate vor, auch einen neuen Sparposten."
        case .terminFrei:
            return "Kein Muss: Es gibt keine feste Sparrate. Bleibt beim Monatsabschluss etwas über deinem Puffer übrig, bekommt das Ziel seinen Anteil bis zum Termin. Kurz vorher erinnert dich die App, danach startet es aufs nächste Jahr neu."
        case .uebrig:
            return automatisch
                ? "Bleibt beim Monatsabschluss etwas über deinem Puffer übrig, füllt die App zuerst den Notgroschen, gleich nach Zielen mit Termin."
                : "Bleibt beim Monatsabschluss etwas über deinem Puffer übrig, bekommt dieses Ziel davon etwas ab. Mehrere solche Ziele kommen der Reihe nach dran."
        }
    }

    private func sichern() {
        var z = ziel
        z.name = z.name.trimmingCharacters(in: .whitespacesAndNewlines)
        z.zielbetrag = automatisch ? nil : Zahl.wert(zielText)
        z.bis = hatTermin ? Monate.schluessel(jahr: terminJahr, monat: terminMonat) : nil
        z.freiwillig = ohnePflicht
        z.stand = Zahl.wert(standText) ?? 0
        let h = Monate.heute()
        z.standAm = Monate.schluessel(jahr: h.jahr, monat: h.monat)
        if !mitRate {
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
