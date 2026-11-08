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

/// Farben und Schriften der Finanzmappe – angelehnt an die Systemfarben von macOS.
/// Hell: helles Grau mit weißen Flächen. Dunkel: Graphit mit etwas helleren Flächen. Akzent: Systemfarbe des Macs.
enum Theme {
    static let hintergrund = Color(hell: 0xF5F5F7, dunkel: 0x1E1E1E)
    static let flaeche = Color(hell: 0xFFFFFF, dunkel: 0x2A2A2C)
    static let flaeche2 = Color(hell: 0xF0F0F3, dunkel: 0x363638)
    static let rand = Color(hell: 0xE3E3E8, dunkel: 0x3A3A3C)
    static let spur = Color(hell: 0xE5E5EA, dunkel: 0x3A3A3C)

    static let text = Color(hell: 0x1D1D1F, dunkel: 0xF5F5F7)
    static let gedaempft = Color(hell: 0x6E6E73, dunkel: 0x98989D)
    static let leise = Color(hell: 0x86868B, dunkel: 0x8D8D92)

    /// Akzentfarbe aus den Systemeinstellungen des Macs (wie bei Apple-Apps) – passt sich Hell/Dunkel selbst an.
    /// Als Fläche (Knöpfe, Auswahl, „heute“) – Text darauf immer `aufAkzent`.
    static let akzent = Color(nsColor: .controlAccentColor)
    static let aufAkzent = Color(hell: 0xFFFFFF, dunkel: 0xFFFFFF)
    /// Akzent als Schrift.
    static let akzentText = Color(nsColor: .controlAccentColor)
    /// Leichter Schimmer oben rechts in der großen Übersichtskarte.
    static let heroVerlauf = Color(nsColor: .controlAccentColor).opacity(0.10)

    // Systemfarben von Apple (Hell / Dunkel).
    static let einnahmen = Color(hell: 0x0A9396, dunkel: 0x40CBE0)
    static let fixkosten = Color(hell: 0x007AFF, dunkel: 0x0A84FF)
    static let ruecklagen = Color(hell: 0xF08A00, dunkel: 0xFF9F0A)
    static let sparen = Color(hell: 0xAF52DE, dunkel: 0xBF5AF2)
    static let abos = Color(hell: 0xFF2D55, dunkel: 0xFF375F)
    static let neutral = Color(hell: 0x8E8E93, dunkel: 0x8E8E93)
    static let fehler = Color(hell: 0xFF3B30, dunkel: 0xFF453A)

    /// Eckenradius von Karten – wie bei gruppierten Listen in macOS.
    static let radius: CGFloat = 12
}

extension Kategorie {
    var farbe: Color {
        switch self {
        case .gehalt: return Theme.einnahmen
        case .wohnen: return Theme.fixkosten
        case .mobilitaet: return Theme.ruecklagen
        case .versicherungen: return Color(hell: 0x32ADE6, dunkel: 0x64D2FF)
        case .kommunikation: return Color(hell: 0x5856D6, dunkel: 0x5E5CE6)
        case .abos: return Theme.abos
        case .freizeit: return Color(hell: 0x00B4AA, dunkel: 0x63E6E2)
        case .lebenshaltung: return Color(hell: 0xA2845E, dunkel: 0xAC8E68)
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
