import Foundation
import Observation

/// Hält alle Daten und speichert sie lokal auf dem Mac unter
/// ~/Library/Application Support/Finanzmappe/daten.json
///
/// Die Datei ist kompatibel zu Version 1 der App: neue Felder werden beim
/// Laden ergänzt, nichts geht verloren.
@Observable
final class Store {
    private(set) var daten: AppDaten
    /// Hinweis, der einmal angezeigt wird.
    var meldung: String? = nil

    let datenOrdner: URL
    let datenDatei: URL
    private let sicherungsDatei: URL

    private static let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.outputFormatting = [.prettyPrinted, .sortedKeys]
        return e
    }()

    private static let decoder = JSONDecoder()

    init() {
        let ordner = URL.applicationSupportDirectory.appendingPathComponent("Finanzmappe", isDirectory: true)
        try? FileManager.default.createDirectory(at: ordner, withIntermediateDirectories: true)
        datenOrdner = ordner
        datenDatei = ordner.appendingPathComponent("daten.json")
        sicherungsDatei = ordner.appendingPathComponent("sicherung.json")

        if let data = try? Data(contentsOf: datenDatei),
           let geladen = try? Store.decoder.decode(AppDaten.self, from: data) {
            daten = geladen
        } else {
            daten = AppDaten(geaendert: .distantPast)
        }
        pruefen()
    }

    // MARK: Abgeleitete Werte

    var kennzahlen: Kennzahlen { Kennzahlen(posten: daten.posten) }

    var istLeer: Bool { daten.posten.isEmpty }

    func posten(art: PostenArt) -> [Posten] {
        daten.posten.filter { $0.art == art }
    }

    func enthaelt(_ id: UUID) -> Bool {
        daten.posten.contains { $0.id == id }
    }

    func eintrag(jahr: Int, monat: Int) -> MonatsEintrag? {
        let s = MonatsEintrag.schluessel(jahr: jahr, monat: monat)
        return daten.verlauf.first { $0.id == s }
    }

    // MARK: Posten

    func speichere(_ posten: Posten) {
        if let i = daten.posten.firstIndex(where: { $0.id == posten.id }) {
            daten.posten[i] = posten
        } else {
            daten.posten.append(posten)
        }
        geaendert()
    }

    func loesche(_ posten: Posten) {
        daten.posten.removeAll { $0.id == posten.id }
        geaendert()
    }

    func dupliziere(_ posten: Posten) {
        var kopie = posten
        kopie.id = UUID()
        kopie.name += " (Kopie)"
        speichere(kopie)
    }

    // MARK: Monatsabschluss

    private func mitEintrag(jahr: Int, monat: Int, _ aendern: (inout MonatsEintrag) -> Void) {
        let s = MonatsEintrag.schluessel(jahr: jahr, monat: monat)
        if let i = daten.verlauf.firstIndex(where: { $0.id == s }) {
            aendern(&daten.verlauf[i])
        } else {
            var e = MonatsEintrag(id: s)
            e.uebernehme(kennzahlen)
            aendern(&e)
            daten.verlauf.append(e)
            daten.verlauf.sort { $0.id < $1.id }
        }
        geaendert()
    }

    func istBestaetigt(_ postenID: UUID, jahr: Int, monat: Int) -> Bool {
        eintrag(jahr: jahr, monat: monat)?.bestaetigt.contains(postenID) ?? false
    }

    func setzeBestaetigt(_ postenID: UUID, _ an: Bool, jahr: Int, monat: Int) {
        mitEintrag(jahr: jahr, monat: monat) { e in
            e.bestaetigt.removeAll { $0 == postenID }
            if an { e.bestaetigt.append(postenID) }
        }
    }

    func bestaetigeAlle(_ ids: [UUID], jahr: Int, monat: Int) {
        mitEintrag(jahr: jahr, monat: monat) { e in
            for id in ids where !e.bestaetigt.contains(id) {
                e.bestaetigt.append(id)
            }
        }
    }

    func schliesseMonat(jahr: Int, monat: Int, kontostand: Double?, notiz: String) {
        mitEintrag(jahr: jahr, monat: monat) { e in
            e.kontostand = kontostand
            e.notiz = notiz.trimmingCharacters(in: .whitespacesAndNewlines)
            e.abgeschlossen = true
        }
    }

    func oeffneMonat(jahr: Int, monat: Int) {
        mitEintrag(jahr: jahr, monat: monat) { e in
            e.abgeschlossen = false
        }
    }

    func speichere(_ eintrag: MonatsEintrag) {
        if let i = daten.verlauf.firstIndex(where: { $0.id == eintrag.id }) {
            daten.verlauf[i] = eintrag
        } else {
            daten.verlauf.append(eintrag)
            daten.verlauf.sort { $0.id < $1.id }
        }
        geaendert()
    }

    func loesche(_ eintrag: MonatsEintrag) {
        daten.verlauf.removeAll { $0.id == eintrag.id }
        geaendert()
    }

    // MARK: Ziele

    func speichere(_ ziel: Sparziel) {
        if let i = daten.ziele.firstIndex(where: { $0.id == ziel.id }) {
            daten.ziele[i] = ziel
        } else {
            daten.ziele.append(ziel)
        }
        geaendert()
    }

    func loesche(_ ziel: Sparziel) {
        daten.ziele.removeAll { $0.id == ziel.id }
        geaendert()
    }

    // MARK: Regelmäßige Prüfung

    /// Hält den aktuellen Monat im Verlauf fest (z. B. nach einem Monatswechsel).
    func pruefen() {
        guard !istLeer else { return }
        if verlaufAktualisieren() { speichernLokal() }
    }

    private func geaendert() {
        daten.geaendert = Date()
        daten.version = 2
        verlaufAktualisieren()
        speichernLokal()
    }

    /// Schreibt die Kennzahlen des laufenden Monats in den Verlauf.
    /// Vergangene Monate bleiben unverändert.
    @discardableResult
    private func verlaufAktualisieren() -> Bool {
        guard !istLeer else { return false }
        let schluessel = MonatsEintrag.schluessel(fuer: Date())
        let k = kennzahlen
        if let i = daten.verlauf.firstIndex(where: { $0.id == schluessel }) {
            var eintrag = daten.verlauf[i]
            eintrag.uebernehme(k)
            guard eintrag != daten.verlauf[i] else { return false }
            daten.verlauf[i] = eintrag
        } else {
            var eintrag = MonatsEintrag(id: schluessel)
            eintrag.uebernehme(k)
            daten.verlauf.append(eintrag)
            daten.verlauf.sort { $0.id < $1.id }
        }
        return true
    }

    private func speichernLokal() {
        do {
            let data = try Store.encoder.encode(daten)
            try data.write(to: datenDatei, options: .atomic)
        } catch {
            meldung = "Speichern fehlgeschlagen: \(error.localizedDescription)"
        }
    }

    /// Legt vor Import oder Löschen eine Sicherung des bisherigen Stands an.
    private func sichern() {
        if let data = try? Store.encoder.encode(daten) {
            try? data.write(to: sicherungsDatei, options: .atomic)
        }
    }

    // MARK: Datensicherung

    func exportDaten() -> Data {
        (try? Store.encoder.encode(daten)) ?? Data()
    }

    func importiere(von url: URL) {
        let zugriff = url.startAccessingSecurityScopedResource()
        defer { if zugriff { url.stopAccessingSecurityScopedResource() } }
        do {
            let data = try Data(contentsOf: url)
            let neu = try Store.decoder.decode(AppDaten.self, from: data)
            sichern()
            daten = neu
            geaendert()
            meldung = "\(neu.posten.count) Posten importiert."
        } catch {
            meldung = "Import fehlgeschlagen: Die Datei ist keine gültige Finanzmappe-Sicherung."
        }
    }

    func allesLoeschen() {
        sichern()
        daten = AppDaten()
        speichernLokal()
        meldung = "Alle Daten wurden gelöscht. Eine Sicherung liegt unter „sicherung.json“ im Datenordner."
    }
}
