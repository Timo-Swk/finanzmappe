import Foundation

// MARK: - Schnelleingabe in einer Zeile

/// Versteht eine Zeile wie „Netflix 13,99 monatlich am 15.“ oder „Kfz-Versicherung 480 jährlich im März“
/// und macht daraus einen Posten. Ohne Rhythmus-Angabe gilt „monatlich“. Ein „+“ am Anfang (oder ein
/// Gehalt-Begriff) macht eine Einnahme daraus, Spar-Begriffe einen Sparposten.
enum Schnelleingabe {
    struct Ergebnis {
        var posten: Posten
        /// Ein Betrag wurde gefunden.
        var betragErkannt: Bool
        /// Nur ein mehrdeutiger Anbieter („ADAC 120 jährlich“): Er steht im Anbieter-Feld, der Editor fragt noch „Wofür?“.
        var fehltZweck: Bool { posten.name.isEmpty && !posten.anbieter.isEmpty }
        /// Name und Betrag sind da – Enter kann direkt speichern.
        var vollstaendig: Bool { betragErkannt && !posten.name.isEmpty }

        /// Was die App verstanden hat, z. B. „Ausgabe · Abos · 13,99 € monatlich am 15.“
        var beschreibung: String {
            let p = posten
            var teile = [p.art.einzahl, p.kategorie.titel]
            if !p.anbieter.isEmpty { teile.append("Anbieter \(p.anbieter)") }
            guard betragErkannt else {
                teile.append("Betrag fehlt")
                return teile.joined(separator: " · ")
            }
            var wann = "\(p.betrag.euro) \(p.rhythmus.titel)"
            let monatName = p.monat.map { Monate.name($0) }
            switch p.rhythmus {
            case .monatlich:
                break
            case .einmalig:
                if let m = monatName { wann += " im \(m)" + (p.jahr.map { " \(String($0))" } ?? "") }
            case .vierteljaehrlich, .halbjaehrlich:
                if let m = monatName { wann += ", erstmals im \(m)" }
            case .jaehrlich:
                if let m = monatName { wann += " im \(m)" }
            case .zweijaehrlich:
                if let m = monatName { wann += ", nächstes Mal im \(m)" + (p.jahr.map { " \(String($0))" } ?? "") }
            }
            if let t = p.tag { wann += " am \(t)." }
            if let s = p.seit, let i = Monate.index(schluessel: s) { wann += " ab \(Monate.titel(index: i))" }
            teile.append(wann)
            return teile.joined(separator: " · ")
        }
    }

    private static let monate: [String: Int] = [
        "januar": 1, "jan": 1, "jänner": 1, "februar": 2, "feb": 2, "märz": 3, "maerz": 3, "mär": 3, "mrz": 3,
        "april": 4, "apr": 4, "mai": 5, "juni": 6, "jun": 6, "juli": 7, "jul": 7, "august": 8, "aug": 8,
        "september": 9, "sep": 9, "sept": 9, "oktober": 10, "okt": 10, "november": 11, "nov": 11,
        "dezember": 12, "dez": 12,
    ]

    private static let rhythmen: [String: Rhythmus] = [
        "monatlich": .monatlich, "mtl": .monatlich, "monatl": .monatlich,
        "jährlich": .jaehrlich, "jaehrlich": .jaehrlich, "jährl": .jaehrlich, "jaehrl": .jaehrlich, "jährliche": .jaehrlich,
        "vierteljährlich": .vierteljaehrlich, "vierteljaehrlich": .vierteljaehrlich, "quartalsweise": .vierteljaehrlich,
        "quartal": .vierteljaehrlich, "quartalsmäßig": .vierteljaehrlich,
        "halbjährlich": .halbjaehrlich, "halbjaehrlich": .halbjaehrlich,
        "zweijährlich": .zweijaehrlich, "zweijaehrlich": .zweijaehrlich,
        "einmalig": .einmalig, "einmal": .einmalig,
    ]

    /// Füllwörter, die nicht in den Namen gehören.
    private static let fuellwoerter: Set<String> = [
        "am", "im", "zum", "pro", "je", "jeden", "jede", "jedes", "ab", "für", "fuer", "€", "euro", "eur",
        "einnahme", "ausgabe", "alle", "jahre", "monat", "jahr", "den", "dem", "der", "des",
    ]

