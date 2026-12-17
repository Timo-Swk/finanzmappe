import Foundation

/// Warum die Finanzmappe beim Start nicht geladen werden konnte.
///
/// Solange so ein Fehler besteht, speichert die App **nichts** (`Store.speichernLokal`): Früher startete sie
/// dann still mit einer leeren Mappe, und der nächste Eintrag hätte die echte Datei überschrieben
/// (z. B. wenn iCloud „Dokumente“ beim Anmelden noch nicht geladen hatte). Bewertung vom 17.12.2026.
struct LadeFehler: Equatable {
    enum Art: Equatable {
        /// Die Datei liegt nur in iCloud und wird gerade geladen.
        case nochInICloud
        /// Die Datei ist da, lässt sich aber nicht lesen oder ist keine gültige Finanzmappe.
        case unlesbar
        /// Die Datei fehlt, obwohl es Sicherungen gibt – vermutlich gelöscht oder verschoben.
        case fehlt
    }

    let art: Art
    /// Technische Ursache (nur zum Nachlesen).
    let detail: String
    /// Neueste brauchbare Sicherung, falls es eine gibt.
    let sicherung: GefundeneSicherung?

    var titel: String {
        switch art {
        case .nochInICloud: return "Deine Finanzmappe wird noch aus iCloud geladen"
        case .unlesbar: return "Deine Finanzmappe lässt sich gerade nicht lesen"
        case .fehlt: return "Deine Finanzmappe fehlt"
        }
    }

    var text: String {
        switch art {
        case .nochInICloud:
            return "Die Datei liegt in iCloud und ist auf diesem Mac noch nicht da. Die App versucht es von selbst weiter. Bis dahin wird nichts gespeichert."
        case .unlesbar:
            return "Damit nichts verloren geht, speichert die App im Moment nichts. Die Datei selbst bleibt unverändert liegen."
        case .fehlt:
            return "Im Ordner liegt keine Finanzmappe.json mehr, aber es gibt Sicherungen. Wurde die Datei gelöscht oder verschoben?"
        }
    }
}

/// Eine Sicherung aus dem Ordner „Sicherungen“, die sich laden lässt.
struct GefundeneSicherung: Equatable {
    let datei: URL
    let datum: Date
    let anzahlPosten: Int
}

enum LadeErgebnis {
    case geladen(AppDaten)
    /// Es gibt noch keine Finanzmappe – Start mit leerer Mappe ist richtig.
    case neu
    case fehler(LadeFehler)
}

/// Liest die Datei beim Start und sucht im Fehlerfall die neueste brauchbare Sicherung.
/// Ohne Zustand, damit es sich testen lässt.
enum DatenLader {
    static let dateiname = "Finanzmappe.json"

    static func lade(ordner: URL, fm: FileManager = .default) -> LadeErgebnis {
        let datei = ordner.appendingPathComponent(dateiname)
        let sicherungen = ordner.appendingPathComponent("Sicherungen", isDirectory: true)
        if fm.fileExists(atPath: datei.path) {
            do {
                let data = try Data(contentsOf: datei)
                return .geladen(try JSONDecoder().decode(AppDaten.self, from: data))
            } catch {
                return .fehler(LadeFehler(art: .unlesbar, detail: error.localizedDescription,
                                          sicherung: neuesteSicherung(in: sicherungen, fm: fm)))
            }
        }
        // Von iCloud ausgelagert („Mac-Speicher optimieren“): Statt der Datei liegt ein Platzhalter daneben.
        let platzhalter = ordner.appendingPathComponent(".\(dateiname).icloud")
        if fm.fileExists(atPath: platzhalter.path) {
            try? fm.startDownloadingUbiquitousItem(at: datei)
            return .fehler(LadeFehler(art: .nochInICloud, detail: "iCloud-Platzhalter gefunden",
                                      sicherung: neuesteSicherung(in: sicherungen, fm: fm)))
        }
        if let s = neuesteSicherung(in: sicherungen, fm: fm) {
            return .fehler(LadeFehler(art: .fehlt, detail: "\(dateiname) nicht gefunden", sicherung: s))
        }
        return .neu
    }

    /// Neueste Sicherung, die sich lesen lässt und Posten enthält (tägliche und „vor …“-Sicherungen).
    static func neuesteSicherung(in ordner: URL, fm: FileManager = .default) -> GefundeneSicherung? {
        let namen = (try? fm.contentsOfDirectory(atPath: ordner.path)) ?? []
        let kandidaten: [(url: URL, datum: Date)] = namen
            .filter { $0.hasPrefix("Finanzmappe-") && $0.hasSuffix(".json") }
            .map { ordner.appendingPathComponent($0) }
            .map { url in
                let datum = (try? fm.attributesOfItem(atPath: url.path)[.modificationDate] as? Date) ?? .distantPast
                return (url, datum)
            }
            .sorted { $0.datum > $1.datum }
        for k in kandidaten {
            guard let data = try? Data(contentsOf: k.url),
                  let d = try? JSONDecoder().decode(AppDaten.self, from: data),
                  !d.posten.isEmpty else { continue }
            return GefundeneSicherung(datei: k.url, datum: k.datum, anzahlPosten: d.posten.count)
        }
        return nil
    }
}
