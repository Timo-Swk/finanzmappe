import Foundation

// MARK: - Vorausschau aus dem Kontoauszug
//
// Die App lernt aus den eingelesenen Umsätzen zweierlei und schlägt es rechtzeitig vor (ein Klick, ⌘Z-fähig):
// – seltene, aber wiederkehrende Abbuchungen ohne Posten (vierteljährlich, halbjährlich, jährlich), damit dafür
//   Rücklagen gebildet werden, bevor sie fällig sind;
// – Monate, in denen letztes Jahr deutlich mehr Geld wegging als sonst (z. B. Dezember), als einmalige Ausgabe
//   zum Ansparen.
// Beides erscheint nur in „Gerade wichtig“; „Nein danke“ blendet es aus.

/// Eine seltene, aber wiederkehrende Abbuchung ohne Posten.
struct SelteneZahlung: Identifiable {
    let kennung: String
    let name: String
    /// Betrag der letzten Abbuchung (positiv).
    let betrag: Double
    let rhythmus: Rhythmus
    let letzte: Umsatz
    /// Monate, in denen sie kam (aufsteigend).
    let monate: [Int]

    /// Nur einmal gesehen (vor knapp einem Jahr): Ob sie wiederkommt, ist eine Vermutung.
    var vermutet: Bool { monate.count == 1 }
    /// Monat der nächsten Abbuchung.
    var naechste: Int { (monate.last ?? 0) + rhythmus.monate }
    var id: String { "auszug-selten-\(kennung)" }
}

extension AppDaten {
    /// Einzelne Ausgaben ab diesem Betrag sind Einzelfälle (Reparatur, Möbel …) und zählen nicht als „teurer Monat“.
    static let einzelfallAb = 500.0

    /// Ist dieser Monat vollständig eingelesen?
    func monatAbgedeckt(_ k: Int) -> Bool {
        abgedeckt(Tage.monatsanfang(k)) && abgedeckt(Tage.monatsende(k))
    }

    // MARK: Seltene Abbuchungen

    /// Abbuchungen ohne Posten, die alle 3, 6 oder 12 Monate kommen (gleicher Zahlungspartner, Betrag ±10 %,
    /// dazwischen nichts). Zwei Mal reicht bei Lastschrift/Dauerauftrag, sonst drei Mal. Eine Lastschrift mit Mandat,
    /// die vor 9–11 Monaten genau einmal kam, ist vermutlich jährlich – dann warnt die App vor der nächsten.
    /// `offen`: Umsätze ohne Posten (siehe `offeneUmsaetze`).
    func selteneZahlungen(_ offen: [Umsatz], jetzt: Int) -> [SelteneZahlung] {
        let bekannt = Set(posten.compactMap { $0.umsatzKennung })
        let abgaenge = offen.filter { $0.betrag <= -AppDaten.vorschlagMindestbetrag && !bekannt.contains($0.kennung) }
        var liste: [SelteneZahlung] = []
        for (kennung, g) in Dictionary(grouping: abgaenge, by: { $0.kennung }) {
            let proMonat = Dictionary(grouping: g, by: { $0.monatIndex })
            guard proMonat.values.allSatisfy({ $0.count == 1 }),
                  let letzte = g.max(by: { $0.datum < $1.datum }) else { continue }
            let b = abs(letzte.betrag)
            guard g.allSatisfy({ abs(abs($0.betrag) - b) <= max(2, b * 0.1) }) else { continue }
            let monate = proMonat.keys.sorted()
            guard let erster = monate.first, let neuester = monate.last else { continue }
            // Ab der ersten Abbuchung bis heute muss alles eingelesen sein – sonst fehlen vielleicht nur Monate im Auszug.
            if erster + 1 <= jetzt - 1, !((erster + 1)...(jetzt - 1)).allSatisfy({ monatAbgedeckt($0) }) { continue }
            let rhythmus: Rhythmus
            if monate.count == 1 {
                guard !letzte.mandat.isEmpty, neuester >= jetzt - 11, neuester <= jetzt - 9 else { continue }
                rhythmus = .jaehrlich
            } else {
                let abstaende = zip(monate.dropFirst(), monate).map { paar in paar.0 - paar.1 }
                guard let a0 = abstaende.first, abstaende.allSatisfy({ $0 == a0 }) else { continue }
                if a0 == 3 {
                    rhythmus = .vierteljaehrlich
                } else if a0 == 6 {
                    rhythmus = .halbjaehrlich
                } else if a0 == 12 {
                    rhythmus = .jaehrlich
                } else {
                    continue
                }
                guard monate.count >= 3 || letzte.istLastschriftOderDauerauftrag else { continue }
                // Läuft noch: Die nächste Abbuchung steht noch aus.
                guard neuester + a0 >= jetzt else { continue }
            }
            liste.append(SelteneZahlung(kennung: kennung, name: letzte.schoenerName, betrag: b, rhythmus: rhythmus,
                                        letzte: letzte, monate: monate))
        }
        return liste.sorted { $0.naechste < $1.naechste }
    }

