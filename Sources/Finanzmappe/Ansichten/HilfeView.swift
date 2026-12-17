import SwiftUI

/// Ein Thema in der Hilfe: kurze, praktische Tipps statt Handbuch.
private struct HilfeThema: Identifiable {
    let symbol: String
    let titel: String
    /// Einzelne Tipps – **fett** und `Code` gehen (Markdown).
    let tipps: [String]
    var id: String { titel }
}

/// „Finanzmappe-Hilfe“ aus dem Hilfe-Menü (⌘?): die wichtigsten Abläufe auf einen Blick.
struct HilfeView: View {
    private let themen: [HilfeThema] = [
        HilfeThema(symbol: "list.bullet.rectangle", titel: "Posten anlegen", tipps: [
            "Alles, was regelmäßig kommt oder geht, ist ein **Posten**: Einnahmen, Ausgaben und Sparen.",
            "Neuer Posten: **+** oben rechts oder **⌘N**. Im Reiter **Ziele** legt derselbe Knopf ein neues Sparziel an. Deine Posten stehen im Reiter **Plan**.",
            "Jahres-, Quartals- und Einmalzahlungen gibst du mit ihrem **echten Betrag** ein – die App rechnet sie auf den Monat um und plant die Rücklage dafür.",
            "Klick auf eine Zeile öffnet den Posten. **Rechtsklick** bietet „Neuer Betrag ab …“, „Duplizieren“ und „Löschen“.",
            "Ändert sich ein Preis, nimm **„Neuer Betrag ab …“** statt den Betrag zu überschreiben – so bleiben frühere Monate richtig.",
            "Ruht ein Abo gerade? Im Posten unten **„Pausieren“** – er bleibt gespeichert, zählt aber nicht mit.",
            "Unter **Plan → Ausgaben** siehst du ganz unten die großen Jahres- und Quartalszahlungen der nächsten 12 Monate.",
        ]),
        HilfeThema(symbol: "text.cursor", titel: "Schnelleingabe in einer Zeile", tipps: [
            "Oben im Feld **„Eintragen …“** (**⌘K**), im „Neuer Posten“-Fenster und in der Menüleiste kannst du einfach losschreiben, zum Beispiel:",
            "`Netflix 13,99 monatlich am 15.`",
            "`Kfz-Versicherung 480 jährlich im März`",
            "`+ Gehalt 2400 am 30.` – ein **+** am Anfang macht eine Einnahme daraus.",
            "`Geschenk 50 einmalig 24.12.` – ohne Datum gilt heute.",
            "Ohne Rhythmus gilt **monatlich**. Enter legt den Posten sofort an; fehlt etwas, öffnet sich der Editor.",
        ]),
        HilfeThema(symbol: "sun.max", titel: "Heute und dein Begleiter", tipps: [
            "Oben sagt dir der **Begleiter** in einem Satz, wie es steht. Darunter der **Zeitstrahl** bis zum Gehalt: Jeder Punkt ist ein Tag mit Abbuchungen – ein Klick zeigt, was abgeht.",
            "**Für dich** zeigt nur, was jetzt ansteht – meist mit einem Klick erledigt. „Nein danke“ blendet einen Vorschlag aus. Steht nichts an, ist alles im Lot.",
            "**Dein Monat** zeigt drei Balken wie im App-Symbol: **Fest** (Fixkosten und Rücklagen), **Frei** (zum Ausgeben) und **Sparen**.",
            "Mit **‹ ›** oben rechts wechselst du den Monat: zurück siehst du den Monatsabschluss, vorwärts die kommenden Fälligkeiten. **Verlauf** daneben zeigt deine Entwicklung über alle Monate.",
        ]),
        HilfeThema(symbol: "checkmark.seal", titel: "Monatsabschluss", tipps: [
            "Einmal im Monat, am besten **kurz vor dem Gehalt**, in drei Schritten: **Kontoauszug** hineinziehen (optional), **Kontostand** eintragen, **Abschließen**.",
            "Fällt der Gehaltstag auf ein Wochenende oder einen Feiertag, rechnet die App mit dem Bankarbeitstag davor; Abbuchungen an solchen Tagen gehen erst am nächsten Bankarbeitstag ab.",
            "Beim Kontostand trägst du ein, was deine Banking-App **jetzt** zeigt. Die App rechnet selbst aufs Monatsende um – mit Kontoauszug auf den Cent genau.",
            "Mit einem **Puffer** (Einstellungen → Girokonto) verteilt sie im letzten Schritt, was darüber liegt, auf deine Ziele.",
            "Vergisst du den Abschluss, erledigt die App ihn nach \(Store.autoAbschlussTage) Tagen selbst.",
            "Danach steht beim Monat (auf **Heute** mit **‹** zurückblättern oder im **Verlauf**), was du eingetragen hast und was umgebucht wurde. Dort lassen sich die Kontostände korrigieren, ohne dass etwas doppelt verteilt wird. Direkt nach dem Abschluss macht **⌘Z** alles rückgängig.",
        ]),
        HilfeThema(symbol: "tray.and.arrow.down", titel: "Kontoauszug einlesen", tipps: [
            "Sparkasse: Umsätze → Exportieren → **„Excel (CSV-CAMT V2)“**. Andere Banken gehen meist auch.",
            "Die Datei einfach **ins Fenster ziehen** – oder im Monatsabschluss bzw. über Ablage → „Kontoauszug einlesen …“.",
            "Die App hakt gefundene Abbuchungen in den Fälligkeiten ab (✓) und meldet neue Beträge, fehlende Abbuchungen und Zahlungen, die noch nicht eingeplant sind.",
            "Die Umsätze bleiben nur in deiner Finanzmappe-Datei auf diesem Mac.",
        ]),
        HilfeThema(symbol: "banknote", titel: "Rücklagenkonto", tipps: [
            "Für Jahres- und Quartalszahlungen legst du jeden Monat etwas aufs Rücklagenkonto (z. B. Tagesgeld) – am einfachsten per Dauerauftrag.",
            "Mit dem Stand aus dem Monatsabschluss prüft die App, ob das Geld für alle anstehenden Zahlungen reicht, und schlägt sonst eine Lösung vor.",
        ]),
        HilfeThema(symbol: "target", titel: "Ziele und Wünsche", tipps: [
            "Beim Anlegen fragt die App nur: **Wie soll das Ziel voll werden?**",
            "**Mit einer festen Sparrate:** Verknüpfst du einen **Sparposten**, wächst das Ziel jeden Monat von selbst. Eine selbst eingetragene Rate (z. B. Gutscheine vom Arbeitgeber) geht nicht vom Girokonto ab.",
            "**Bis zu einem Termin – die App rechnet die Rate aus:** Sie schlägt dir die nötige Sparrate vor und passt sie an, wenn es hinterherhinkt.",
            "**Bis zu einem Termin, wenn etwas übrig bleibt** (z. B. Sondertilgung): kein Muss. Das Ziel bekommt beim Monatsabschluss seinen Monatsanteil aus dem übrigen Geld, vor Zielen ohne Termin – aber höchstens zwei Drittel davon, damit auch deine Wünsche und deine Geldanlage etwas abbekommen. Kurz vor dem Termin erinnert dich „Für dich“, mit **Erledigt** startet es fürs nächste Jahr neu.",
            "**Mit dem, was übrig bleibt:** ein Wunsch. Er bekommt beim Monatsabschluss etwas vom übrigen Geld.",
        ]),
        HilfeThema(symbol: "calendar", titel: "Fälligkeiten", tipps: [
            "Der Monatskalender steht auf **Heute** unten, mit den Summen des Monats darüber.",
            "Mit **‹ ›** oben rechts blätterst du durch die Monate, ein Klick auf den Monat führt zurück zu heute.",
            "Ein Klick auf einen Tag zeigt die Zahlungen daneben; ✓ heißt: im Kontoauszug gefunden.",
        ]),
        HilfeThema(symbol: "keyboard", titel: "Tastenkürzel", tipps: [
            "**⌘N** Neuer Posten (im Reiter Ziele: neues Sparziel)",
            "**⌘1** bis **⌘3** Heute, Plan, Ziele",
            "**⌘K** Schnell eintragen (Feld oben in der Fensterleiste)",
            "**⌘Z** / **⇧⌘Z** Rückgängig / Wiederholen – gilt auch fürs Löschen und übernommene Vorschläge",
            "**⌘,** Einstellungen",
            "**⌘?** Diese Hilfe",
        ]),
        HilfeThema(symbol: "externaldrive", titel: "Daten, Sicherung und Updates", tipps: [
            "Deine Daten liegen nur auf diesem Mac im Ordner **Dokumente/Finanzmappe**. Jeden Tag entsteht automatisch eine Sicherung, dazu eine vor jedem Kontoauszug, Import und „Zurück zu Version …“.",
            "Lässt sich die Datei einmal nicht lesen (z. B. weil iCloud sie noch lädt), speichert die App nichts und bietet dir die **neueste Sicherung** an – deine Datei wird nie mit einer leeren Mappe überschrieben.",
            "Sichern, Importieren und den Speicherort ändern kannst du in den **Einstellungen (⌘,)**.",
            "Gibt es eine neue Version, erscheint oben links ein **Update**-Knopf.",
            "Stimmt nach einem Update etwas nicht: Einstellungen → Updates → **„Zurück zu Version …“** holt die vorherige Version zurück.",
            "Mit Menüleiste startet die Finanzmappe beim Anmelden von selbst. Schließt du das Fenster, bleibt sie oben in der Menüleiste; **⌘Q** beendet sie ganz.",
            "Die Zahl oben in der Menüleiste ist, was bis zum nächsten Gehalt noch abgebucht wird – sie wird mit jeder Abbuchung kleiner. Das Symbol davor zeigt die Lage: **drei Balken wie im App-Symbol** = alles ruhig, **Glühbirne** = im Fenster wartet ein Hinweis, **Liste mit Haken** = Monat abschließen, **Warndreieck** = Konto oder Rücklagen werden knapp.",
            "Ganz unten in den Einstellungen: **„Finanzmappe restlos deinstallieren …“** entfernt die App ohne Reste. Deine Finanzdaten bleiben, wenn du es so wählst.",
        ]),
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 14) {
                    Logo(groesse: 44)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Tipps zur Finanzmappe")
                            .font(.title2.weight(.semibold))
                        Text("Die App nimmt dir das meiste ab – hier steht, wie du sie am besten fütterst.")
                            .font(.callout)
                            .foregroundStyle(Theme.gedaempft)
                    }
                }
                .padding(.bottom, 4)
                ForEach(themen) { thema in
                    Karte(polsterung: 16) {
                        HStack(spacing: 10) {
                            MarkenBadge(symbol: thema.symbol, groesse: 26)
                            Text(thema.titel)
                                .font(.headline)
                        }
                        VStack(alignment: .leading, spacing: 7) {
                            ForEach(thema.tipps, id: \.self) { tipp in
                                HStack(alignment: .firstTextBaseline, spacing: 8) {
                                    Text("•")
                                        .foregroundStyle(Theme.leise)
                                    Text(LocalizedStringKey(tipp))
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                                .font(.body)
                            }
                        }
                    }
                }
            }
            .padding(24)
            .textSelection(.enabled)
        }
        .klareKanteOben()
        .background(Theme.hintergrund)
        .frame(minWidth: 520, minHeight: 480)
    }
}

private extension View {
    /// Ab macOS 26: Text verschwimmt beim Scrollen nicht unter dem Fenstertitel, sondern endet an einer klaren Kante.
    @ViewBuilder func klareKanteOben() -> some View {
        if #available(macOS 26.0, *) {
            self.scrollEdgeEffectStyle(.hard, for: .top)
        } else {
            self
        }
    }
}

/// Eintrag im Hilfe-Menü – als eigene Ansicht, weil Befehle sonst kein Fenster öffnen können.
struct HilfeMenueKnopf: View {
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Button("Finanzmappe-Hilfe") {
            openWindow(id: "hilfe")
        }
        .keyboardShortcut("?", modifiers: .command)
    }
}
