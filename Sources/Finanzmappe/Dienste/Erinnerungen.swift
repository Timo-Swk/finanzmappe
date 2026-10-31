import Foundation
import UserNotifications

/// Mitteilungen nur, wenn es zählt: am Vorabend von Jahres-/Quartals-/Einmalzahlungen (monatliche Routine-Abbuchungen
/// bewusst nicht), drei Tage bevor das Girokonto laut Plan knapp wird, und am Monatsersten zum Abschluss
/// (mit Umbuchung und Kündigungsterminen).
enum Erinnerungen {
    private static let praefix = "finanzmappe.erinnerung."

    /// Mitteilungen gibt es nur in der installierten App (nicht beim Start aus Xcode/Terminal).
    private static var verfuegbar: Bool {
        Bundle.main.bundleURL.pathExtension == "app" && Bundle.main.bundleIdentifier != nil
    }

    /// `ruecklagenkonto`: Name des Rücklagenkontos, falls genutzt – dann steht die Umbuchung mit in der Mitteilung
    /// (mit `dauerauftrag` nur, wenn etwas zu tun ist).
    static func aktualisieren(posten: [Posten], an: Bool, abBetrag: Double, monatsabschluss: Bool = false,
                              ruecklagenkonto: String? = nil, dauerauftrag: Double = 0,
                              engpass: GirokontoEngpass? = nil) async {
        guard verfuegbar else { return }
        let center = UNUserNotificationCenter.current()
        let alte = await center.pendingNotificationRequests()
            .map(\.identifier)
            .filter { $0.hasPrefix(praefix) }
        center.removePendingNotificationRequests(withIdentifiers: alte)
        guard an || monatsabschluss else { return }

        let erlaubt = (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
        guard erlaubt else { return }

        let kal = Monate.kalender
        let jetzt = Date()

        if monatsabschluss {
            // Am 1. der nächsten zwei Monate um 10 Uhr.
            for start in Monate.naechsteMonate(3).dropFirst() {
                guard let zeitpunkt = kal.date(bySettingHour: 10, minute: 0, second: 0, of: start),
                      zeitpunkt > jetzt,
                      let vormonat = kal.date(byAdding: .month, value: -1, to: start) else { continue }
                let name = Monate.name(kal.component(.month, from: vormonat))
                let inhalt = UNMutableNotificationContent()
                inhalt.title = "\(name) abschließen"
                inhalt.body = "Trag deine Kontostände vom Monatsende ein – dauert eine Minute."
                if let konto = ruecklagenkonto,
                   let u = posten.umbuchungsHinweis(jahr: kal.component(.year, from: start), monat: kal.component(.month, from: start),
                                                    tag: 1, dauerauftrag: dauerauftrag) {
                    inhalt.body += " Umbuchen: " + u.kurztext(kontoName: konto) + "."
                }
                // Letzter Monat, in dem sich ein Vertrag noch kündigen lässt.
                let i = Monate.index(jahr: kal.component(.year, from: start), monat: kal.component(.month, from: start))
                let letzteChance = posten.filter { $0.kuendigungsTermin(ab: i)?.stichtag == i && $0.wechselGrund(jetzt: i) != nil }
                if !letzteChance.isEmpty {
                    inhalt.body += " Nur noch diesen Monat kündbar: " + letzteChance.map(\.name).joined(separator: ", ") + "."
                }
                inhalt.sound = .default
                let teile = kal.dateComponents([.year, .month, .day, .hour, .minute], from: zeitpunkt)
                let ausloeser = UNCalendarNotificationTrigger(dateMatching: teile, repeats: false)
                let id = praefix + "abschluss." + String(Int(start.timeIntervalSince1970))
                try? await center.add(UNNotificationRequest(identifier: id, content: inhalt, trigger: ausloeser))
            }
        }
        guard an else { return }
        // Girokonto wird knapp: drei Tage vorher um 10 Uhr (ist das schon vorbei, am Vorabend).
        if let e = engpass {
            let tag = Monate.datum(jahr: e.jahr, monat: e.monat, tag: e.tag)
            let zeiten: [(tage: Int, stunde: Int)] = [(-3, 10), (-1, 18)]
            let kandidaten: [Date] = zeiten.compactMap { z in
                kal.date(byAdding: .day, value: z.tage, to: tag)
                    .flatMap { kal.date(bySettingHour: z.stunde, minute: 0, second: 0, of: $0) }
            }
            if let zeitpunkt = kandidaten.first(where: { $0 > jetzt }) {
                let inhalt = UNMutableNotificationContent()
                inhalt.title = "Girokonto wird am \(e.datumText) knapp"
                inhalt.body = "Laut Plan voraussichtlich \(e.stand.euroGerundet)."
                    + (ruecklagenkonto.map { " Hol rechtzeitig etwas vom \($0) zurück." } ?? " Plane einen Puffer ein.")
                inhalt.sound = .default
                let teile = kal.dateComponents([.year, .month, .day, .hour, .minute], from: zeitpunkt)
                let ausloeser = UNCalendarNotificationTrigger(dateMatching: teile, repeats: false)
                try? await center.add(UNNotificationRequest(identifier: praefix + "engpass", content: inhalt, trigger: ausloeser))
            }
        }
        // Gruppiert nach Tag: nur Jahres-, Quartals- und einmalige Zahlungen der nächsten zwei Monate –
        // die monatlichen kennst du, die müssen nicht jedes Mal piepen.
        let wichtig = posten.naechsteBuchungen(monate: 2)
            .filter { $0.betrag >= abBetrag && $0.posten.rhythmus != .monatlich }
        let nachTag = Dictionary(grouping: wichtig, by: { kal.startOfDay(for: $0.datum) })
        for (tag, buchungen) in nachTag {
            guard let vorabend = kal.date(byAdding: .day, value: -1, to: tag),
                  let zeitpunkt = kal.date(bySettingHour: 18, minute: 0, second: 0, of: vorabend),
                  zeitpunkt > jetzt else { continue }
            let summe = buchungen.reduce(0.0) { $0 + $1.betrag }
            let inhalt = UNMutableNotificationContent()
            inhalt.title = "Morgen wird abgebucht"
            if buchungen.count == 1, let b = buchungen.first {
                inhalt.body = "\(b.posten.name) · \(b.betrag.euro)"
            } else {
                let namen = buchungen.prefix(3).map(\.posten.name).joined(separator: ", ")
                inhalt.body = "\(buchungen.count) Zahlungen · \(summe.euro) (\(namen)\(buchungen.count > 3 ? " …" : ""))"
            }
            inhalt.sound = .default
            let teile = kal.dateComponents([.year, .month, .day, .hour, .minute], from: zeitpunkt)
            let ausloeser = UNCalendarNotificationTrigger(dateMatching: teile, repeats: false)
            let id = praefix + String(Int(tag.timeIntervalSince1970))
            try? await center.add(UNNotificationRequest(identifier: id, content: inhalt, trigger: ausloeser))
        }
    }
}
