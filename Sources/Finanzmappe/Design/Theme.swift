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

/// Farben und Schriften der Finanzmappe (seit v4.0 aus dem App-Symbol abgeleitet: Graphit + Limette).
/// Hell: warmes Hellgrau mit weißen Flächen. Dunkel: tiefes Graphit. Akzent: die Limette vom mittleren Balken des Symbols –
/// nur für Gutes und Aktives (freies Geld, gewählter Reiter, Hauptknopf eines Hinweises).
enum Theme {
    static let hintergrund = Color(hell: 0xF4F4F1, dunkel: 0x0E0F11)
    static let flaeche = Color(hell: 0xFFFFFF, dunkel: 0x18191C)
    static let flaeche2 = Color(hell: 0xECECE7, dunkel: 0x232428)
    static let rand = Color(hell: 0xE0E0DA, dunkel: 0x2E2F34)
    static let spur = Color(hell: 0xE4E4DE, dunkel: 0x2E2F34)

    static let text = Color(hell: 0x121315, dunkel: 0xF2F3F0)
    static let gedaempft = Color(hell: 0x5C5E65, dunkel: 0x9C9EA5)
    static let leise = Color(hell: 0x7A7C82, dunkel: 0x85878E)

    /// Limette aus dem App-Symbol. Als Fläche (Knöpfe, gewählter Reiter, „heute“) – Text darauf immer `aufAkzent`.
    static let akzent = Color(hell: 0xD6FF4D, dunkel: 0xD6FF4D)
    static let aufAkzent = Color(hell: 0x121315, dunkel: 0x121315)
    /// Akzent als Schrift: im Hellen ein dunkles Olivgrün (Limette wäre auf Weiß unlesbar).
    static let akzentText = Color(hell: 0x4A6400, dunkel: 0xD6FF4D)
    /// Fortschrittsringe der Ziele: im Hellen Graphit, im Dunkeln Limette.
    static let ring = Color(hell: 0x121315, dunkel: 0xD6FF4D)
    /// Die große Karte oben auf „Heute“ ist immer Graphit – wie das App-Symbol.
    static let hero = Color(hell: 0x121315, dunkel: 0x17181B)
    static let heroText = Color(hell: 0xF2F3F0, dunkel: 0xF2F3F0)
    static let heroGedaempft = Color(hell: 0xA9ABB2, dunkel: 0xA9ABB2)
    static let heroSpur = Color(hell: 0x2C2D32, dunkel: 0x2C2D32)

    // Systemfarben von Apple (Hell / Dunkel).
    static let einnahmen = Color(hell: 0x0A9396, dunkel: 0x40CBE0)
    static let fixkosten = Color(hell: 0x007AFF, dunkel: 0x0A84FF)
    static let ruecklagen = Color(hell: 0xF08A00, dunkel: 0xFF9F0A)
    static let sparen = Color(hell: 0xAF52DE, dunkel: 0xBF5AF2)
    static let abos = Color(hell: 0xFF2D55, dunkel: 0xFF375F)
    static let neutral = Color(hell: 0x8E8E93, dunkel: 0x8E8E93)
    static let fehler = Color(hell: 0xFF3B30, dunkel: 0xFF453A)

    /// Eckenradius von Karten (v4.0: weicher, wie die Glas-Elemente von macOS 26).
    static let radius: CGFloat = 18
    /// Fensterleiste: alle Elemente gleich hoch; Reiter-Pillen und „+“ sitzen mit `leistenRand` Abstand rundum in ihrer Kapsel.
    static let leistenHoehe: CGFloat = 32
    static let leistenRand: CGFloat = 4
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

// MARK: - Knöpfe

/// Hauptknopf auf „Heute“ und in Hinweisen: Limette mit dunkler Schrift (seit v4.0).
/// Seit 4.1.4 auch der Hauptknopf unten in jedem Blatt (`BlattRahmen`); Nebenknöpfe in Formularen bleiben Standard.
struct LimettenKnopf: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        Inhalt(configuration: configuration)
    }

    /// Eigene Ansicht, damit der Knopf `.disabled` sieht (blass statt Limette).
    private struct Inhalt: View {
        let configuration: Configuration
        @Environment(\.isEnabled) private var aktiv

        var body: some View {
            configuration.label
                .font(.callout.weight(.semibold))
                .foregroundStyle(aktiv ? Theme.aufAkzent : Theme.leise)
                .padding(.horizontal, 14)
                .padding(.vertical, 6)
                .background(aktiv ? Theme.akzent : Theme.flaeche2, in: Capsule())
                .opacity(configuration.isPressed ? 0.75 : 1)
                .contentShape(Capsule())
        }
    }
}

extension ButtonStyle where Self == LimettenKnopf {
    static var limette: LimettenKnopf { LimettenKnopf() }
}
