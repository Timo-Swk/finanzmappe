import SwiftUI
import AppKit

extension NSColor {
    convenience init(hex: UInt32, alpha: CGFloat = 1) {
        self.init(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
                  green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255,
                  alpha: alpha)
    }
}

extension Color {
    /// Farbe, die sich automatisch an Hell- und Dunkelmodus anpasst.
    init(hell: UInt32, dunkel: UInt32) {
        self.init(nsColor: NSColor(name: nil) { appearance in
            let istDunkel = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            return NSColor(hex: istDunkel ? dunkel : hell)
        })
    }
}

/// Farben und Schriften der Finanzmappe.
/// Dunkel: tiefes Schwarz mit Limetten-Akzent. Hell: kühles Grau mit dunklerem Oliv-Akzent.
enum Theme {
    static let hintergrund = Color(hell: 0xF3F4F7, dunkel: 0x0C0C10)
    static let seitenleiste = Color(hell: 0xE9EAEF, dunkel: 0x101015)
    static let flaeche = Color(hell: 0xFFFFFF, dunkel: 0x15151B)
    static let flaeche2 = Color(hell: 0xF0F1F5, dunkel: 0x1E1E26)
    static let rand = Color(hell: 0xE2E3EA, dunkel: 0x24242D)
    static let spur = Color(hell: 0xE4E5EB, dunkel: 0x24242D)

    static let text = Color(hell: 0x111114, dunkel: 0xF4F4F6)
    static let gedaempft = Color(hell: 0x5C5E6D, dunkel: 0xA1A1AD)
    static let leise = Color(hell: 0x8A8C99, dunkel: 0x8E8E9A)

    /// Limette als Fläche (Buttons, To-do-Karte) – Text darauf immer `aufAkzent`.
    static let akzent = Color(hell: 0xC8F53C, dunkel: 0xD4FF4F)
    static let aufAkzent = Color(hell: 0x0C0C10, dunkel: 0x0C0C10)
    /// Limette als Schrift – im Hellmodus dunkler, damit sie lesbar bleibt.
    static let akzentText = Color(hell: 0x4B6A00, dunkel: 0xD4FF4F)
    static let heroVerlauf = Color(hell: 0xEEF8D2, dunkel: 0x23301A)

    static let einnahmen = Color(hell: 0x0E9C84, dunkel: 0x4FE0C2)
    static let fixkosten = Color(hell: 0x1F6FD1, dunkel: 0x5AB8FF)
    static let ruecklagen = Color(hell: 0xD2600A, dunkel: 0xFF9F5A)
    static let sparen = Color(hell: 0x6A4CDE, dunkel: 0xA594FF)
    static let abos = Color(hell: 0xCC2F7A, dunkel: 0xFF7AB6)
    static let neutral = Color(hell: 0x7D7F8C, dunkel: 0x8E8E9A)
    static let fehler = Color(hell: 0xD12C2C, dunkel: 0xFF7A72)

    static let radius: CGFloat = 20
}

extension Kategorie {
    var farbe: Color {
        switch self {
        case .gehalt: return Theme.einnahmen
        case .wohnen: return Theme.fixkosten
        case .mobilitaet: return Theme.ruecklagen
        case .versicherungen: return Color(hell: 0x0B8A9A, dunkel: 0x5ED3E6)
        case .kommunikation: return Theme.sparen
        case .abos: return Theme.abos
        case .freizeit: return Theme.einnahmen
        case .lebenshaltung: return Color(hell: 0x9A6B1F, dunkel: 0xE8C36A)
        case .gebuehren: return Theme.neutral
        case .sparen: return Theme.sparen
        case .sonstiges: return Theme.leise
        }
    }
}

extension PostenArt {
    var farbe: Color {
        switch self {
        case .einnahme: return Theme.einnahmen
        case .ausgabe: return Theme.fixkosten
        case .sparen: return Theme.sparen
        }
    }
}

extension Font {
    /// Große Zahlen und Überschriften: SF Rounded.
    static func zahl(_ groesse: CGFloat, _ gewicht: Font.Weight = .bold) -> Font {
        .system(size: groesse, weight: gewicht, design: .rounded)
    }
}
