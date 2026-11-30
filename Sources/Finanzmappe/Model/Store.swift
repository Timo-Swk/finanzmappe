import Foundation
import Observation

/// Hält alle Daten und speichert sie lokal auf dem Mac – standardmäßig unter
/// Dokumente/Finanzmappe/Finanzmappe.json. Der Ordner lässt sich in den Einstellungen ändern.
///
/// Im Unterordner „Sicherungen“ liegt täglich eine Kopie (die letzten 30 Tage)
/// sowie eine Kopie vor jedem Import oder Löschen.
///
/// Die Datei ist kompatibel zu Version 1 der App: neue Felder werden beim
/// Laden ergänzt, nichts geht verloren.
@Observable
final class Store {
    private(set) var daten: AppDaten
    /// Hinweis, der einmal angezeigt wird.
    var meldung: String? = nil
    /// Kurzer Text zur letzten Änderung, die sich rückgängig machen lässt (für die Hinweisleiste).
    var letzteAenderung: String? = nil
    private(set) var kannRueckgaengig = false
    private(set) var kannWiederholen = false
    /// Heutiger Tag (Tagesnummer). Wechselt er, rechnen alle Ansichten neu, die von „heute“ abhängen –
    /// auch wenn das Fenster tagelang offen bleibt (Timo, 26.11.2026: Menüleiste zeigte den Punkt, „Gerade wichtig“ war leer).
    private(set) var tagesStand = Tage.heute()
    @ObservationIgnored private var tagesBeobachter: [NSObjectProtocol] = []

    @ObservationIgnored private var rueckgaengigStapel: [AppDaten] = []
    @ObservationIgnored private var wiederholenStapel: [AppDaten] = []
    private static let maxRueckgaengig = 50

    private(set) var datenOrdner: URL

    var datenDatei: URL { datenOrdner.appendingPathComponent(Store.dateiname) }
    var sicherungsOrdner: URL { datenOrdner.appendingPathComponent("Sicherungen", isDirectory: true) }

    static let dateiname = "Finanzmappe.json"
    private static let ordnerSchluessel = "datenOrdnerPfad"
    private static let maxSicherungen = 30

    static var standardOrdner: URL {
        URL.documentsDirectory.appendingPathComponent("Finanzmappe", isDirectory: true)
    }

    /// Speicherort von Version 1 – wird beim ersten Start übernommen.
    private static var alteDatei: URL {
        URL.applicationSupportDirectory
            .appendingPathComponent("Finanzmappe", isDirectory: true)
            .appendingPathComponent("daten.json")
    }

