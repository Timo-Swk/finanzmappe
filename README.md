# Finanzmappe

Persönliche Finanzplanung als native macOS-App (SwiftUI, macOS 14+).
Deine Daten bleiben ausschließlich auf deinem Mac – dieses Repository enthält nur den Programmcode.

## Funktionen

- **Übersicht** – frei verfügbares Geld, Aufteilung des Einkommens, Monatsfortschritt, Hinweise
- **Fälligkeiten** – Monatskalender mit allen Abbuchungen, Vorschau der Jahreszahlungen
- **Monatsabschluss** – Buchungen abhaken, Kontostand eintragen
- **Ziele & Szenarien** – Sparziele (z. B. Notgroschen) und „Was wäre, wenn …?“
- **Verlauf** – Entwicklung von Planung und Kontostand
- **Menüleiste** – frei verfügbar und nächste Abbuchung auf einen Blick, Erinnerungen am Vorabend
- **Updates** – neue Versionen direkt in der App installieren

## Installieren

1. `scripts/Finanzmappe installieren.command` auf den Mac laden.
2. Rechtsklick → **Öffnen**. Beim ersten Mal fragt das Skript nach einem GitHub-Lese-Schlüssel.
3. Danach kommen Updates über den Knopf **„Jetzt aktualisieren“** in der App. Jedes Update hebt die bisherige Version auf:
   Einstellungen → Updates → **„Zurück zu Version …“** holt sie zurück.

Mit eingeschalteter Menüleiste startet die Finanzmappe beim Anmelden von selbst (abschalten: Systemeinstellungen →
Allgemein → Anmeldeobjekte). Fenster zu = nur noch Menüleiste, ⌘Q beendet ganz.

### Deinstallieren

Einstellungen → **„Finanzmappe restlos deinstallieren …“** oder `scripts/Finanzmappe deinstallieren.command`.
Entfernt werden die App, Einstellungen, Autostart, Mitteilungen, GitHub-Schlüssel, die aufgehobene Vorversion und die
macOS-Freigaben. Deine Finanzdaten (`Finanzmappe.json` + `Sicherungen`) bleiben, außer du wählst ausdrücklich, sie mitzulöschen.

### GitHub-Lese-Schlüssel erstellen

github.com → Settings → Developer settings → **Fine-grained personal access tokens** → *Generate new token*

- Repository access: **Only select repositories** → `finanzmappe`
- Permissions → Repository permissions → **Contents: Read-only**
- Ablaufdatum nach Wunsch (z. B. 1 Jahr)

## Wie Updates entstehen

Jeder Push auf `main`, der Code ändert, startet `.github/workflows/build.yml`:
GitHub baut auf einem Mac eine Universal-App (Apple Silicon + Intel), signiert sie ad hoc
und veröffentlicht sie als Release `build-<Nummer>` mit `Finanzmappe.zip`.
Die App vergleicht ihre Build-Nummer mit dem neuesten Release.

## Lokal bauen (optional)

```sh
bash scripts/build-app.sh      # erzeugt Finanzmappe.app im Projektordner
```

Oder `Package.swift` in Xcode öffnen und ▶︎ drücken.

## Daten

`Dokumente/Finanzmappe/Finanzmappe.json` – lesbares JSON, kompatibel zu Version 1 (wird beim ersten Start automatisch übernommen).
Der Ordner lässt sich unter *Daten & Einstellungen → Speicherort* ändern.
Im Unterordner `Sicherungen` legt die App täglich eine Kopie ab (die letzten 30 Tage).