    static func verstehe(_ zeile: String, heute: (jahr: Int, monat: Int, tag: Int) = Monate.heute()) -> Ergebnis? {
        var text = zeile.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        var einnahme = false
        if text.hasPrefix("+") {
            einnahme = true
            text = String(text.dropFirst()).trimmingCharacters(in: .whitespaces)
        }
        // „/Monat“, „/Jahr“ und Satzzeichen am Wortende sauber trennen.
        text = text.replacingOccurrences(of: "/", with: " / ")
        let roh = text.split(whereSeparator: { $0.isWhitespace }).map(String.init)
        let klein = roh.map { $0.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: ",;:!?")) }

        var betrag: Double?
        var rhythmus: Rhythmus?
        var tag: Int?
        var monat: Int?
        var jahr: Int?
        var seitMonat: Int?
        var verbraucht = Set<Int>()

        for i in klein.indices {
            let w = klein[i]
            let vorher = i > 0 ? klein[i - 1] : ""
            if w == "/" { verbraucht.insert(i); continue }

            // Rhythmus („monatlich“, „pro Monat“, „/Jahr“, „alle 2 Jahre“)
            if let r = rhythmen[w] { rhythmus = r; verbraucht.insert(i); continue }
            if w == "monat" || w == "monats" { if ["pro", "im", "/", "je", "jeden"].contains(vorher) { rhythmus = .monatlich }; verbraucht.insert(i); continue }
            if w == "jahr" { if ["pro", "im", "/", "je", "jedes"].contains(vorher) { rhythmus = .jaehrlich }; verbraucht.insert(i); continue }
            if w == "jahre", vorher == "2" { rhythmus = .zweijaehrlich; verbraucht.formUnion([i, i - 1]); continue }

            // Monat („im März“, „ab Januar“), danach evtl. ein Jahr
            let ohnePunkt = w.hasSuffix(".") ? String(w.dropLast()) : w
            if let m = monate[ohnePunkt] {
                if vorher == "ab" { seitMonat = m } else { monat = m }
                verbraucht.insert(i)
                if i + 1 < klein.count, let j = Int(klein[i + 1]), (2000...2100).contains(j) {
                    jahr = j
                    verbraucht.insert(i + 1)
                }
                continue
            }

            // Tag („am 15.“, „zum 1.“, „15.“)
            if w.hasSuffix("."), let t = Int(w.dropLast()), (1...31).contains(t) {
                tag = t; verbraucht.insert(i); continue
            }
            if ["am", "zum"].contains(vorher), let t = Int(w), (1...31).contains(t) {
                tag = t; verbraucht.insert(i); continue
            }

            // Betrag („13,99“, „13,99€“, „1.200“)
            if betrag == nil, !verbraucht.contains(i), w.first?.isNumber == true || w.first == "-",
               let b = Zahl.wert(w.replacingOccurrences(of: "eur", with: "")), b > 0 {
                // „2 Jahre“: die 2 ist kein Betrag.
                if i + 1 < klein.count, klein[i + 1] == "jahre" { continue }
                betrag = b
                verbraucht.insert(i)
                continue
            }
        }

        let name = roh.indices
            .filter { !verbraucht.contains($0) && !fuellwoerter.contains(klein[$0]) }
            .map { roh[$0] }
            .joined(separator: " ")
            .trimmingCharacters(in: CharacterSet(charactersIn: " ,;:-–"))

        let erkannt = KategorieErkennung.vorschlag(fuer: name)
        let art: PostenArt
        if einnahme || erkannt == .gehalt {
            art = .einnahme
        } else if erkannt == .sparen {
            art = .sparen
        } else {
            art = .ausgabe
        }
        let kategorie: Kategorie
        switch art {
        case .einnahme: kategorie = erkannt == .gehalt ? .gehalt : .sonstiges
        case .sparen: kategorie = .sparen
        case .ausgabe: kategorie = erkannt ?? .sonstiges
        }

        let r = rhythmus ?? .monatlich
        var p = Posten(name: name, art: art, kategorie: kategorie, betrag: betrag ?? 0, rhythmus: r, tag: tag)
        // Anbieter gehört ins eigene Feld: „ADAC Kfz-Versicherung“ → Kfz-Versicherung · ADAC; „ADAC“ allein → Wofür?
        if art == .ausgabe {
            if let t = ZweckErkennung.aufteilen(name) {
                p.name = t.zweck
                p.anbieter = t.anbieter
            } else if ZweckErkennung.istNurAnbieter(name, kategorie: kategorie) {
                p.anbieter = name
                p.name = ""
            }
        }
        let jetzt = Monate.index(jahr: heute.jahr, monat: heute.monat)
        switch r {
        case .monatlich:
            break
        case .einmalig:
            let m = monat ?? Monate.ausIndex(jetzt + 1).monat
            p.monat = m
            p.jahr = jahr ?? (Monate.index(jahr: heute.jahr, monat: m) >= jetzt ? heute.jahr : heute.jahr + 1)
        case .zweijaehrlich:
            p.monat = monat ?? heute.monat
            p.jahr = jahr ?? heute.jahr
        case .vierteljaehrlich, .halbjaehrlich, .jaehrlich:
            p.monat = monat ?? heute.monat
        }
        if let s = seitMonat {
            let j = Monate.index(jahr: heute.jahr, monat: s) >= jetzt ? heute.jahr : heute.jahr + 1
            p.seit = Monate.schluessel(jahr: jahr ?? j, monat: s)
        }
        return Ergebnis(posten: p, betragErkannt: betrag != nil)
    }
}
