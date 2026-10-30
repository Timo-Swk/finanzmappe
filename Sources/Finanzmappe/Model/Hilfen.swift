import Foundation

enum Monate {
    static let deutsch = Locale(identifier: "de_DE")

    static let kalender: Calendar = {
        var k = Calendar(identifier: .gregorian)
        k.locale = Locale(identifier: "de_DE")
        k.firstWeekday = 2
        return k
    }()

    static func name(_ monat: Int) -> String {
        guard (1...12).contains(monat) else { return "?" }
        return kalender.standaloneMonthSymbols[monat - 1]
    }

    static func kurz(_ monat: Int) -> String {
        guard (1...12).contains(monat) else { return "?" }
        return kalender.shortStandaloneMonthSymbols[monat - 1]
    }

    /// Fortlaufende Monatsnummer, praktisch zum Vergleichen und Rechnen.
    static func index(jahr: Int, monat: Int) -> Int {
        jahr * 12 + (monat - 1)
    }

    static func ausIndex(_ i: Int) -> (jahr: Int, monat: Int) {
        (i / 12, i % 12 + 1)
    }

    /// Monatsschlüssel im Format "2026-09".
    static func schluessel(jahr: Int, monat: Int) -> String {
        "\(jahr)-" + (monat < 10 ? "0\(monat)" : "\(monat)")
    }

    static func schluessel(index i: Int) -> String {
        let t = ausIndex(i)
        return schluessel(jahr: t.jahr, monat: t.monat)
    }

    static func index(schluessel: String) -> Int? {
        let t = schluessel.split(separator: "-").compactMap { Int($0) }
        guard t.count == 2, (1...12).contains(t[1]) else { return nil }
        return index(jahr: t[0], monat: t[1])
    }

    static func aktuellerIndex() -> Int {
        let h = heute()
        return index(jahr: h.jahr, monat: h.monat)
    }

    static func titel(index i: Int) -> String {
        let t = ausIndex(i)
        return titel(jahr: t.jahr, monat: t.monat)
    }

    static func titel(jahr: Int, monat: Int) -> String {
        "\(name(monat)) \(String(jahr))"
    }

    /// Letzter Tag eines Monats als Text, z. B. "30. September 2027".
    static func monatsende(index i: Int) -> String {
        let t = ausIndex(i)
        return "\(anzahlTage(jahr: t.jahr, monat: t.monat)). \(titel(jahr: t.jahr, monat: t.monat))"
    }

    static func datum(jahr: Int, monat: Int, tag: Int = 1) -> Date {
        var c = DateComponents()
        c.year = jahr
        c.month = monat
        c.day = tag
        c.hour = 12
        return kalender.date(from: c) ?? Date()
    }

    static func anzahlTage(jahr: Int, monat: Int) -> Int {
        let d = datum(jahr: jahr, monat: monat)
        return kalender.range(of: .day, in: .month, for: d)?.count ?? 30
    }

    /// Wochentag des Monatsersten, 0 = Montag … 6 = Sonntag.
    static func ersterWochentag(jahr: Int, monat: Int) -> Int {
        let w = kalender.component(.weekday, from: datum(jahr: jahr, monat: monat))
        return (w + 5) % 7
    }

    static func monatsanfang(_ d: Date) -> Date {
        let c = kalender.dateComponents([.year, .month], from: d)
        return datum(jahr: c.year ?? 2026, monat: c.month ?? 1)
    }

    static func heute() -> (jahr: Int, monat: Int, tag: Int) {
        let c = kalender.dateComponents([.year, .month, .day], from: Date())
        return (c.year ?? 2026, c.month ?? 1, c.day ?? 1)
    }

    /// Jahr und Monat, verschoben um `versatz` Monate ab heute.
    static func verschoben(um versatz: Int) -> (jahr: Int, monat: Int) {
        let start = monatsanfang(Date())
        let d = kalender.date(byAdding: .month, value: versatz, to: start) ?? start
        return (kalender.component(.year, from: d), kalender.component(.month, from: d))
    }

    static func naechsteMonate(_ anzahl: Int) -> [Date] {
        let start = monatsanfang(Date())
        return (0..<anzahl).compactMap { kalender.date(byAdding: .month, value: $0, to: start) }
    }

    static func resttage() -> Int {
        let h = heute()
        return anzahlTage(jahr: h.jahr, monat: h.monat) - h.tag
    }

    static func begruessung() -> String {
        let stunde = kalender.component(.hour, from: Date())
        let gruss: String
        switch stunde {
        case 5..<11: gruss = "Guten Morgen"
        case 11..<17: gruss = "Hallo"
        case 17..<23: gruss = "Guten Abend"
        default: gruss = "Gute Nacht"
        }
        let vorname = NSFullUserName().split(separator: " ").first.map(String.init) ?? ""
        return vorname.isEmpty ? gruss : "\(gruss), \(vorname)"
    }
}

enum Zahl {
    /// Rundet auf Cent.
    static func cent(_ x: Double) -> Double {
        (x * 100).rounded() / 100
    }

    /// Zahl für ein Eingabefeld, z. B. "24,95" oder "900".
    static func text(_ x: Double) -> String {
        if x == x.rounded() { return String(Int(x)) }
        return String(format: "%.2f", x).replacingOccurrences(of: ".", with: ",")
    }

    /// Liest "24,95", "1.608", "1.608,50", "24.95" oder "-120" ein.
    static func wert(_ text: String) -> Double? {
        var t = text
            .replacingOccurrences(of: "€", with: "")
            .replacingOccurrences(of: " ", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return nil }
        if t.contains(",") {
            t = t.replacingOccurrences(of: ".", with: "").replacingOccurrences(of: ",", with: ".")
        } else if t.range(of: #"^-?\d{1,3}(\.\d{3})+$"#, options: .regularExpression) != nil {
            t = t.replacingOccurrences(of: ".", with: "")
        }
        return Double(t)
    }
}

extension Double {
    var euro: String {
        formatted(.currency(code: "EUR").locale(Monate.deutsch))
    }

    var euroGerundet: String {
        formatted(.currency(code: "EUR").precision(.fractionLength(0)).locale(Monate.deutsch))
    }

    var euroMitVorzeichen: String {
        (self > 0.004 ? "+" : (self < -0.004 ? "−" : "±")) + Swift.abs(self).euro
    }

    var prozent: String {
        formatted(.percent.precision(.fractionLength(1)).locale(Monate.deutsch))
    }

    var prozentGerundet: String {
        formatted(.percent.precision(.fractionLength(0)).locale(Monate.deutsch))
    }
}
