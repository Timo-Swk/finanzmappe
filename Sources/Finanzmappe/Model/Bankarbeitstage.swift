import Foundation

/// Tage, an denen deutsche Banken buchen: Montag bis Freitag ohne bundesweite Feiertage, außerdem nicht am
/// 24. und 31. Dezember. Fällt eine Abbuchung (Lastschrift, Dauerauftrag) auf einen anderen Tag, geht sie am
/// nächsten Bankarbeitstag ab. Das Gehalt kommt dann meist schon am Bankarbeitstag davor (17.12.2026).
/// Rechnet mit Tagesnummern (`Tage`).
enum Bankarbeitstage {
    /// Ostersonntag (Gaußsche Osterformel, Fassung nach Meeus) als Tagesnummer.
    static func ostersonntag(_ jahr: Int) -> Int {
        let a = jahr % 19, b = jahr / 100, c = jahr % 100
        let d = b / 4, e = b % 4, f = (b + 8) / 25, g = (b - f + 1) / 3
        let h = (19 * a + b - d - g + 15) % 30
        let i = c / 4, k = c % 4
        let l = (32 + 2 * e + 2 * i - h - k) % 7
        let m = (a + 11 * h + 22 * l) / 451
        let monat = (h + l - 7 * m + 114) / 31
        let tag = (h + l - 7 * m + 114) % 31 + 1
        return Tage.nummer(jahr, monat, tag)
    }

    /// 0 = Sonntag … 6 = Samstag (Tag 0 = 1.1.1970, ein Donnerstag).
    static func wochentag(_ n: Int) -> Int {
        ((n % 7 + 7) % 7 + 4) % 7
    }

    static func istBankarbeitstag(_ n: Int) -> Bool {
        let w = wochentag(n)
        if w == 0 || w == 6 { return false }
        let t = Tage.teile(n)
        switch (t.monat, t.tag) {
        case (1, 1), (5, 1), (10, 3), (12, 24), (12, 25), (12, 26), (12, 31):
            return false
        default:
            break
        }
        let ostern = ostersonntag(t.jahr)
        // Karfreitag, Ostermontag, Christi Himmelfahrt, Pfingstmontag
        return ![ostern - 2, ostern + 1, ostern + 39, ostern + 50].contains(n)
    }

    /// Der Tag selbst, wenn er ein Bankarbeitstag ist, sonst der nächste.
    static func naechster(_ n: Int) -> Int {
        var x = n
        while !istBankarbeitstag(x) { x += 1 }
        return x
    }

    /// Der Tag selbst, wenn er ein Bankarbeitstag ist, sonst der davor.
    static func vorheriger(_ n: Int) -> Int {
        var x = n
        while !istBankarbeitstag(x) { x -= 1 }
        return x
    }

    /// Geplante Tage, deren Abbuchungen am Tag `n` wirklich abgehen: `n` selbst und die Tage ohne Bankbetrieb
    /// direkt davor. An einem Tag ohne Bankbetrieb geht nichts ab.
    static func abbuchungsTage(fuer n: Int) -> [Int] {
        guard istBankarbeitstag(n) else { return [] }
        var tage = [n]
        var x = n - 1
        while !istBankarbeitstag(x) {
            tage.append(x)
            x -= 1
        }
        return tage
    }
}

extension AppDaten {
    /// Wann das Gehalt des Monats `index` laut Plan kommt: `plan` = eingetragener Tag (ohne Tag der Monatsletzte),
    /// `eingang` = dieser Tag oder – an Wochenende/Feiertag – der Bankarbeitstag davor. Beides Tagesnummern.
    func gehaltsEingang(index: Int) -> (plan: Int, eingang: Int)? {
        guard let g = gehaltsposten(jetzt: index) else { return nil }
        let t = Monate.ausIndex(index)
        let tage = Monate.anzahlTage(jahr: t.jahr, monat: t.monat)
        let plan = Tage.nummer(t.jahr, t.monat, min(g.tag ?? tage, tage))
        return (plan, Bankarbeitstage.vorheriger(plan))
    }

    /// Kommt am Tag `n` ein Gehalt? Auch das des Folgemonats, wenn es auf einen Tag davor vorgezogen wird.
    func gehaltAm(_ n: Int, index: Int) -> (plan: Int, eingang: Int)? {
        for i in [index, index + 1] {
            if let g = gehaltsEingang(index: i), g.eingang == n { return g }
        }
        return nil
    }
}
