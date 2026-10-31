import SwiftUI

struct PostenEditor: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var posten: Posten
    @State private var betragText: String
    @State private var loeschenBestaetigen = false
    @AppStorage("ruecklagenkontoAn") private var ruecklagenkontoAn = true
    @AppStorage("ruecklagenkontoName") private var kontoName = "Tagesgeld"
    @State private var kategorieManuell = false
    /// Art selbst gewählt – dann stellt die Erkennung beim Tippen sie nicht mehr um.
    @State private var artManuell = false
    /// Art wurde beim Tippen automatisch umgestellt („Gehalt“ → Einnahme) und darf auch zurück.
    @State private var artAutomatisch = false
    @State private var zeigeBetragsaenderung = false
    @State private var laufzeit: LaufzeitArt
    @State private var weitereOptionen: Bool

    enum LaufzeitArt: Hashable {
        case unbefristet, endet, bindung
    }

    private var hatEnde: Bool { laufzeit == .endet }
    @State private var endeMonat: Int
    @State private var endeJahr: Int
    @State private var hatSchlussrate: Bool
    @State private var schlussrateText: String
    @State private var schlussrateZahlung: SchlussrateZahlung = .offen
    @State private var anschlussRateText = ""
    @State private var schnellText = ""
    let istNeu: Bool

    init(posten: Posten, istNeu: Bool) {
        _posten = State(initialValue: posten)
        _betragText = State(initialValue: posten.betrag == 0 ? "" : Zahl.text(posten.betrag))
        let h = Monate.heute()
        let gespeichert = posten.endeIndex ?? posten.bindungBis.flatMap { Monate.index(schluessel: $0) }
        let ende: (jahr: Int, monat: Int) = gespeichert.map { Monate.ausIndex($0) } ?? (jahr: h.jahr + 1, monat: h.monat)
        _laufzeit = State(initialValue: posten.endetAm != nil ? .endet : (posten.bindungBis != nil ? .bindung : .unbefristet))
        // Aufgeklappt, wenn schon etwas eingetragen ist oder die Laufzeit hier typischerweise zählt.
        _weitereOptionen = State(initialValue: posten.endetAm != nil || posten.bindungBis != nil
            || !posten.notiz.isEmpty || !posten.aktiv || posten.deutetAufLaufzeit || posten.kuendigungsfrist != nil || posten.istTypischWechselbar)
        _endeMonat = State(initialValue: ende.monat)
        _endeJahr = State(initialValue: ende.jahr)
        _hatSchlussrate = State(initialValue: posten.schlussrate != nil)
        _schlussrateText = State(initialValue: posten.schlussrate.map { Zahl.text($0) } ?? "")
        self.istNeu = istNeu
        alterName = posten.name
        alteKategorie = posten.kategorie
        // Kommt der Posten schon vorausgefüllt (z. B. aus der Schnelleingabe der Menüleiste), braucht es keine zweite.
        zeigeSchnelleingabe = istNeu && posten.name.isEmpty && posten.anbieter.isEmpty && posten.betrag == 0
    }

    /// Name beim Öffnen – beim Umbenennen in einen Anbieter („Hausratversicherung“ → „andsafe“) bleibt er die Bezeichnung.
    private let alterName: String
    private let alteKategorie: Kategorie
    private let zeigeSchnelleingabe: Bool

    private var betrag: Double? { Zahl.wert(betragText) }

    private func ohneRand(_ t: String) -> String { t.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// In der Bezeichnung steht nur ein mehrdeutiger Anbieter („ADAC“) und das Anbieter-Feld ist leer.
    private var nameIstAnbieter: Bool {
        posten.art == .ausgabe && ohneRand(posten.anbieter).isEmpty
            && ZweckErkennung.istNurAnbieter(posten.name, kategorie: posten.kategorie)
    }

    /// Knöpfe „Wofür?“ bei Anbietern mit mehreren Produkten (ADAC, Allianz, Telekom …).
    private var zwecke: [ZweckErkennung.Zweck] {
        guard posten.art == .ausgabe else { return [] }
        let name = ohneRand(posten.name)
        var liste: [ZweckErkennung.Zweck]
        if nameIstAnbieter {
            liste = ZweckErkennung.zwecke(fuer: name, kategorie: posten.kategorie)
        } else {
            let anbieter = ohneRand(posten.anbieter)
            guard !anbieter.isEmpty else { return [] }
            liste = ZweckErkennung.zwecke(fuer: anbieter, kategorie: posten.kategorie, gewaehlt: name)
            // Nur, solange noch nichts Eigenes in der Bezeichnung steht.
            guard name.isEmpty || name == alterName || liste.contains(where: { $0.text == name }) else { return [] }
        }
        guard !liste.isEmpty else { return [] }
        // Umbenannt („Hausratversicherung“ → „andsafe“): Der alte Name ist der erste Knopf.
        if !istNeu, ZweckErkennung.nenntZweck(alterName), !liste.contains(where: { $0.text == alterName }) {
            liste.insert(ZweckErkennung.Zweck(text: alterName, kategorie: alteKategorie), at: 0)
        }
        return liste
    }

    /// Ein Klick auf „Wofür?“: Zweck wird die Bezeichnung, der Anbieter wandert in sein Feld, Kategorie passt sich an.
    private func waehle(_ z: ZweckErkennung.Zweck) {
        if nameIstAnbieter { posten.anbieter = ohneRand(posten.name) }
        posten.name = z.text
        posten.kategorie = z.kategorie
        kategorieManuell = true
        // Finanzierung/Leasing: Laufzeit und Schlussrate gleich sichtbar machen.
        if posten.deutetAufLaufzeit { withAnimation { weitereOptionen = true } }
    }

    /// Kategorie (und bei neuen Posten die Art) aus Bezeichnung und Anbieter erkennen.
    private func erkenneKategorie() {
        guard istNeu, !kategorieManuell else { return }
        guard let v = KategorieErkennung.vorschlag(fuer: posten.name) ?? KategorieErkennung.vorschlag(fuer: posten.anbieter)
        else { return }
        let passendeArt: PostenArt = v == .gehalt ? .einnahme : (v == .sparen ? .sparen : .ausgabe)
        if !artManuell, passendeArt != posten.art, posten.art == .ausgabe || artAutomatisch {
            posten.art = passendeArt
            artAutomatisch = passendeArt != .ausgabe
        }
        posten.kategorie = posten.art == .ausgabe ? (passendeArt == .ausgabe ? v : .sonstiges) : posten.art.standardKategorie
    }

    /// Nach einem Wechsel der Art: Einnahmen und Sparen haben ihre feste Kategorie.
    private func passeKategorieAn() {
        if posten.art != .ausgabe {
            posten.kategorie = posten.art.standardKategorie
        } else if posten.kategorie == .gehalt || posten.kategorie == .sparen {
            let v = KategorieErkennung.vorschlag(fuer: posten.name)
            posten.kategorie = v == nil || v == .gehalt || v == .sparen ? .sonstiges : v!
        }
    }

    /// Übernimmt, was die Schnelleingabe verstanden hat, in die Felder.
    private func uebernimm(_ p: Posten) {
        var neu = p
        neu.id = posten.id
        posten = neu
        betragText = p.betrag == 0 ? "" : Zahl.text(p.betrag)
        kategorieManuell = false
    }

    /// Wählbare Jahre: dieses Jahr bis +8, plus ein bereits gespeichertes.
    private func jahre(mit vorhanden: Int?) -> [Int] {
        let h = Monate.heute().jahr
        var liste = Array(h...(h + 8))
        if let v = vorhanden, !liste.contains(v) { liste.insert(v, at: 0) }
        return liste.sorted()
    }

    /// Posten genau so, wie „Sichern“ ihn speichern würde.
    private func gebaut() -> Posten? {
        guard let betrag else { return nil }
        var p = posten
        p.betrag = betrag
        p.endetAm = hatEnde && !p.istEinmalig ? Monate.schluessel(jahr: endeJahr, monat: endeMonat) : nil
        p.bindungBis = laufzeit == .bindung && !p.istEinmalig ? Monate.schluessel(jahr: endeJahr, monat: endeMonat) : nil
        if !zeigtKuendigungsfrist { p.kuendigungsfrist = nil }
        p.schlussrate = hatEnde && hatSchlussrate && !p.istEinmalig ? Zahl.wert(schlussrateText) : nil
        if p.art == .ausgabe && ohneRand(p.anbieter).isEmpty {
            if !istNeu, nameIstAnbieter, ZweckErkennung.nenntZweck(alterName) {
                // Umbenannt in einen Anbieter: Der alte Name sagte, wofür – er bleibt die Bezeichnung.
                p.anbieter = ohneRand(p.name)
                p.name = alterName
            } else if istNeu, let t = ZweckErkennung.aufteilen(ohneRand(p.name)) {
                // „ADAC Kfz-Versicherung“ → Kfz-Versicherung · ADAC
                p.name = t.zweck
                p.anbieter = t.anbieter
            }
        }
        return p.bereinigt
    }

    /// Wie die Schlussrate bezahlt wird – automatisch verwaltete Posten (Schlussrate, Anschluss) steuern das nicht selbst.
    private func zahlung(fuer p: Posten) -> SchlussrateZahlung? {
        p.gehoertZu != nil ? nil : (p.schlussrate != nil ? schlussrateZahlung : .offen)
    }

    /// Speichert, ohne den Editor zu schließen (z. B. bevor „Betrag ändert sich ab …“ übernommen wird).
    /// Ohne Änderung passiert nichts – dann gibt es auch keinen leeren Rückgängig-Schritt.
    private func speichern() {
        guard kannSichern, let p = gebaut() else { return }
        let vorher = store.daten.posten.first { $0.id == p.id }
        if let vorher, vorher == p, store.schlussrateZahlung(vorher) == (zahlung(fuer: p) ?? store.schlussrateZahlung(vorher)) {
            return
        }
        store.speichere(p, schlussrate: zahlung(fuer: p), anschlussRate: Zahl.wert(anschlussRateText) ?? p.betrag)
    }

    /// Posten so, wie er gespeichert würde – für die Vorschau der Umrechnung.
    private var vorschau: Posten? {
        guard let b = betrag else { return nil }
        var p = posten
        p.betrag = b
        p.endetAm = hatEnde ? Monate.schluessel(jahr: endeJahr, monat: endeMonat) : nil
        return p.bereinigt
    }

    private var kannSichern: Bool {
        !posten.name.trimmingCharacters(in: .whitespaces).isEmpty && betrag != nil
            && (!hatEnde || !hatSchlussrate || Zahl.wert(schlussrateText) != nil)
            && (schlussrateZahlung != .anschluss || anschlussRateText.isEmpty || Zahl.wert(anschlussRateText) != nil)
    }

    /// Kündigungsfrist ist nur sinnvoll, wenn sich der Vertrag verlängert (Bindung oder Jahres-/Quartalszahlung).
    private var zeigtKuendigungsfrist: Bool {
        posten.art == .ausgabe && laufzeit != .endet && (laufzeit == .bindung || posten.rhythmus != .monatlich)
    }

    /// Nächster Kündigungstermin mit den Angaben im Editor.
    private var kuendigungsTermin: (stichtag: Int, letzterMonat: Int)? {
        var p = posten
        p.endetAm = nil
        p.bindungBis = laufzeit == .bindung ? Monate.schluessel(jahr: endeJahr, monat: endeMonat) : nil
        return p.kuendigungsTermin(ab: Monate.aktuellerIndex())
    }

    /// Was das Ansparen der Schlussrate pro Monat kosten würde.
    private var schlussrateProMonat: Double? {
        guard let s = Zahl.wert(schlussrateText) else { return nil }
        let faellig = Monate.index(jahr: endeJahr, monat: endeMonat) + 1
        return Zahl.cent(s / Double(max(faellig - Monate.aktuellerIndex(), 1)))
    }

    var body: some View {
        NavigationStack {
            Form {
                if zeigeSchnelleingabe {
                    Section {
                        SchnelleingabeFeld(text: $schnellText, fertig: { p in
                            store.legeAn(p)
                            dismiss()
                        }, unvollstaendig: { p in
                            uebernimm(p)
                        })
                    } footer: {
                        Text("Eine Zeile reicht: Name, Betrag, Rhythmus und Tag. Ohne Rhythmus gilt „monatlich“, ein „+“ vorne macht eine Einnahme daraus. Oder unten alles einzeln ausfüllen.")
                    }
                }
                Section {
                    TextField("Bezeichnung", text: $posten.name, prompt: Text(beispielName))
                    if posten.art == .ausgabe {
                        TextField("Anbieter", text: $posten.anbieter, prompt: Text("optional, z. B. HUK"))
                    }
                    let knoepfe = zwecke
                    if !knoepfe.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(nameIstAnbieter ? "„\(ohneRand(posten.name))“ ist der Anbieter. Wofür zahlst du?" : "Wofür?")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            FlowZeilen(abstand: 6) {
                                ForEach(knoepfe, id: \.self) { z in
                                    let gewaehlt = !nameIstAnbieter && ohneRand(posten.name) == z.text
                                    Button {
                                        waehle(z)
                                    } label: {
                                        Chip(text: z.text, farbe: gewaehlt ? z.kategorie.farbe : nil, betont: gewaehlt)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }
                    Picker("Art", selection: Binding(
                        get: { posten.art },
                        set: { posten.art = $0; artManuell = true; passeKategorieAn() })) {
                        ForEach(PostenArt.allCases) { a in
                            Text(a.einzahl).tag(a)
                        }
                    }
                    // Einnahmen und Sparposten haben ihre feste Kategorie – gewählt wird nur bei Ausgaben.
                    if posten.art == .ausgabe {
                        Picker("Kategorie", selection: Binding(
                            get: { posten.kategorie },
                            set: { posten.kategorie = $0; kategorieManuell = true })) {
                            ForEach(Kategorie.allCases.filter { ($0 != .gehalt && $0 != .sparen) || $0 == posten.kategorie }) { k in
                                Label(k.titel, systemImage: k.symbol).tag(k)
                            }
                        }
                    }
                }

                Section {
                    TextField("Betrag in €", text: $betragText, prompt: Text("0,00"))
                        .multilineTextAlignment(.trailing)
                    if !istNeu && !posten.istEinmalig {
                        Button("Betrag ändert sich ab einem Monat …") {
                            zeigeBetragsaenderung = true
                        }
                    }
                    Picker("Rhythmus", selection: $posten.rhythmus) {
                        ForEach(Rhythmus.allCases) { r in
                            Text(r.titel.capitalized).tag(r)
                        }
                    }
                    if posten.rhythmus != .monatlich {
                        Picker(posten.rhythmus == .vierteljaehrlich || posten.rhythmus == .halbjaehrlich
                               ? "Erstmals fällig im" : "Fällig im",
                               selection: $posten.monat) {
                            Text("nicht festgelegt").tag(Int?.none)
                            ForEach(1...12, id: \.self) { m in
                                Text(Monate.name(m)).tag(Int?.some(m))
                            }
                        }
                    }
                    if posten.istEinmalig || posten.rhythmus == .zweijaehrlich {
                        Picker(posten.istEinmalig ? "Jahr" : "Nächstes Mal im Jahr", selection: $posten.jahr) {
                            Text("nicht festgelegt").tag(Int?.none)
                            ForEach(jahre(mit: posten.jahr), id: \.self) { j in
                                Text(String(j)).tag(Int?.some(j))
                            }
                        }
                    }
                    Picker(posten.rhythmus != .monatlich ? "Tag" : (posten.art == .einnahme ? "Eingang am" : "Abbuchung am"),
                           selection: $posten.tag) {
                        Text("ohne festen Tag").tag(Int?.none)
                        ForEach(1...31, id: \.self) { d in
                            Text("\(String(d)).").tag(Int?.some(d))
                        }
                    }
                } header: {
                    Text("Betrag & Fälligkeit")
                } footer: {
                    if posten.istEinmalig {
                        Text("Für Anschaffungen, Urlaub, Geschenke oder Reparaturen: Die App verteilt den Betrag auf die Monate bis dahin und zeigt, wie viel du monatlich zurücklegen solltest. Danach zählt der Posten nicht mehr mit.")
                    } else if posten.rhythmus != .monatlich {
                        Text("Gib den tatsächlichen Betrag pro Zahlung ein – die App rechnet ihn automatisch auf den Monat um.")
                    }
                }

                if let v = vorschau, v.istEinmalig, v.faelligIndex != nil {
                    Section("Ansparen") {
                        if v.art == .einnahme {
                            LabeledContent("Zählt im", value: Monate.titel(index: v.faelligIndex ?? 0))
                        } else {
                            LabeledContent("Ansparen ab", value: Monate.titel(index: v.seitIndex ?? Monate.aktuellerIndex()))
                            LabeledContent("Monate bis dahin", value: String(v.ansparMonate))
                            LabeledContent("Pro Monat zurücklegen") {
                                Text(v.monatsbetrag.euro)
                                    .fontWeight(.semibold)
                                    .monospacedDigit()
                            }
                        }
                    }
                } else if let v = vorschau, v.rhythmus != .monatlich, !v.istEinmalig {
                    Section("Umgerechnet") {
                        LabeledContent("Pro Monat zurücklegen") {
                            Text(v.monatsbetrag.euro)
                                .fontWeight(.semibold)
                                .monospacedDigit()
                        }
                        LabeledContent("Pro Jahr", value: (v.monatsbetrag * 12).euro)
                        if !v.faelligeMonate.isEmpty {
                            LabeledContent("Zahlungsmonate",
                                           value: v.faelligeMonate.map { Monate.kurz($0) }.joined(separator: ", "))
                        }
                    }
                }

                if weitereOptionen && !posten.istEinmalig {
                    Section {
                        Picker("Laufzeit", selection: $laufzeit) {
                            Text("Unbefristet").tag(LaufzeitArt.unbefristet)
                            Text("Zahlung endet (z. B. Finanzierung)").tag(LaufzeitArt.endet)
                            Text("Mindestlaufzeit, läuft danach weiter").tag(LaufzeitArt.bindung)
                        }
                        if laufzeit != .unbefristet {
                            Picker(laufzeit == .endet ? "Letzte Zahlung im" : "Gebunden bis einschließlich", selection: $endeMonat) {
                                ForEach(1...12, id: \.self) { m in
                                    Text(Monate.name(m)).tag(m)
                                }
                            }
                            Picker("Jahr", selection: $endeJahr) {
                                ForEach(jahre(mit: endeJahr), id: \.self) { j in
                                    Text(String(j)).tag(j)
                                }
                            }
                        }
                        if zeigtKuendigungsfrist {
                            Picker("Kündigungsfrist", selection: $posten.kuendigungsfrist) {
                                Text("unbekannt").tag(Int?.none)
                                Text("1 Monat").tag(Int?.some(1))
                                ForEach([2, 3, 6], id: \.self) { m in
                                    Text("\(m) Monate").tag(Int?.some(m))
                                }
                            }
                            if let k = kuendigungsTermin {
                                Text("Kündigen bis spätestens \(Monate.monatsende(index: k.stichtag)) – die App erinnert dich zwei Monate vorher.")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        if laufzeit == .endet {
                            Toggle("Am Ende bleibt eine Schlussrate", isOn: $hatSchlussrate)
                            if hatSchlussrate {
                                TextField("Schlussrate in €", text: $schlussrateText, prompt: Text("z. B. 9.800"))
                                    .multilineTextAlignment(.trailing)
                                Picker("Schlussrate bezahlen", selection: $schlussrateZahlung) {
                                    Text("Noch offen").tag(SchlussrateZahlung.offen)
                                    Text("Ansparen").tag(SchlussrateZahlung.ansparen)
                                    Text("Anschlussfinanzierung").tag(SchlussrateZahlung.anschluss)
                                }
                                let faellig = Monate.titel(index: Monate.index(jahr: endeJahr, monat: endeMonat) + 1)
                                switch schlussrateZahlung {
                                case .offen:
                                    Text("Die Übersicht erinnert dich, bis du dich entschieden hast.")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                case .ansparen:
                                    if let pm = schlussrateProMonat {
                                        Text("\(pm.euro) im Monat bis \(faellig) – läuft über deine Rücklagen.")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                case .anschluss:
                                    TextField("Voraussichtliche Monatsrate", text: $anschlussRateText,
                                              prompt: Text(betragText.isEmpty ? "z. B. 250" : betragText))
                                        .multilineTextAlignment(.trailing)
                                    Text("Ab \(faellig) läuft die neue Rate als eigener Posten weiter – es wird also nichts frei. Leer gelassen: wie die jetzige Rate. Sobald die Konditionen feststehen, trägst du Rate und Ende dort ein.")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                    } header: {
                        Text("Laufzeit & Kündigung")
                    } footer: {
                        switch laufzeit {
                        case .endet:
                            Text("Nach der letzten Zahlung zählt der Posten nicht mehr mit. Bleibt eine Schlussrate (typisch bei Autofinanzierungen), trag sie ein – sonst verspricht die App mehr freies Geld, als du wirklich hast.")
                        case .bindung:
                            Text("Der Vertrag läuft nach der Bindung weiter und kostet weiter Geld. Der Wechsel-Wecker erinnert dich zwei Monate vor Ende der Bindung – mit Kündigungsfrist zwei Monate vor dem letzten Kündigungstag –, damit du vergleichen, neu verhandeln oder kündigen kannst.")
                        case .unbefristet:
                            if posten.rhythmus != .monatlich && posten.art == .ausgabe {
                                Text("Verlängert sich der Vertrag jedes Jahr (Versicherung, Mitgliedschaft)? Mit Kündigungsfrist erinnert dich die App rechtzeitig, solange du noch kündigen kannst.")
                            } else {
                                Text("Hat der Vertrag eine Mindestlaufzeit (Handy, Internet, Strom) oder endet die Zahlung (Finanzierung, Ratenkauf)? Dann hier auswählen.")
                            }
                        }
                    }
                }

                if posten.art == .sparen && ruecklagenkontoAn {
                    Section {
                        Toggle("Fließt aufs \(kontoName)", isOn: $posten.aufRuecklagenkonto)
                    } footer: {
                        Text("Dann zählt dieser Betrag beim Rücklagen-Check mit – zusammen mit den Rücklagen für deine Jahreszahlungen.")
                    }
                }

                if weitereOptionen {
                    Section {
                        Toggle("In Berechnung einbeziehen", isOn: $posten.aktiv)
                        TextField("Notiz", text: $posten.notiz, prompt: Text("optional"), axis: .vertical)
                            .lineLimit(1...4)
                    } footer: {
                        Text("Ausgeschaltete Posten (z. B. pausierte Abos) bleiben gespeichert, zählen aber nicht mit.")
                    }
                } else {
                    Section {
                        Button {
                            withAnimation { weitereOptionen = true }
                        } label: {
                            Label(posten.istEinmalig ? "Weitere Optionen: Notiz, pausieren"
                                                     : "Weitere Optionen: Laufzeit, Kündigung, Notiz, pausieren",
                                  systemImage: "chevron.down")
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(.secondary)
                    }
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
            // Kategorie beim Tippen erkennen – nur bei neuen Posten und solange nicht selbst gewählt.
            .onChange(of: posten.name) { _, _ in erkenneKategorie() }
            .onChange(of: posten.anbieter) { _, _ in erkenneKategorie() }
            .onAppear {
                schlussrateZahlung = store.schlussrateZahlung(posten)
                if let r = store.anschlussRate(posten) { anschlussRateText = Zahl.text(r) }
            }
            .sheet(isPresented: $zeigeBetragsaenderung) {
                // Was im Editor schon geändert wurde, wird vorher gespeichert – sonst ginge es verloren.
                BetragsaenderungView(posten: gebaut() ?? posten, vorher: { speichern() }) { dismiss() }
            }
            .onChange(of: posten.rhythmus) { _, neu in
                let h = Monate.heute()
                if neu == .einmalig {
                    let naechster = Monate.ausIndex(Monate.aktuellerIndex() + 1)
                    if posten.monat == nil { posten.monat = naechster.monat }
                    if posten.jahr == nil { posten.jahr = naechster.jahr }
                } else if neu != .monatlich && posten.monat == nil {
                    posten.monat = h.monat
                }
                if neu == .zweijaehrlich && posten.jahr == nil {
                    posten.jahr = h.jahr
                }
            }
            .confirmationDialog("„\(posten.anzeigeName)“ löschen?",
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
        guard let p = gebaut() else { return }
        store.speichere(p, schlussrate: zahlung(fuer: p), anschlussRate: Zahl.wert(anschlussRateText) ?? p.betrag)
        dismiss()
    }

    private var beispielName: String {
        switch posten.art {
        case .ausgabe: return "z. B. Kfz-Versicherung"
        case .einnahme: return "z. B. Gehalt"
        case .sparen: return "z. B. ETF-Sparplan"
        }
    }
}

// MARK: - Betrag ändert sich ab …

/// Neuer Betrag ab einem bestimmten Monat (z. B. Mieterhöhung, teureres Abo).
/// Bis zum Vormonat gilt der alte Betrag, der Verlauf bleibt korrekt.
struct BetragsaenderungView: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss

    let posten: Posten
    /// Wird vor dem Übernehmen aufgerufen (z. B. um Änderungen im Editor zu speichern).
    var vorher: (() -> Void)? = nil
    /// Wird nach dem Übernehmen aufgerufen (z. B. um auch den Editor zu schließen).
    var danach: (() -> Void)? = nil

    @State private var betragText = ""
    @State private var monat: Int
    @State private var jahr: Int

    init(posten: Posten, vorher: (() -> Void)? = nil, danach: (() -> Void)? = nil) {
        self.posten = posten
        self.vorher = vorher
        self.danach = danach
        let naechster = Monate.ausIndex(Monate.aktuellerIndex() + 1)
        _monat = State(initialValue: naechster.monat)
        _jahr = State(initialValue: naechster.jahr)
    }

    private var abIndex: Int { Monate.index(jahr: jahr, monat: monat) }

    var body: some View {
        let neu = Zahl.wert(betragText)
        NavigationStack {
            Form {
                Section {
                    LabeledContent("Bisher", value: "\(posten.betrag.euro) \(posten.rhythmus.kurz)")
                    TextField("Neuer Betrag in €", text: $betragText, prompt: Text("0,00"))
                        .multilineTextAlignment(.trailing)
                    Picker("Gilt ab", selection: $monat) {
                        ForEach(1...12, id: \.self) { m in
                            Text(Monate.name(m)).tag(m)
                        }
                    }
                    Picker("Jahr", selection: $jahr) {
                        let h = Monate.heute().jahr
                        ForEach((h - 1)...(h + 5), id: \.self) { j in
                            Text(String(j)).tag(j)
                        }
                    }
                } footer: {
                    if let neu {
                        Text("Bis \(Monate.titel(index: abIndex - 1)) rechnet die App mit \(posten.betrag.euro), ab \(Monate.titel(index: abIndex)) mit \(neu.euro). Trag Erhöhungen am besten gleich ein, wenn der Brief kommt.")
                    }
                }
            }
            .formStyle(.grouped)
            .navigationTitle("„\(posten.anzeigeName)“: neuer Betrag")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Abbrechen") { dismiss() }
                        .keyboardShortcut(.cancelAction)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Übernehmen") {
                        guard let neu else { return }
                        vorher?()
                        store.aendereBetrag(posten, auf: neu, abIndex: abIndex)
                        dismiss()
                        danach?()
                    }
                    .keyboardShortcut(.defaultAction)
                    .disabled(neu == nil)
                }
            }
        }
        .frame(minWidth: 440, idealWidth: 480, minHeight: 320, idealHeight: 360)
    }
}
