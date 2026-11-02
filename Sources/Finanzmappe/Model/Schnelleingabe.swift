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
                if let m = monatName {
                    let jahrTeil = p.jahr.map { " \(String($0))" } ?? ""
                    if let t = p.tag { return (teile + [wann + " am \(t). \(m)\(jahrTeil)"]).joined(separator: " · ") }
                    wann += " im \(m)\(jahrTeil)"
                }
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

    /// Ein Datum wie „02.11.26“, „2.11.2026“, „02.11.“ oder „2026-11-02“ → (Tag, Monat, Jahr – falls genannt).
    static func datum(_ wort: String) -> (tag: Int, monat: Int, jahr: Int?)? {
        let teile: [Substring]
        let tagZuerst: Bool
        if wort.contains("-") {
            teile = wort.split(separator: "-", omittingEmptySubsequences: false)
            tagZuerst = false
            guard teile.count == 3, teile[0].count == 4 else { return nil }
        } else {
            var w = Substring(wort)
            if w.hasSuffix(".") { w = w.dropLast() }
            teile = w.split(separator: ".", omittingEmptySubsequences: false)
            tagZuerst = true
            // „02.11“ ohne Schlusspunkt sähe aus wie ein Betrag – nur mit Punkt oder Jahr ein Datum.
            guard teile.count == 3 || (teile.count == 2 && wort.hasSuffix(".")) else { return nil }
        }
        guard teile.allSatisfy({ !$0.isEmpty && $0.allSatisfy(\.isNumber) }) else { return nil }
        let zahlen = teile.compactMap { Int($0) }
        guard zahlen.count == teile.count else { return nil }
        let t: Int, m: Int
        var j: Int?
        if tagZuerst {
            guard teile[0].count <= 2, teile[1].count <= 2 else { return nil }
            t = zahlen[0]; m = zahlen[1]
            if teile.count == 3 {
                guard teile[2].count == 2 || teile[2].count == 4 else { return nil }
                j = teile[2].count == 2 ? 2000 + zahlen[2] : zahlen[2]
            }
        } else {
            j = zahlen[0]; m = zahlen[1]; t = zahlen[2]
        }
        guard (1...12).contains(m), (1...31).contains(t) else { return nil }
        if let j, !(2000...2100).contains(j) { return nil }
        return (t, m, j)
    }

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
        /// Ein Tag mit Monat wurde genannt („02.11.26“, „heute“) – dann gilt das nächstgelegene Datum,
        /// auch wenn es heute oder schon vorbei ist.
        var genauesDatum = false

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

            // Datum („02.11.26“, „2.11.2026“, „02.11.“) – vor dem Betrag prüfen, sonst wäre es eine Zahl.
            if let d = datum(w) {
                if vorher == "ab" {
                    seitMonat = d.monat; jahr = d.jahr ?? jahr
                    verbraucht.insert(i); continue
                }
                tag = d.tag; monat = d.monat; jahr = d.jahr ?? jahr
                genauesDatum = true
                verbraucht.insert(i); continue
            }
            // „heute“, „gestern“, „morgen“
            if let versatz = ["heute": 0, "gestern": -1, "morgen": 1][w] {
                var t = heute.tag + versatz, i0 = Monate.index(jahr: heute.jahr, monat: heute.monat)
                if t < 1 { i0 -= 1; let v = Monate.ausIndex(i0); t = Monate.anzahlTage(jahr: v.jahr, monat: v.monat) }
                if t > Monate.anzahlTage(jahr: heute.jahr, monat: heute.monat) { i0 += 1; t = 1 }
                let d = Monate.ausIndex(i0)
                tag = t; monat = d.monat; jahr = d.jahr
                genauesDatum = true
                verbraucht.insert(i); continue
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
            .map { roh[$0].trimmingCharacters(in: CharacterSet(charactersIn: ",;:")) }
            .filter { !$0.isEmpty }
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
        // Anbieter gehört ins eigene Feld: „ADAC Kfz-Versicherung“ → Kfz-Versicherung · ADAC
        if art == .ausgabe, let t = ZweckErkennung.aufteilen(name) {
            p.name = t.zweck
            p.anbieter = t.anbieter
        }
        let jetzt = Monate.index(jahr: heute.jahr, monat: heute.monat)
        switch r {
        case .monatlich:
            break
        case .einmalig:
            if let m = monat {
                p.monat = m
                if let j = jahr {
                    p.jahr = j
                } else if genauesDatum {
                    // „02.11.“: das nächstgelegene Datum (im Januar ist „20.12.“ der letzte Dezember).
                    p.jahr = [heute.jahr - 1, heute.jahr, heute.jahr + 1]
                        .min { abs(Monate.index(jahr: $0, monat: m) - jetzt) < abs(Monate.index(jahr: $1, monat: m) - jetzt) }
                } else {
                    // „im Juli“: das nächste Mal, dass dieser Monat kommt.
                    p.jahr = Monate.index(jahr: heute.jahr, monat: m) >= jetzt ? heute.jahr : heute.jahr + 1
                }
            } else {
                // Ohne Datum: heute.
                p.monat = heute.monat
                p.jahr = heute.jahr
                if p.tag == nil { p.tag = heute.tag }
            }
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