    private static let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.outputFormatting = [.prettyPrinted, .sortedKeys]
        return e
    }()

    private static let decoder = JSONDecoder()

    init() {
        let fm = FileManager.default
        let gespeichert = UserDefaults.standard.string(forKey: Store.ordnerSchluessel)
        let ordner = gespeichert.map { URL(fileURLWithPath: $0, isDirectory: true) } ?? Store.standardOrdner
        try? fm.createDirectory(at: ordner, withIntermediateDirectories: true)
        datenOrdner = ordner

        let datei = ordner.appendingPathComponent(Store.dateiname)
        // Daten aus Version 1 einmalig an den neuen Ort übernehmen.
        if !fm.fileExists(atPath: datei.path), fm.fileExists(atPath: Store.alteDatei.path) {
            try? fm.copyItem(at: Store.alteDatei, to: datei)
        }

        if let data = try? Data(contentsOf: datei),
           let geladen = try? Store.decoder.decode(AppDaten.self, from: data) {
            daten = geladen
        } else {
            daten = AppDaten(geaendert: .distantPast)
        }
        if vergleichsFristStarten() { speichernLokal() }
        pruefen()
        tagesBeobachter = tagesBeobachtungStarten()
    }

    // MARK: Speicherort

    /// Zieht die Daten in einen anderen Ordner um.
    func verschiebeSpeicherort(nach neuerOrdner: URL) {
        let fm = FileManager.default
        let alterOrdner = datenOrdner
        guard neuerOrdner.standardizedFileURL != alterOrdner.standardizedFileURL else { return }
        do {
            try fm.createDirectory(at: neuerOrdner, withIntermediateDirectories: true)
            let ziel = neuerOrdner.appendingPathComponent(Store.dateiname)
            if fm.fileExists(atPath: ziel.path) {
                // Dort liegt schon eine Finanzmappe: vorher sichern, damit nichts verloren geht.
                let stempel = Store.zeitstempel()
                try? fm.moveItem(at: ziel, to: neuerOrdner.appendingPathComponent("Finanzmappe-vorher-\(stempel).json"))
            }
            datenOrdner = neuerOrdner
            UserDefaults.standard.set(neuerOrdner.path, forKey: Store.ordnerSchluessel)
            speichernLokal()
            // Sicherungen mitnehmen.
            let alteSicherungen = alterOrdner.appendingPathComponent("Sicherungen", isDirectory: true)
            if fm.fileExists(atPath: alteSicherungen.path), !fm.fileExists(atPath: sicherungsOrdner.path) {
                try? fm.copyItem(at: alteSicherungen, to: sicherungsOrdner)
            }
            meldung = "Deine Daten liegen jetzt in „\(neuerOrdner.lastPathComponent)“. Der alte Ordner bleibt als Kopie bestehen."
        } catch {
            datenOrdner = alterOrdner
            meldung = "Umzug fehlgeschlagen: \(error.localizedDescription)"
        }
    }

    func speicherortZuruecksetzen() {
        UserDefaults.standard.removeObject(forKey: Store.ordnerSchluessel)
        verschiebeSpeicherort(nach: Store.standardOrdner)
        UserDefaults.standard.removeObject(forKey: Store.ordnerSchluessel)
    }

    var istStandardOrdner: Bool {
        datenOrdner.standardizedFileURL == Store.standardOrdner.standardizedFileURL
    }

    // MARK: Abgeleitete Werte

    var kennzahlen: Kennzahlen { Kennzahlen(posten: daten.posten) }

    var istLeer: Bool { daten.posten.isEmpty }

    func posten(art: PostenArt) -> [Posten] {
        daten.posten.filter { $0.art == art }
    }

    func eintrag(jahr: Int, monat: Int) -> MonatsEintrag? {
        let s = MonatsEintrag.schluessel(jahr: jahr, monat: monat)
        return daten.verlauf.first { $0.id == s }
    }

    // MARK: Rückgängig

    /// Merkt sich den Stand vor einer Änderung durch den Nutzer.
    private func merken(_ beschreibung: String? = nil) {
        rueckgaengigStapel.append(daten)
        if rueckgaengigStapel.count > Store.maxRueckgaengig {
            rueckgaengigStapel.removeFirst()
        }
        wiederholenStapel.removeAll()
        letzteAenderung = beschreibung
        undoStatus()
    }

    private func undoStatus() {
        kannRueckgaengig = !rueckgaengigStapel.isEmpty
        kannWiederholen = !wiederholenStapel.isEmpty
    }

    func rueckgaengig() {
        guard let vorher = rueckgaengigStapel.popLast() else { return }
        wiederholenStapel.append(daten)
        daten = vorher
        daten.geaendert = Date()
        speichernLokal()
        letzteAenderung = nil
        undoStatus()
    }

    func wiederholen() {
        guard let nachher = wiederholenStapel.popLast() else { return }
        rueckgaengigStapel.append(daten)
        daten = nachher
        daten.geaendert = Date()
        speichernLokal()
        letzteAenderung = nil
        undoStatus()
    }

    // MARK: Posten ändern

    /// Speichert einen Posten. `schlussrate`: legt fest, wie die Schlussrate bezahlt wird (verknüpfter Posten
    /// wird angelegt, umgestellt oder entfernt); `nil` behält den bisherigen Weg (Betrag/Datum werden aktualisiert).
    func speichere(_ posten: Posten, schlussrate zahlung: SchlussrateZahlung? = nil, anschlussRate: Double? = nil) {
        merken()
        if let i = daten.posten.firstIndex(where: { $0.id == posten.id }) {
            daten.posten[i] = posten
        } else {
            daten.posten.append(posten)
        }
        synchronisiereSchlussrate(fuer: posten, zahlung: zahlung, anschlussRate: anschlussRate)
        geaendert()
    }

    /// Legt einen Posten aus der Schnelleingabe an – mit Hinweisleiste und ⌘Z.
    func legeAn(_ posten: Posten) {
        merken("„\(posten.anzeigeName)“ angelegt")
        daten.posten.append(posten)
        geaendert()
    }

    /// Schlussrate per Klick ansparen (z. B. aus der Übersicht).
    func schlussrateAnsparen(_ posten: Posten) {
        merken("Schlussrate für „\(posten.anzeigeName)“ wird angespart")
        synchronisiereSchlussrate(fuer: posten, zahlung: .ansparen)
        geaendert()
    }

    /// Anschlussfinanzierung per Klick einplanen (z. B. aus der Übersicht); Rate vorerst wie bisher.
    func anschlussEinplanen(_ posten: Posten) {
        merken("Anschlussfinanzierung für „\(posten.anzeigeName)“ eingeplant")
        synchronisiereSchlussrate(fuer: posten, zahlung: .anschluss)
        geaendert()
    }

    /// Wie die Schlussrate dieses Postens derzeit eingeplant ist.
    func schlussrateZahlung(_ posten: Posten) -> SchlussrateZahlung {
        guard let v = daten.posten.first(where: { $0.gehoertZu == posten.id }) else { return .offen }
        return v.istEinmalig ? .ansparen : .anschluss
    }

    /// Voraussichtliche Rate der Anschlussfinanzierung, falls eingeplant.
    func anschlussRate(_ posten: Posten) -> Double? {
        daten.posten.first { $0.gehoertZu == posten.id && !$0.istEinmalig }?.betrag
    }

    private func synchronisiereSchlussrate(fuer p: Posten, zahlung: SchlussrateZahlung?, anschlussRate: Double? = nil) {
        let verknuepft = daten.posten.firstIndex { $0.gehoertZu == p.id }
        let bisher = schlussrateZahlung(p)
        let soll = zahlung ?? bisher
        let h = Monate.heute()
        let neu: Posten?
        switch soll {
        case .offen:
            neu = nil
        case .ansparen:
            neu = p.schlussratenPosten(seit: Monate.schluessel(jahr: h.jahr, monat: h.monat))
        case .anschluss:
            let rate = anschlussRate ?? verknuepft.map { daten.posten[$0].betrag } ?? p.betrag
            neu = p.anschlussPosten(rate: rate)
        }
        guard let neu else {
            if let i = verknuepft { daten.posten.remove(at: i) }
            return
        }
        if let i = verknuepft, soll == bisher {
            // ID, Ansparbeginn bzw. ein selbst eingetragenes Ende bleiben, der Rest folgt der Finanzierung.
            daten.posten[i].name = neu.name
            daten.posten[i].anbieter = neu.anbieter
            daten.posten[i].betrag = neu.betrag
            daten.posten[i].kategorie = neu.kategorie
            daten.posten[i].aktiv = neu.aktiv
            if soll == .ansparen {
                daten.posten[i].monat = neu.monat
                daten.posten[i].jahr = neu.jahr
            } else {
                daten.posten[i].seit = neu.seit
                daten.posten[i].tag = neu.tag
            }
        } else {
            if let i = verknuepft { daten.posten.remove(at: i) }
            daten.posten.append(neu)
        }
    }

    func loesche(_ posten: Posten) {
        merken("„\(posten.anzeigeName)“ gelöscht")
        daten.posten.removeAll { $0.id == posten.id || $0.gehoertZu == posten.id }
        geaendert()
    }

    /// „Neuer Betrag ab …“: alter Betrag bis zum Vormonat, neuer ab `abIndex`.
    func aendereBetrag(_ posten: Posten, auf neuerBetrag: Double, abIndex: Int) {
        merken("Betrag von „\(posten.anzeigeName)“ geändert")
        daten.posten = daten.posten.mitBetragsaenderung(posten.id, neuerBetrag: neuerBetrag, abIndex: abIndex)
        geaendert()
    }

    /// Wechsel-Wecker: Vergleich erledigt, nächste Erinnerung in einem Jahr bzw. vor der nächsten Verlängerung.
    func alsVerglichenMarkieren(_ posten: Posten) {
        guard let i = daten.posten.firstIndex(where: { $0.id == posten.id }) else { return }
        merken()
        let h = Monate.heute()
        daten.posten[i].geprueftAm = Monate.schluessel(jahr: h.jahr, monat: h.monat)
        geaendert()
    }

    func wechselWeckerAus(_ posten: Posten) {
        guard let i = daten.posten.firstIndex(where: { $0.id == posten.id }) else { return }
        merken("Keine Vergleichs-Erinnerung mehr für „\(posten.anzeigeName)“")
        daten.posten[i].wechselWecker = false
        geaendert()
    }

    /// Gekündigt (Wechsel-Check oder Abo-Check): Der Posten endet zum nächsten möglichen Termin.
    func kuendige(_ liste: [Posten]) {
        guard !liste.isEmpty else { return }
        let jetzt = Monate.aktuellerIndex()
        merken(liste.count == 1 ? "„\(liste[0].anzeigeName)“ gekündigt" : "\(liste.count) Abos gekündigt")
        for p in liste {
            guard let i = daten.posten.firstIndex(where: { $0.id == p.id }) else { continue }
            let t = Monate.ausIndex(daten.posten[i].letzterMonatNachKuendigung(ab: jetzt))
            daten.posten[i].endetAm = Monate.schluessel(jahr: t.jahr, monat: t.monat)
            daten.posten[i] = daten.posten[i].bereinigt
        }
        geaendert()
    }

    /// Vorschlag aus „Gerade wichtig“ übernehmen (lässt sich mit ⌘Z zurücknehmen).
    func uebernehme(_ vorschlag: Vorschlag) {
        merken(vorschlag.erledigt)
        daten = vorschlag.anwenden(daten)
        geaendert()
    }

    /// Kurz vor dem Gehalt: Rest in die Ziele umbuchen und den Monat gleich mit abschließen
    /// (ein Schritt für ⌘Z). `kontostand` ist schon aufs Monatsende umgerechnet.
    func abschlussVorGehalt(monatIndex: Int, kontostand: Double, tagesgeld: Double?, teile: [MehrSparen],
                            notiz: String? = nil, info: AbschlussInfo? = nil) {
        let summe = teile.reduce(0.0) { $0 + $1.betrag }
        let t = Monate.ausIndex(monatIndex)
        merken(summe > 0 ? "\(summe.euroGerundet) umgebucht, \(Monate.name(t.monat)) abgeschlossen"
                         : "\(Monate.name(t.monat)) abgeschlossen")
        daten.bucheRestUm(teile, jetzt: Monate.aktuellerIndex())
        let s = MonatsEintrag.schluessel(jahr: t.jahr, monat: t.monat)
        var e = daten.verlauf.first(where: { $0.id == s }) ?? {
            var neu = MonatsEintrag(id: s)
            neu.uebernehme(Kennzahlen(posten: daten.posten, jahr: t.jahr, monat: t.monat))
            return neu
        }()
        e.kontostand = kontostand
        if let tagesgeld { e.tagesgeld = tagesgeld }
        if let notiz, !notiz.isEmpty { e.notiz = notiz }
        e.abschlussInfo = info
        e.abgeschlossen = true
        e.automatisch = false
        daten.verlauf.removeAll { $0.id == s }
        daten.verlauf.append(e)
        daten.verlauf.sort { $0.id < $1.id }
        geaendert()
    }

    func dupliziere(_ posten: Posten) {
        var kopie = posten
        kopie.id = UUID()
        kopie.umsatzKennung = nil
        kopie.name += " (Kopie)"
        speichere(kopie)
    }

    // MARK: Zwischenspeicher

    /// Hülle, damit auch `nil`-Ergebnisse gemerkt werden.
    private struct Gemerkt<T> { let wert: T }
    @ObservationIgnored private var merker: [String: Any] = [:]
    @ObservationIgnored private var merkerDaten: AppDaten?
    @ObservationIgnored private var merkerTag = 0

    /// Merkt sich teure Ergebnisse (z. B. für „Gerade wichtig“, das Übersicht, Menüleisten-Symbol und
    /// Menüleisten-Fenster gleichzeitig brauchen), bis sich die Daten oder der Tag ändern.
    /// `schluessel` muss alle weiteren Eingaben enthalten (Einstellungen o. Ä.).
    func gemerkt<T>(_ schluessel: String, _ rechne: () -> T) -> T {
        _ = tagesStand  // Ansichten, die hierüber rechnen, hängen damit auch vom Tag ab.
        let tag = Tage.heute()
        if tag != merkerTag || merkerDaten != daten {
            merker.removeAll()
            merkerDaten = daten
            merkerTag = tag
        }
        if let g = merker[schluessel] as? Gemerkt<T> { return g.wert }
        let wert = rechne()
        merker[schluessel] = Gemerkt(wert: wert)
        return wert
    }

    // MARK: Kontoauszug

    @ObservationIgnored private var abgleichCache: (schluessel: String, abgleich: Abgleich)?

    /// Zuordnung der eingelesenen Umsätze zu den Posten (zwischengespeichert bis zur nächsten Änderung).
    var abgleich: Abgleich {
        let d = UserDefaults.standard
        let umbuchung = (d.object(forKey: "ruecklagenkontoAn") as? Bool ?? true) ? d.double(forKey: "dauerauftragRuecklagen") : 0
        let schluessel = "\(daten.geaendert.timeIntervalSince1970)-\(daten.umsaetze.count)-\(daten.posten.count)-\(umbuchung)"
        if let c = abgleichCache, c.schluessel == schluessel { return c.abgleich }
        let a = daten.abgleich(umbuchung: umbuchung)
        abgleichCache = (schluessel, a)
        return a
    }

    /// Liest eine CSV aus dem Online-Banking ein und übernimmt die Umsätze (⌘Z-fähig).
    /// Gibt den gelesenen Auszug zurück (z. B. fürs Zurückrechnen des Kontostands beim Monatsabschluss).
    func liesKontoauszug(von url: URL) throws -> Kontoauszug {
        let zugriff = url.startAccessingSecurityScopedResource()
        defer { if zugriff { url.stopAccessingSecurityScopedResource() } }
        let data = try Data(contentsOf: url)
        let auszug = try KontoauszugLeser.lese(data)
        merken("Kontoauszug eingelesen")
        daten.uebernimm(auszug)
        geaendert()
        return auszug
    }

    /// Kurzer Bericht nach dem Einlesen.
    func zusammenfassung(_ a: Kontoauszug) -> String {
        let ids = Set(a.umsaetze.map(\.id))
        let ab = abgleich
        let zugeordnet = ab.zuordnung.keys.filter { ids.contains($0) }.count + ab.umbuchungen.filter { ids.contains($0) }.count
        var text = "\(a.umsaetze.count) Umsätze vom \(Tage.text(a.von, mitJahr: true)) bis \(Tage.text(a.bis, mitJahr: true)) eingelesen, \(zugeordnet) davon gehören zu deinen Posten."
        if a.vorgemerkt > 0 {
            text += " \(a.vorgemerkt) nur vorgemerkte kommen mit dem nächsten Auszug."
        }
        return text
    }

    func umsaetzeLoeschen() {
        merken("Eingelesene Umsätze gelöscht")
        daten.umsaetze = []
        daten.auszuege = []
        for i in daten.posten.indices { daten.posten[i].umsatzKennung = nil }
        geaendert()
    }

    /// Abbuchung kam nicht mehr: Der Posten endet mit dem Monat davor.
    func beende(_ posten: Posten, nachMonat letzter: Int) {
        guard let i = daten.posten.firstIndex(where: { $0.id == posten.id }) else { return }
        merken("„\(posten.anzeigeName)“ beendet")
        daten.posten[i].endetAm = Monate.schluessel(index: letzter)
        daten.posten[i] = daten.posten[i].bereinigt
        geaendert()
    }

    // MARK: Monatsabschluss

    private func mitEintrag(jahr: Int, monat: Int, _ aendern: (inout MonatsEintrag) -> Void) {
        merken()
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

    func schliesseMonat(jahr: Int, monat: Int, kontostand: Double?, tagesgeld: Double? = nil, notiz: String,
                        info: AbschlussInfo? = nil) {
        mitEintrag(jahr: jahr, monat: monat) { e in
            e.kontostand = kontostand
            e.tagesgeld = tagesgeld
            e.notiz = notiz.trimmingCharacters(in: .whitespacesAndNewlines)
            e.abschlussInfo = info
            e.abgeschlossen = true
            e.automatisch = false
        }
    }

    /// Letzter eingetragener Stand des Rücklagenkontos (Monatsende).
    func letzterTagesgeldStand(vor index: Int? = nil) -> (index: Int, stand: Double)? {
        daten.verlauf
            .filter { $0.tagesgeld != nil && (index == nil || $0.index < index!) }
            .max { $0.index < $1.index }
            .map { ($0.index, $0.tagesgeld ?? 0) }
    }

    /// Prognose des Rücklagenkontos ab dem letzten bekannten Stand bis 12 Monate in die Zukunft.
    func ruecklagenPrognose() -> RuecklagenPrognose? {
        guard let start = letzterTagesgeldStand() else { return nil }
        return daten.posten.ruecklagenPrognose(startIndex: start.index, startStand: start.stand,
                                               bisIndex: Monate.aktuellerIndex() + 12)
    }

    /// Erwarteter Stand des Rücklagenkontos am Ende eines Monats (für den Vorschlag beim Abschluss).
    func erwartetesTagesgeld(jahr: Int, monat: Int) -> Double? {
        let ziel = Monate.index(jahr: jahr, monat: monat)
        guard let start = letzterTagesgeldStand(vor: ziel) else { return nil }
        return daten.posten.ruecklagenPrognose(startIndex: start.index, startStand: start.stand, bisIndex: ziel)
            .stand(amEndeVon: ziel)
    }

    /// Nach so vielen Tagen im neuen Monat schließt die App den Vormonat selbst ab.
    static let autoAbschlussTage = 5

    /// Schließt vergangene, offene Monate automatisch ab: den Vormonat erst, wenn
    /// `nachTagen` Tage des neuen Monats vorbei sind, ältere Monate sofort.
    /// Der Kontostand bleibt leer. `nachTagen == 0` schaltet das ab.
    @discardableResult
    func automatischAbschliessen(nachTagen: Int) -> [String] {
        guard nachTagen > 0, !istLeer else { return [] }
        let heute = Monate.heute()
        let aktuell = MonatsEintrag.schluessel(jahr: heute.jahr, monat: heute.monat)
        let vm = Monate.verschoben(um: -1)
        let vormonat = MonatsEintrag.schluessel(jahr: vm.jahr, monat: vm.monat)
        var geschlossen: [String] = []
        for i in daten.verlauf.indices {
            let e = daten.verlauf[i]
            guard e.id < aktuell, !e.abgeschlossen else { continue }
            if e.id == vormonat && heute.tag <= nachTagen { continue }
            daten.verlauf[i].abgeschlossen = true
            daten.verlauf[i].automatisch = true
            geschlossen.append(e.titel)
        }
        if !geschlossen.isEmpty {
            daten.geaendert = Date()
            speichernLokal()
        }
        return geschlossen
    }

    /// Was die Übersicht zum Vormonat anzeigen soll.
    enum AbschlussHinweis {
        /// Vormonat ist noch offen; `restTage` bis zum automatischen Abschluss (nil = nie).
        case offen(MonatsEintrag, restTage: Int?)
        /// Vormonat wurde automatisch abgeschlossen, Kontostand fehlt noch.
        case automatisch(MonatsEintrag)
    }

    func abschlussHinweis(nachTagen: Int) -> AbschlussHinweis? {
        let vm = Monate.verschoben(um: -1)
        guard let e = eintrag(jahr: vm.jahr, monat: vm.monat) else { return nil }
        let heute = Monate.heute().tag
        if !e.abgeschlossen {
            return .offen(e, restTage: nachTagen > 0 ? max(nachTagen - heute + 1, 0) : nil)
        }
        if e.automatisch && e.kontostand == nil {
            return .automatisch(e)
        }
        return nil
    }

    func speichere(_ eintrag: MonatsEintrag) {
        merken()
        if let i = daten.verlauf.firstIndex(where: { $0.id == eintrag.id }) {
            daten.verlauf[i] = eintrag
        } else {
            daten.verlauf.append(eintrag)
            daten.verlauf.sort { $0.id < $1.id }
        }
        geaendert()
    }

    func loesche(_ eintrag: MonatsEintrag) {
        merken("\(eintrag.titel) aus dem Verlauf gelöscht")
        daten.verlauf.removeAll { $0.id == eintrag.id }
        geaendert()
    }

    // MARK: Ziele

    func speichere(_ ziel: Sparziel) {
        merken()
        if let i = daten.ziele.firstIndex(where: { $0.id == ziel.id }) {
            daten.ziele[i] = ziel
        } else {
            daten.ziele.append(ziel)
        }
        geaendert()
    }

    func loesche(_ ziel: Sparziel) {
        merken("Ziel „\(ziel.name)“ gelöscht")
        daten.ziele.removeAll { $0.id == ziel.id }
        geaendert()
    }

    // MARK: Regelmäßige Prüfung

    /// Wechsel-Wecker bei monatlichen Verträgen ohne Mindestlaufzeit (z. B. Versicherungen): Die Jahresfrist bis zum
    /// ersten „Vergleichen“ beginnt beim Anlegen – nicht sofort „Noch nie verglichen“ für jeden neuen Vertrag.
    /// Handy/Internet/Strom bleiben außen vor, dort fragt erst die Checkliste nach der Mindestlaufzeit.
    @discardableResult
    private func vergleichsFristStarten() -> Bool {
        let h = Monate.heute()
        let jetzt = Monate.schluessel(jahr: h.jahr, monat: h.monat)
        var geaendert = false
        for i in daten.posten.indices {
            let p = daten.posten[i]
            guard p.geprueftAm == nil, p.wechselWeckerAktiv, !p.hatTypischeMindestlaufzeit, p.rhythmus == .monatlich,
                  p.bindungBis == nil, p.kuendigungsfrist == nil else { continue }
            daten.posten[i].geprueftAm = jetzt
            geaendert = true
        }
        return geaendert
    }

    /// Hält den aktuellen Monat im Verlauf fest (z. B. nach einem Monatswechsel).
    /// Beim Tageswechsel, Aufwachen, Umstellen der Uhr und Aktivieren der App: neuen Tag übernehmen.
    func tagPruefen() {
        let tag = Tage.heute()
        guard tag != tagesStand else { return }
        tagesStand = tag
        pruefen()
    }

    func pruefen() {
        guard !istLeer else { return }
        if verlaufAktualisieren() { speichernLokal() }
    }

    private func geaendert() {
        daten.geaendert = Date()
        daten.version = 2
        vergleichsFristStarten()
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
            try FileManager.default.createDirectory(at: datenOrdner, withIntermediateDirectories: true)
            let data = try Store.encoder.encode(daten)
            try data.write(to: datenDatei, options: .atomic)
            taeglicheSicherung(data)
        } catch {
            meldung = "Speichern fehlgeschlagen: \(error.localizedDescription)"
        }
    }

    private static func zeitstempel() -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd_HH-mm"
        return f.string(from: Date())
    }

    private static func tagesstempel() -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: Date())
    }

    /// Einmal pro Tag eine Kopie in „Sicherungen“; ältere als die letzten 30 werden entfernt.
    private func taeglicheSicherung(_ data: Data) {
        guard !istLeer else { return }
        let fm = FileManager.default
        let datei = sicherungsOrdner.appendingPathComponent("Finanzmappe-\(Store.tagesstempel()).json")
        guard !fm.fileExists(atPath: datei.path) else { return }
        try? fm.createDirectory(at: sicherungsOrdner, withIntermediateDirectories: true)
        try? data.write(to: datei, options: .atomic)

        let taeglich = ((try? fm.contentsOfDirectory(atPath: sicherungsOrdner.path)) ?? [])
            .filter { $0.hasPrefix("Finanzmappe-") && $0.hasSuffix(".json") && !$0.contains("vor-") }
            .sorted()
        if taeglich.count > Store.maxSicherungen {
            for name in taeglich.prefix(taeglich.count - Store.maxSicherungen) {
                try? fm.removeItem(at: sicherungsOrdner.appendingPathComponent(name))
            }
        }
    }

    /// Legt vor Import oder Löschen eine Sicherung des bisherigen Stands an.
    private func sichern(anlass: String) {
        guard !istLeer || !daten.verlauf.isEmpty else { return }
        guard let data = try? Store.encoder.encode(daten) else { return }
        try? FileManager.default.createDirectory(at: sicherungsOrdner, withIntermediateDirectories: true)
        let datei = sicherungsOrdner.appendingPathComponent("Finanzmappe-vor-\(anlass)-\(Store.zeitstempel()).json")
        try? data.write(to: datei, options: .atomic)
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
            sichern(anlass: "Import")
            merken("Sicherung importiert")
            daten = neu
            geaendert()
            meldung = "\(neu.posten.count) Posten importiert."
        } catch {
            meldung = "Import fehlgeschlagen: Die Datei ist keine gültige Finanzmappe-Sicherung."
        }
    }

    func allesLoeschen() {
        merken("Alle Daten gelöscht")
        sichern(anlass: "Loeschen")
        daten = AppDaten()
        speichernLokal()
        meldung = "Alle Daten wurden gelöscht. Eine Sicherung liegt im Ordner „Sicherungen“."
    }
}
