import Foundation

/// Art eines Postens.
enum PostenArt: String, Codable, CaseIterable, Identifiable {
    case einnahme, ausgabe, sparen

    var id: String { rawValue }

    var titel: String {
        switch self {
        case .einnahme: return "Einnahmen"
        case .ausgabe: return "Ausgaben"
        case .sparen: return "Sparen"
        }
    }

    var einzahl: String {
        switch self {
        case .einnahme: return "Einnahme"
        case .ausgabe: return "Ausgabe"
        case .sparen: return "Sparen / Anlage"
        }
    }

    var standardKategorie: Kategorie {
        switch self {
        case .einnahme: return .gehalt
        case .ausgabe: return .sonstiges
        case .sparen: return .sparen
        }
    }
}

/// Wie oft ein Posten bezahlt wird.
enum Rhythmus: String, Codable, CaseIterable, Identifiable {
    case monatlich, vierteljaehrlich, halbjaehrlich, jaehrlich, zweijaehrlich, einmalig

    var id: String { rawValue }

    /// Monate zwischen zwei Zahlungen (bei „einmalig“ ohne Bedeutung, siehe `Posten.monatsbetrag`).
    var monate: Int {
        switch self {
        case .monatlich: return 1
        case .vierteljaehrlich: return 3
        case .halbjaehrlich: return 6
        case .jaehrlich: return 12
        case .zweijaehrlich: return 24
        case .einmalig: return 1
        }
    }

    var titel: String {
        switch self {
        case .monatlich: return "monatlich"
        case .vierteljaehrlich: return "vierteljährlich"
        case .halbjaehrlich: return "halbjährlich"
        case .jaehrlich: return "jährlich"
        case .zweijaehrlich: return "alle 2 Jahre"
        case .einmalig: return "einmalig"
        }
    }

    var kurz: String {
        switch self {
        case .monatlich: return "pro Monat"
        case .vierteljaehrlich: return "pro Quartal"
        case .halbjaehrlich: return "pro Halbjahr"
        case .jaehrlich: return "pro Jahr"
        case .zweijaehrlich: return "alle 2 Jahre"
        case .einmalig: return "einmalig"
        }
    }
}

enum Kategorie: String, Codable, CaseIterable, Identifiable {
    case gehalt, wohnen, mobilitaet, versicherungen, kommunikation, abos, freizeit, lebenshaltung, gebuehren, sparen, sonstiges

    var id: String { rawValue }

    var titel: String {
        switch self {
        case .gehalt: return "Gehalt & Einkommen"
        case .wohnen: return "Wohnen"
        case .mobilitaet: return "Mobilität"
        case .versicherungen: return "Versicherungen"
        case .kommunikation: return "Handy & Internet"
        case .abos: return "Abos & Mitgliedschaften"
        case .freizeit: return "Freizeit & Sport"
        case .lebenshaltung: return "Lebenshaltung"
        case .gebuehren: return "Gebühren & Steuern"
        case .sparen: return "Sparen & Anlage"
        case .sonstiges: return "Sonstiges"
        }
    }

    var kurzTitel: String {
        switch self {
        case .abos: return "Abos"
        case .gebuehren: return "Gebühren"
        case .gehalt: return "Einkommen"
        case .sparen: return "Sparen"
        default: return titel
        }
    }

    var symbol: String {
        switch self {
        case .gehalt: return "briefcase.fill"
        case .wohnen: return "house.fill"
        case .mobilitaet: return "car.fill"
        case .versicherungen: return "checkmark.shield.fill"
        case .kommunikation: return "antenna.radiowaves.left.and.right"
        case .abos: return "play.rectangle.fill"
        case .freizeit: return "figure.run"
        case .lebenshaltung: return "cart.fill"
        case .gebuehren: return "building.columns.fill"
        case .sparen: return "banknote.fill"
        case .sonstiges: return "ellipsis.circle.fill"
        }
    }
}
