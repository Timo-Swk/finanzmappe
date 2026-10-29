# Finanzmappe – Hinweise für die Weiterentwicklung

Native macOS-App (SwiftUI, Swift Package, macOS 14+). Oberfläche und Code-Bezeichner sind **deutsch**.
Nutzer: Timo. Er entwickelt nicht selbst, sondern lässt Änderungen von Claude machen und installiert sie per Update-Knopf.

## Grundregeln

- **Keine persönlichen Finanzdaten ins Repository** (keine Beträge, Namen von Verträgen o. Ä. im Code oder in Tests).
  Die Daten liegen nur lokal in `~/Documents/Finanzmappe/Finanzmappe.json` (Ordner in den Einstellungen änderbar,
  Pfad in UserDefaults `datenOrdnerPfad`), tägliche Sicherungen in `Sicherungen/`. Version 1 lag unter
  `~/Library/Application Support/Finanzmappe/daten.json` und wird beim ersten Start einmalig kopiert.
  Der GitHub-Lese-Schlüssel liegt bewusst getrennt in `~/Library/Application Support/Finanzmappe/github-token`.
- Datenformat (`AppDaten`, `Posten`, `MonatsEintrag`, `Sparziel`) nur **abwärtskompatibel** erweitern:
  neue Felder mit `decodeIfPresent` und Standardwert. Nie Felder umbenennen.
- Swift-5-Sprachmodus (`swift-tools-version: 5.9`). Kein Xcode-Projekt, nur `Package.swift`.
- Farben/Schriften nur über `Theme` (Design/Theme.swift); jede Farbe hat Hell- und Dunkel-Variante.

## Aufbau

- `App/` – Einstieg (`FinanzmappeApp`: Fenster + Menüleiste + Befehle), `RootView` mit Seitenleiste, Willkommen
- `Model/` – Datentypen, Berechnungen (`Kennzahlen`, Buchungen, Szenario), `Store` (Laden/Speichern)
- `Design/` – `Theme`, wiederverwendbare Komponenten (`Seite`, `Karte`, `Chip`, Ring, Balken …)
- `Ansichten/` – eine Datei pro Bereich
- `Dienste/` – `Updater` (GitHub-Releases), `Erinnerungen` (Mitteilungen)

## Release-Ablauf

Push auf `main` → GitHub Actions (`.github/workflows/build.yml`) baut auf `macos-latest` und erstellt Release `build-<run_number>`
mit `Finanzmappe.zip`. Version = `2.0.<run_number>`. Die App prüft `releases/latest` und vergleicht die Build-Nummer.

In dieser Umgebung gibt es keinen Swift-Compiler: **Der CI-Build ist der Compiler.**
Nach dem Push den Build prüfen:

```sh
SHA=$(git rev-parse HEAD)
gh api repos/Timo-Swk/finanzmappe/commits/$SHA/check-runs --jq '.check_runs[] | {name, status, conclusion, id}'
gh api repos/Timo-Swk/finanzmappe/check-runs/<id>/annotations --jq '.[].message'
```

Bei Fehlern schreibt der Workflow die Compiler-Meldungen als Annotationen (Schritt „Compilerfehler melden“).
Erst dem Nutzer Bescheid geben, wenn ein Release mit grünem Build existiert.

## Ideen für später (mit Timo besprochen, noch nicht gebaut)

- **Budget-Töpfe**: frei verfügbares Geld auf variable Ausgaben (Lebensmittel, Tanken, Freizeit) verteilen.
- **Brutto-Netto-Rechner** („wie Bruno“): Lohnsteuer/Soli/KiSt nach amtlichem Programmablaufplan des BMF,
  Sozialabgaben (KV inkl. Zusatzbeitrag der eigenen Kasse, PV mit Kinderlosenzuschlag/Kinderabschlägen, RV, AV,
  Beitragsbemessungsgrenzen). Netto als Gehalt-Posten übernehmen, Gehaltserhöhung brutto im Szenario.
  Aktualität: Rechenweg ändert sich jährlich → jährliches App-Update; Idee: geplante Aufgabe im Dezember,
  die den neuen PAP einbaut und gegen BMF-Prüfwerte testet. Offen: Umfang (nur eigener Fall vs. alles inkl.
  Dienstwagen, Midijob, PKV, Freibeträge).
- **Vorschläge vom 29.10.2026 (Timo: „für später aufheben“)**, Claudes Empfehlung zuerst 1+2, dabei 3:
  1. Laufzeiten & Preisänderungen pro Posten („gültig ab“/„endet am“): Prognose frei verfügbar (z. B. nach letzter Autorate),
     Kündigungsfrist-Erinnerungen, Verlauf bleibt korrekt.
  2. Konten (Giro, Rücklagen, Depot, Bausparer) mit Ständen beim Monatsabschluss → Vermögenskurve;
     Rücklagentopf-Prüfung (reicht das Angesparte für große Jahreszahlungen?) wie in der früheren Numbers-Mappe.
  3. Sicherheitsnetz: Rückgängig (⌘Z) für Löschen/Bearbeiten; Unit-Tests der Berechnungen im CI vor jedem Release.
  - Weitere: Ist-Beträge beim Monatsabschluss (Abweichungen), Jahresrückblick (+ PDF), jährlicher Abo-Check,
    Suche ⌘F / Schnelleingabe aus Menüleiste, Touch-ID-Sperre + verschlüsselte Datei.
  - Abgeraten: CSV-Kontoauszug-Import (Datenflut), Schreibtisch-Widgets (bräuchte bezahlten Developer-Account).