    /// Je seltene Abbuchung ein Vorschlag: zu einem passenden Posten zuordnen (dessen Termin dann aus dem Auszug
    /// kommt) oder als neuen Posten aufnehmen – damit die Rücklagen rechtzeitig dafür reichen.
    func selteneVorschlaege(_ offen: [Umsatz], abgleich a: Abgleich, jetzt: Int,
                            uebersprungen: Set<String> = []) -> [Vorschlag] {
        var liste: [Vorschlag] = []
        for z in selteneZahlungen(offen, jetzt: jetzt) {
            let t = z.letzte.teile
            let datum = Tage.text(z.letzte.tagNummer, mitJahr: true)
            let termin = "\(t.tag). \(Monate.name(t.monat))"

            // Passt ein Posten mit gleichem Rhythmus, der in diesen Monaten nicht gefunden wurde? Dann zuordnen.
            let passend = posten.filter { p in
                p.aktiv && p.ersetztDurch == nil && p.art == .ausgabe && p.rhythmus == z.rhythmus && p.betrag > 0
                    && p.umsatzKennung == nil
                    && !z.monate.contains { k in kette(p.id).contains { id in a.umsatz(fuer: id, monat: k) != nil } }
                    && abs(p.betrag - z.betrag) / p.betrag <= 0.15
            }
            // („Nein danke“ dort → stattdessen als neuen Posten anbieten.)
            if let p = passend.min(by: { abs($0.betrag - z.betrag) < abs($1.betrag - z.betrag) }),
               !uebersprungen.contains("auszug-zuordnen-\(z.kennung)-\(p.id.uuidString)") {
                let pid = p.id
                let kennung = z.kennung
                liste.append(Vorschlag(
                    id: "auszug-zuordnen-\(z.kennung)-\(p.id.uuidString)", symbol: "link",
                    titel: "Ist „\(z.name)“ dein Posten „\(p.anzeigeName)“?",
                    text: "Im Kontoauszug stehen \(z.betrag.euro) am \(datum), geplant hast du \(p.betrag.euro) \(p.rhythmus.kurz).",
                    knopf: "Ja, zuordnen",
                    erledigt: "„\(z.name)“ gehört jetzt zu „\(p.anzeigeName)“",
                    hilfe: "Die App erkennt die Zahlung dann künftig als „\(p.anzeigeName)“ und nimmt den Termin aus dem Kontoauszug (\(termin)). ⌘Z macht es rückgängig.",
                    anwenden: { d in
                        var d = d
                        for i in d.posten.indices where d.kette(pid).contains(d.posten[i].id) {
                            d.posten[i].umsatzKennung = kennung
                        }
                        if let i = d.posten.firstIndex(where: { $0.id == pid }) {
                            d.posten[i].monat = t.monat
                            d.posten[i].tag = t.tag
                        }
                        return d
                    }))
                continue
            }

            var neu = Posten(name: z.name, art: .ausgabe,
                             kategorie: KategorieErkennung.vorschlag(fuer: z.name) ?? .sonstiges,
                             betrag: z.betrag, rhythmus: z.rhythmus, tag: t.tag, monat: t.monat,
                             seit: Monate.schluessel(index: z.monate.first ?? jetzt))
            neu.umsatzKennung = z.kennung
            neu = neu.bereinigt
            let neuerPosten = neu
            let naechste = Monate.titel(index: z.naechste)
            let titel: String
            let text: String
            if z.vermutet {
                titel = "Jedes Jahr? \(z.name) · \(z.betrag.euro) im \(Monate.name(t.monat))"
                text = "Letztes Jahr am \(datum) per Lastschrift abgebucht. Kommt das jährlich, plant die App es ein und legt bis dahin Geld dafür zurück."
            } else {
                titel = "Nicht eingeplant: \(z.name) · \(z.betrag.euro) \(z.rhythmus.kurz)"
                text = "Laut Kontoauszug \(z.rhythmus.titel), zuletzt am \(datum) – als Nächstes wohl im \(naechste). Eingeplant legt die App rechtzeitig Geld dafür zurück."
            }
            liste.append(Vorschlag(
                id: z.id, symbol: "calendar.badge.plus",
                titel: titel, text: text,
                knopf: "Einplanen",
                erledigt: "„\(neuerPosten.anzeigeName)“ eingeplant",
                hilfe: "Legt einen Posten an (\(z.rhythmus.titel), am \(termin), Kategorie geraten – im Editor änderbar). ⌘Z macht es rückgängig.",
                anwenden: { d in
                    var d = d
                    d.posten.append(neuerPosten)
                    return d
                }))
        }
        return liste
    }

