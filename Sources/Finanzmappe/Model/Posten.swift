import Foundation

/// Eine regelmäßige Einnahme, Ausgabe oder Sparrate.
struct Posten: Identifiable, Codable, Hashable {
    var id: UUID
    var name: String
    var art: PostenArt
    var kategorie: Kategorie
    /// Betrag pro Zahlung (bei jährlichen Posten also der Jahresbetrag).
    var betrag: Double
    var rhythmus: Rhythmus
    /// Tag im Monat (1–31). `nil` = kein fester Tag.
    var tag: Int?
    /// Fälligkeitsmonat (1–12) bei nicht-monatlichen Posten; bei Quartal/Halbjahr der erste Monat.
    var monat: Int?
    var notiz: String
    /// Inaktive Posten (z. B. pausierte Abos) zählen nicht in die Summen.
    var aktiv: Bool

    init(id: UUID = UUID(),
         name: String,
         art: PostenArt,
         kategorie: Kategorie,
         betrag: Double,
         rhythmus: Rhythmus = .monatlich,
         tag: Int? = nil,
         monat: Int? = nil,
         notiz: String = "",
         aktiv: Bool = true) {
        self.id = id
        self.name = name
        self.art = art
        self.kategorie = kategorie
        self.betrag = betrag
        self.rhythmus = rhythmus
        self.tag = tag
        self.monat = monat
        self.notiz = notiz
        self.aktiv = aktiv
    }

    enum CodingKeys: String, CodingKey {
        case id, name, art, kategorie, betrag, rhythmus, tag, monat, notiz, aktiv
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? ""
        art = (try? c.decode(PostenArt.self, forKey: .art)) ?? .ausgabe
        kategorie = (try? c.decode(Kategorie.self, forKey: .kategorie)) ?? .sonstiges
        betrag = try c.decodeIfPresent(Double.self, forKey: .betrag) ?? 0
        rhythmus = (try? c.decode(Rhythmus.self, forKey: .rhythmus)) ?? .monatlich
        tag = try c.decodeIfPresent(Int.self, forKey: .tag)
        monat = try c.decodeIfPresent(Int.self, forKey: .monat)
        notiz = try c.decodeIfPresent(String.self, forKey: .notiz) ?? ""
        aktiv = try c.decodeIfPresent(Bool.self, forKey: .aktiv) ?? true
    }

    static func neu(art: PostenArt) -> Posten {
        Posten(name: "", art: art, kategorie: art.standardKategorie, betrag: 0, tag: 1)
    }

    /// Auf einen Monat heruntergerechneter Betrag.
    var monatsbetrag: Double { betrag / Double(rhythmus.monate) }

    /// Nicht-monatlicher Posten ohne Fälligkeitsmonat.
    var fehltMonat: Bool { rhythmus != .monatlich && monat == nil }

    /// Monate (1–12), in denen der Posten tatsächlich bezahlt wird.
    var faelligeMonate: [Int] {
        guard rhythmus != .monatlich, let start = monat else { return [] }
        return stride(from: 0, to: 12, by: rhythmus.monate)
            .map { ((start - 1 + $0) % 12) + 1 }
            .sorted()
    }

    func istFaellig(monat m: Int) -> Bool {
        rhythmus == .monatlich || faelligeMonate.contains(m)
    }

    var tagText: String {
        guard let tag else { return "ohne festen Tag" }
        return "am \(tag)."
    }

    var faelligkeitText: String {
        if rhythmus == .monatlich { return "monatlich · " + tagText }
        guard let m = monat else { return "\(rhythmus.titel) · Fälligkeitsmonat fehlt" }
        if rhythmus == .jaehrlich {
            let tagTeil = tag.map { "\($0). " } ?? ""
            return "jährlich · \(tagTeil)\(Monate.name(m))"
        }
        let liste = faelligeMonate.map { Monate.kurz($0) }.joined(separator: ", ")
        return "\(rhythmus.titel) · \(liste)"
    }

    /// Aufgeräumte Kopie zum Speichern.
    var bereinigt: Posten {
        var p = self
        p.name = p.name.trimmingCharacters(in: .whitespacesAndNewlines)
        p.notiz = p.notiz.trimmingCharacters(in: .whitespacesAndNewlines)
        if p.rhythmus == .monatlich { p.monat = nil }
        return p
    }
}