    // MARK: Teure Monate

    /// Ausgaben ohne Posten (Alltag, Einkäufe, Bargeld) je vollständig eingelesenem Monat, ohne Einzelfälle ab 500 €.
    func alltagProMonat(_ offen: [Umsatz]) -> [Int: Double] {
        var summe: [Int: Double] = [:]
        for k in Set(umsaetze.map { $0.monatIndex }) where monatAbgedeckt(k) { summe[k] = 0 }
        for u in offen where u.betrag < 0 && -u.betrag < AppDaten.einzelfallAb {
            if let s = summe[u.monatIndex] { summe[u.monatIndex] = s - u.betrag }
        }
        return summe
    }

    /// Ging in einem der nächsten drei Monate letztes Jahr deutlich mehr Geld weg als sonst (mindestens 150 € und
    /// 30 % über dem üblichen Monat), schlägt die App vor, den Mehrbetrag als einmalige Ausgabe einzuplanen und bis
    /// dahin anzusparen. Schon eingeplante einmalige Ausgaben in dem Monat zählen ab. Nur der nächste solche Monat.
    func teureMonate(_ offen: [Umsatz], jetzt: Int, uebersprungen: Set<String> = []) -> [Vorschlag] {
        let alltag = alltagProMonat(offen)
        for ziel in (jetzt + 1)...(jetzt + 3) {
            let id = "vorschau-teuer-\(Monate.schluessel(index: ziel))"
            let vorjahr = ziel - 12
            guard !uebersprungen.contains(id), let teuer = alltag[vorjahr] else { continue }
            let andere = alltag.filter { $0.key != vorjahr }.map { $0.value }.sorted()
            guard andere.count >= 4 else { continue }
            let normal = andere[andere.count / 2]
            let mehr = teuer - normal
            guard mehr >= max(150, normal * 0.3) else { continue }
            let geplant = posten
                .filter { $0.aktiv && $0.art == .ausgabe && $0.istEinmalig && $0.faelligIndex == ziel }
                .reduce(0.0) { $0 + $1.betrag }
            let betrag = ((mehr - geplant) / 50).rounded(.down) * 50
            guard betrag >= 100 else { continue }

            // Wo das Geld hinging: die zwei Zahlungspartner mit dem größten Plus gegenüber einem üblichen Monat.
            var plus: [String: Double] = [:]
            for u in offen where u.betrag < 0 && -u.betrag < AppDaten.einzelfallAb && alltag[u.monatIndex] != nil {
                let name = u.istBargeld ? "Bargeld" : u.schoenerName
                if u.monatIndex == vorjahr {
                    plus[name, default: 0] -= u.betrag
                } else {
                    plus[name, default: 0] += u.betrag / Double(andere.count)
                }
            }
            let wo = plus.filter { $0.value >= 30 }.sorted { $0.value > $1.value }.prefix(2).map { $0.key }
            let woText = wo.isEmpty ? "" : ", vor allem bei \(wo.joined(separator: " und "))"

            let t = Monate.ausIndex(ziel)
            let monatName = Monate.name(t.monat)
            let neu = Posten(name: "Mehr Ausgaben im \(monatName)", art: .ausgabe, kategorie: .lebenshaltung,
                             betrag: betrag, rhythmus: .einmalig, monat: t.monat,
                             notiz: "Von der App vorgeschlagen: Im \(Monate.titel(index: vorjahr)) ging laut Kontoauszug rund \(mehr.euroGerundet) mehr weg als in einem üblichen Monat.",
                             jahr: t.jahr, seit: Monate.schluessel(index: jetzt)).bereinigt
            return [Vorschlag(
                id: id, symbol: "chart.line.uptrend.xyaxis",
                titel: "Im \(monatName) gibst du mehr aus: letztes Jahr rund \(mehr.euroGerundet) mehr als sonst",
                text: "So steht es im Kontoauszug\(woText). Vorschlag: \(betrag.euroGerundet) für den \(monatName) einplanen und bis dahin zurücklegen.",
                knopf: "Einplanen",
                erledigt: "\(betrag.euroGerundet) für den \(monatName) eingeplant",
                hilfe: "Legt eine einmalige Ausgabe im \(monatName) an, die bis dahin angespart wird. Einzelne Ausgaben ab 500 € zählen nicht mit. ⌘Z macht es rückgängig.",
                anwenden: { d in
                    var d = d
                    d.posten.append(neu)
                    return d
                })]
        }
        return []
    }
}
