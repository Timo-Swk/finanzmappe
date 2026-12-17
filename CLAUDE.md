# Finanzmappe – Hinweise für die Weiterentwicklung

Native macOS-App (SwiftUI, Swift Package, macOS 14+). Oberfläche und Code-Bezeichner sind **deutsch**.
Nutzer: Timo. Er entwickelt nicht selbst, sondern lässt Änderungen von Claude machen und installiert sie per Update-Knopf.

## Grundregeln

- **Keine persönlichen Finanzdaten ins Repository** (keine Beträge, Namen von Verträgen o. Ä. im Code oder in Tests).
  Die Daten liegen nur lokal in `~/Documents/Finanzmappe/Finanzmappe.json` (Ordner in den Einstellungen änderbar,
  Pfad in UserDefaults `datenOrdnerPfad`), tägliche Sicherungen in `Sicherungen/`. (Die Übernahme aus Version 1
  `~/Library/Application Support/Finanzmappe/daten.json` ist seit v4.1 entfernt.)
  Der GitHub-Lese-Schlüssel liegt bewusst getrennt in `~/Library/Application Support/Finanzmappe/github-token`.
- Datenformat (`AppDaten`, `Posten`, `MonatsEintrag`, `Sparziel`) nur **abwärtskompatibel** erweitern:
  neue Felder mit `decodeIfPresent` und Standardwert. Nie Felder umbenennen.
- Swift-5-Sprachmodus (`swift-tools-version: 5.9`). Kein Xcode-Projekt, nur `Package.swift`.
- Farben/Schriften nur über `Theme` (Design/Theme.swift); jede Farbe hat Hell- und Dunkel-Variante.
  Seit v4.0 eigenes Design aus dem App-Symbol (siehe „Neues Design (v4.0)“): Graphit + Limette, Text in
  System-Schriftstilen, `Font.zahl` (SF Rounded) für Beträge und Seitentitel. Hauptknöpfe auf „Heute“/in Hinweisen
  `.buttonStyle(.limette)`. **Blätter** seit 4.1.4 immer mit `BlattRahmen` (siehe „Alles im neuen Design“), Nebenknöpfe in
  Formularen Standard (`.bordered`), nie `.borderedProminent`/`.link` (systemblau).

## Aufbau

- `App/` – Einstieg (`FinanzmappeApp`: Fenster + Menüleiste + Befehle), `RootView` mit Bereichs-Reitern oben, Willkommen.
  Bereiche (Okt. 2026 vereinfacht, **nicht wieder aufblähen**; seit v3.0 Reiter statt Seitenleiste): Übersicht, Fälligkeiten, Posten (Reiter
  Einnahmen/Ausgaben/Sparen, `@AppStorage("postenReiter")`), Ziele (ohne Szenario-Rechner), Verlauf. Einstellungen seit v3.0 als
  eigenes Fenster (⌘,).
  Monatsabschluss ist ein Blatt (`MonatsabschlussBlatt`, Notification `.monatAbschliessen`), kein Bereich.
- `Model/` – Datentypen, Berechnungen (`Kennzahlen`, Buchungen, Rücklagen-Prognose), `Store` (Laden/Speichern)
- `Design/` – `Theme`, wiederverwendbare Komponenten (`Seite`, `Karte`, `Chip`, Ring, Balken …)
- `Ansichten/` – eine Datei pro Bereich
- `Dienste/` – `Updater` (GitHub-Releases), `Erinnerungen` (Mitteilungen)
- App-Icon: `Resources/AppIcon.icon` (Icon-Composer-Format, je Balken eine Glas-Ebene) → `build-app.sh` übersetzt es
  mit `actool` aus Xcode 26 zu `Assets.car` + `AppIcon.icns` (Hinweis-Annotation „App-Icon“ im CI). Fallback:
  `Resources/AppIcon.icns`. Info.plist hat `CFBundleIconName` = `AppIcon`.

## Release-Ablauf

Push auf `main` → GitHub Actions (`.github/workflows/build.yml`) baut auf `macos-latest` und erstellt Release `build-<run_number>`
mit `Finanzmappe.zip`. Die App prüft `releases/latest` und vergleicht die Build-Nummer (Tag), nicht die Version.
**Versionsnummer** (Timo, 31.10.2026): `version.txt` enthält „Haupt.Funktion“ (z. B. `2.1`), die letzte Zahl zählt der Workflow
selbst (Anzahl Releases „Finanzmappe 2.1.*“ → 2.1.0, 2.1.1 …; fehlgeschlagene Builds verbrauchen keine Nummer).
Korrekturen/Kleinigkeiten: nichts tun. Neue Funktion: mittlere Zahl in `version.txt` erhöhen. Großer Umbau
(neues Datenformat, Neugestaltung): vordere Zahl. Bis 2.0.39 hieß jedes Release 2.0.<run_number>.

In dieser Umgebung gibt es keinen Swift-Compiler: **Der CI-Build ist der Compiler.**
Nach dem Push den Build prüfen:

```sh
SHA=$(git rev-parse HEAD)
gh api repos/Timo-Swk/finanzmappe/commits/$SHA/check-runs --jq '.check_runs[] | {name, status, conclusion, id}'
gh api repos/Timo-Swk/finanzmappe/check-runs/<id>/annotations --jq '.[].message'
```

Bei Fehlern schreibt der Workflow die Compiler-Meldungen als Annotationen (Schritt „Compilerfehler melden“).
Erst dem Nutzer Bescheid geben, wenn ein Release mit grünem Build existiert.

## Einfachheit (Timo, 30.10.2026)

„Die App soll Aufgaben abnehmen und nicht alles überkomplizieren.“ Neue Hinweise nur in „Gerade wichtig“,
selten genutzte Felder im Editor unter „Weitere Optionen“, keine neuen Einstellungen ohne Not
(Mitteilungen = ein Schalter, Auto-Abschluss fest `Store.autoAbschlussTage` = 5).

## Produktgrundsatz

**Jede Funktion muss ohne zusätzliche Pflege funktionieren oder Arbeit abnehmen.** Keine neuen Seitenleisten-Bereiche,
lieber bestehende Ansichten klüger machen. Kein manuelles Abhaken (wurde bewusst entfernt) – der Monatsabschluss
fragt nur die Kontostände (Girokonto + Rücklagenkonto/„Tagesgeld“) ab und schließt sonst automatisch.

## Rücklagenkonto

Timo überweist monatlich die Rücklagen für Jahres-/Quartals-/Einmalzahlungen **und** markierte Sparposten
(`aufRuecklagenkonto`) aufs Tagesgeld; fällige Jahreszahlungen holt er bei Bedarf aufs Girokonto zurück.
`ruecklagenPrognose` rechnet ab dem letzten eingetragenen Tagesgeld-Stand (`MonatsEintrag.tagesgeld`) vorwärts.

## Erledigt (Okt. 2026)

Einmalige Ausgaben (Rhythmus `einmalig`, Ansparen bis Fälligkeit), Laufzeiten (`endetAm`, Hinweis „Bald mehr frei“),
Rückgängig ⌘Z mit Hinweisleiste, Unit-Tests im CI (`swift test` vor jedem Release), Monatsabschluss ohne Abhaken,
Rücklagen-Check fürs Tagesgeld, Monatsabschluss-Hinweis + automatischer Abschluss.
Einrichtungs-Checkliste (Übersicht, `Store.einrichtungsPunkte`), Direkt-Bearbeiten per Klick (Notification
`.bearbeitePosten` → `RootView`), „Neuer Betrag ab …“ (`mitBetragsaenderung`: alter Posten endet, Nachfolger mit
`seit`, Verknüpfung `ersetztDurch`), Monatsabschluss im Menüleisten-Fenster, Wechsel-Wecker (`wechselGrund`,
Felder `geprueftAm`/`wechselWecker`), Kategorie-Erkennung beim Tippen (`KategorieErkennung`, ~600 allgemeine Anbieter-/Produktnamen inkl. KI-Dienste
→ Abos, Energieanbieter → Wohnen; Schreibweisen vereinheitlicht: Umlaute, „E.ON“ = „eon“, „+“ = „plus“; kurze Begriffe
und „=wort“ nur als ganzes Wort, „*wort“ = Wortende; erster Treffer gewinnt, Vorrang-Regeln oben; **keine neuen
Kategorien** – Timo will es übersichtlich, 31.10.2026; Energieanbieter aktivieren auch den Wechsel-Wecker).
Bezeichnung + Anbieter (Timo, 31.10.2026, ab v2.0.27/28): **Bezeichnung = wofür** („Kfz-Versicherung“), optionales Feld
`Posten.anbieter` (nur Ausgaben) = Vertragspartner („ADAC“). Unter „Anbieter“ schlägt der Editor passende Anbieter als
Knöpfe vor (`AnbieterVorschlag`: „Strom“ → E.ON, Vattenfall …; eigene Anbieter gleicher Kategorie zuerst; beim Tippen
gefiltert, max. 5). **Kein „Wofür?“ mehr** (Timo: die Richtung ist Zweck → Anbieter, nicht umgekehrt) – steht nur ein
Anbieter in der Bezeichnung, bleibt das ohne Rückfrage so. „ADAC Kfz-Versicherung“ wird beim Anlegen still getrennt
(`ZweckErkennung.aufteilen`, nicht bei Abo-Produktnamen wie „Amazon Prime“). `Posten.anzeigeName` = „Kfz-Versicherung · ADAC“
überall (Listen, Hinweise, Mitteilungen, Rückgängig-Texte). Die einmalige Umstellung der alten Form (Name = Anbieter,
Zweck in `notiz`, v2.0.23–26) samt „Wofür?“-Listen ist seit v2.0.30 entfernt (Timo einziger Nutzer, schon umgestellt).
Eigene Anbieter als Knöpfe nur bei gleicher Art Vertrag (gleiche `AnbieterVorschlag`-Gruppe, sonst gleiche Kategorie). Einnahmen/Sparen haben keine Kategorie-Auswahl (fest `standardKategorie`, `bereinigt`).
`deutetAufLaufzeit` prüft Name **und** Notiz (Laufzeit-Frage in der Checkliste), aber nicht bei
Finanzamt/Kreditkarte/Versicherung/Steuer (`keineLaufzeit`). Kfz-Steuer bleibt bei Mobilität (Timo, 31.10.2026: Autokosten zusammen). Logik dazu in `Model/Assistent.swift`.
Schlussrate bei Finanzierungen (`schlussrate` am Posten mit `endetAm`; optional ansparen → verknüpfter einmaliger
Posten mit `gehoertZu`, wird per `synchronisiereSchlussrate` mitgeführt und mit gelöscht). Alternativ
Anschlussfinanzierung (`SchlussrateZahlung.anschluss`): verknüpfter **Monats**posten ab Fälligkeitsmonat
(`anschlussPosten(rate:)`); Finanzierung erscheint dann nicht in „Bald mehr frei“, keine Warnung. Bleibt die Schlussrate „Noch offen“, meldet sich
„Gerade wichtig“ (und damit die Menüleiste) erst 12 Monate vor Fälligkeit (`Posten.schlussrateVorlaufMonate`, Timo 31.10.2026).
Laufzeit-Arten im Editor: „Unbefristet“ / „Zahlung endet“ (`endetAm`, Finanzierung) / „Mindestlaufzeit, läuft danach
weiter“ (`bindungBis`, Handy/Internet/Strom – Kosten laufen weiter, Wechsel-Wecker meldet sich 2 Monate vor Ende,
Checkliste fragt bei Handy/Internet/Strom/Gas danach). `endetAm` und `bindungBis` schließen sich aus (`bereinigt`).
Übersicht: **eine** Karte „Gerade wichtig“ (`GeradeWichtigKarte`, max. 3 sichtbar, nach Dringlichkeit:
Girokonto-Engpass → Monatsabschluss → Umbuchung → Rücklagen-Lücke (nur ohne passenden Vorschlag) → offene Schlussrate →
Wechsel-Check/Kündigung → Abo-Check → Vorschläge → Einrichtung). Neue Hinweise dort einreihen, keine neuen Karten.
Übersicht sonst nur: Gerade wichtig, Hero (darunter `AusblickZeilen`: Rücklagen-Check, „Bald mehr frei“, nächste große
Zahlung als ruhige Zeilen – frühere Einzelkarten bewusst entfernt, 31.10.2026), „Als Nächstes“.
Umbuchung mit Dauerauftrag (`umbuchungsHinweis`, `@AppStorage("dauerauftragRuecklagen")`, 0 = keiner): App schlägt
einmal den Dauerauftrag vor („Läuft schon“), meldet sich danach nur bei Rückholung für Jahreszahlungen oder wenn der Betrag
nicht mehr passt (nach dem 10. für den nächsten Monatsersten). Anzeigen/Vergessen in Einstellungen → Rücklagenkonto. Umbuchung (`umbuchung(jahr:monat:)`, 1.–10. des Monats + in der Mitteilung am 1.),
Girokonto-Vorschau (`girokontoVerlauf`, `Store.girokontoEngpass`: ab letztem Kontostand, freies Geld gleichmäßig
ausgegeben, meldet nur Minus).
Sparziele schreiben sich fort (`Sparziel.postenID`/`standAm`, `aktualisiert(posten:jetzt:)`, `Store.aktuell`),
Posten-Liste: Beendetes eingeklappt unter „Beendet“, Rhythmus `zweijaehrlich` (nutzt `jahr` als Fälligkeitsjahr).
Kündigungsfrist (`kuendigungsfrist` in Monaten, Editor unter „Laufzeit & Kündigung“, nur bei Bindung oder
nicht-monatlichem Rhythmus): `kuendigungsTermin(ab:)` → Stichtag (Monatsende) + letzter bezahlter Monat; Wechsel-Wecker
erinnert dann 2 Monate vor dem Stichtag („Behalten oder kündigen?“, Knopf „Gekündigt“ → `Store.kuendige` setzt `endetAm`),
Mitteilung am Monatsersten im letzten Kündigungsmonat. Jährlicher Abo-Check (`laufendeAbos`, Kategorien Abos + Freizeit,
`AboCheck.faellig`, `@AppStorage("aboCheckAm")`, Blatt `AboCheckBlatt`): Hinweis in „Gerade wichtig“ nach dem Wechsel-Check.
Ein-Klick-Vorschläge (`Model/Vorschlaege.swift`, `AppDaten.vorschlaege`, `Store.uebernehme`, ⌘Z-fähig): Rücklagenkonto
reicht nicht → befristete „Extra-Rücklage“ (Sparposten aufs Rücklagenkonto, endet nach dem letzten Minus-Monat);
Zahlung endet (letzter Monat + 2 Monate danach, ab 20 €, nicht bei offener Schlussrate/Anschluss) → Sparrate des
offenen Ziels bzw. größten Sparpostens per „Neuer Betrag ab …“ erhöhen (Ziel wird umgehängt), sonst neuer Sparposten;
Ziel erreicht → Rate aufs nächste offene Ziel umleiten (erreichtes Ziel wird eingefroren). „Nein danke“ und
Übernehmen merken die ID in `einrichtungUebersprungen` (keine neue Einstellung).
Übrig gebliebenes Geld (`uebrigesGeld`, 31.10.2026): wächst das Girokonto laut Monatsabschluss drei Monate in Folge
stärker als geplant (ohne Rücklagenkonto abzüglich der Rücklagen, gerechnet gegen den Plan ab nächstem Monat), schlägt die App
vor, die Sparrate ab nächstem Monat um den kleinsten Überschuss (auf 10 € abgerundet) zu erhöhen; „Nein danke“ gilt fürs Quartal.
Ziel-Autopilot (31.10.2026, `Model/ZielAutopilot.swift`): Ziele haben optional „Bis wann?“ (`Sparziel.bis`, im Editor
„Bis zu einem Termin“, nicht beim Notgroschen). `noetigeRate` = Rest / Monate bis Termin, auf 5 € aufgerundet. `zielVerteilung`
erhöht zu niedrige Raten ab nächstem Monat (ab 10 € Abweichung): zuerst aus dem Überschuss anderer Ziele mit Termin, dann aus
freiem Geld (nicht, solange das Girokonto unter dem Puffer liegt); reicht es nicht, wird es später („voll im …“). Ohne Sparposten legt der
Vorschlag einen an und verknüpft ihn. Ziele ohne Termin rührt er nicht an. „Nein danke“ gilt fürs Quartal je Ziel+Termin.
Extra-Geld (frei werdend, übrig geblieben, Rest vor dem Gehalt) verteilt **`verteileMehr`** als Wasserfall: Ziele mit Termin, die
hinterherhängen → Notgroschen bis voll → Ziele ohne Termin + größter Sparposten ohne Ziel (z. B. Timos Geldanlage)
**anteilig nach heutigen Raten** (Timo: keine Prozente einstellen, nicht alles in die Anlage). `offeneZiele` = Dringlichkeit.
Girokonto-Puffer (`@AppStorage("girokontoPuffer")`, Einstellungen → Girokonto, 0 = aus): so viel soll kurz vor dem Gehalt
noch drauf sein. **Unter dem Puffer ist keine Gefahr** (Timo, 31.10.2026): gewarnt wird weiter nur vor dem Minus, aber solange
das Konto laut Plan unter dem Puffer liegt (`AppDaten.unterPuffer`), kommen keine Mehr-Sparen-Vorschläge (frei werdendes Geld,
übriges Geld, Autopilot nur Umschichten) – frei werdendes Geld füllt erst das Girokonto auf. **Ein Kontostand im Monat: kurz vor dem Gehalt** (Timo, 31.10.2026: das Gehalt vom Monatsende ist fürs
nächste Monat; was kurz vor dem nächsten Gehalt über dem Puffer liegt, wird verteilt – keine Vorhersage). Nur mit Puffer > 0:
bis 4 Tage vor dem Gehaltstag (größte monatliche Einnahme, `vorDemGehalt`) Hinweis „<Monat> abschließen – Gehalt kommt am …“
(`GeradeWichtig.restVorGehalt`) → dasselbe `MonatsabschlussBlatt` (seit v2.4 gibt es nur noch dieses eine): echter Girokonto-Stand (+ Tagesgeld per „Übernehmen“ aus dem Plan),
minus feste Abbuchungen und Alltag bis zum Gehalt, minus Puffer → `verteileMehr(einmalig:)`. „Umgebucht ✓“/„Abschließen“ =
`Store.abschlussVorGehalt` (ein ⌘Z-Schritt): Ziel-Stände erhöhen **und** den Monat abschließen. Der Stand wird dafür aufs
Monatsende umgerechnet (`VorDemGehalt.bisMonatsende`: Buchungen inkl. Gehalt mit eingetragenem Mindestbetrag, Alltag;
bei Gehalt in den ersten 10 Tagen wird der Vormonat abgeschlossen und rückwärts gerechnet; heute Umgebuchtes zählt ab).
Ältere Abschlüsse (Stand nach dem Gehalt) bleiben gültig. Normaler Monatsabschluss bleibt Rückfall (für denselben Monat
ausgeblendet, solange der Hinweis ansteht), Auto-Abschluss wie gehabt. Erledigt je Gehaltstermin in
`@AppStorage("restVorGehaltErledigt")`. Timo hat nur das Mindestgehalt eingetragen (Schichtzulagen schwanken) – Zulagen
landen so automatisch in den Zielen; der umgerechnete Monatsend-Stand ist dadurch vorsichtig (zu niedrig).
Mitteilungen bewusst leise: nur Vorabend von nicht-monatlichen Zahlungen, Girokonto-Engpass (3 Tage vorher) und Monatserster.
Schnelleingabe (`Model/Schnelleingabe.swift`, `SchnelleingabeFeld`): oben im „+ Posten“-Blatt und im Menüleisten-Fenster;
Vorschau-Zeile beim Tippen, Enter legt direkt an (`Store.legeAn`, ⌘Z), ohne Betrag/Namen geht es vorausgefüllt in den Editor
(`.neuerPosten` mit `Posten` als Objekt). Ohne Rhythmus = monatlich, „+“ = Einnahme. Einmalig: Datum „02.11.26“/„2.11.2026“/„02.11.“/„heute“/„gestern“ gilt genau so, auch
wenn es heute oder vorbei ist (ohne Jahr: nächstgelegenes Datum); „im Juli“ = nächster Juli; ganz ohne Datum = heute (2.11.2026).
Glattgezogen 31.10.2026: Menüleiste ohne Ring/„Morgen“-Zeile, Abschluss dort füllt das Tagesgeld **nicht** mit dem Plan-Wert
vor (nur „Erwartet … Übernehmen“, sonst prüft der Rücklagen-Check sich selbst) und respektiert „Ausblenden“; Bereich heißt
überall „Fälligkeiten“; „Betrag ändert sich ab …“ speichert vorher die Editor-Änderungen; Abhaken-Reste entfernt
(`MonatsEintrag.bestaetigt` bleibt nur fürs Dateiformat). Zweite Runde (v2.0.29): toter Code raus (Szenario-Rechner,
`zeigeBereich` …), Posten-Editor öffnet überall über `.bearbeitePosten`/`.neuerPosten` (ein Editor in `RootView`),
Mindestlaufzeit-Frage nur bei Handy/Internet/Strom/Gas (`hatTypischeMindestlaufzeit`, nicht bei Versicherungen),
Verlauf ohne „Abgeschlossen“-Schalter (Kontostand eintragen = abgeschlossen). Dritte Runde (v2.0.30): Wechsel-Wecker
bei monatlichen Verträgen ohne Mindestlaufzeit (Versicherungen …) startet die Jahresfrist beim Anlegen
(`Store.vergleichsFristStarten` setzt `geprueftAm`), Rücklagen-Warnung im Ausblick nur, wenn sie nicht schon in
„Gerade wichtig“ steht, Einstellungen ohne „Info“-Abschnitt.
Menüleiste (31.10.2026, **nicht überladen**): Symbol + freier Betrag, ein „•“ dahinter, sobald im Fenster etwas zu tun ist
(`MenueleistenSymbol`, `GeradeWichtig.stehtEtwasAn`). Fenster: „Bis Monatsende gehen noch … ab“ (Abbuchungen mit festem Tag),
genau **ein** Punkt zum Erledigen (Monatsabschluss, sonst wichtigster Hinweis aus „Gerade wichtig“ ohne Einrichtung),
„Seltene Zahlungen“ (nur nicht-monatliche, wie bei Mitteilungen), Schnelleingabe. Hinweise werden für Übersicht und
Menüleiste gemeinsam in `Ansichten/GeradeWichtig.swift` gerechnet (`DynamicProperty`, Ziele über `HinweisZiel`;
Bereichswechsel aus der Menüleiste per Notification `.zeigeBereich`).

## Kontoauszug (v2.1.0, 02.11.2026)

`Model/Kontoauszug.swift`: CSV aus dem Online-Banking einlesen (Sparkasse „Excel (CSV-CAMT V2)“ empfohlen, V8/MT940-CSV und
andere Banken gehen auch – Spalten werden über die Überschrift gefunden, Windows-1252/UTF-8, nur gebuchte Umsätze).
Umsätze liegen in `AppDaten.umsaetze` (+ `auszuege` = abgedeckte Zeiträume, Tagesnummern via `Tage`), höchstens 18 Monate;
erneutes Einlesen ersetzt den Zeitraum (nichts doppelt). `abgleich()` ordnet Umsätze Posten + Fälligkeitsmonat zu
(gemerkter Zahlungspartner `Posten.umsatzKennung` = Mandat/IBAN/Name, PayPal → Händler aus dem Zweck; sonst Name/Anbieter im
Umsatz; sonst genauer Betrag ±4 Tage; Datumsverschiebungen übers Wochenende/Monatsgrenze sind egal; lange Wörter auch als Wortanfang „Rücklagen“ → „Rücklagenbildung“;
monatliche Ausgaben auch vor ihrem `seit`), `Store.abgleich` cached. Rücklagenkonto-Sparposten gelten als bezahlt, wenn die
Umbuchung (Betrag = `ruecklagenZufluss` des Monats oder bestätigter Dauerauftrag, ~7 Tage vor bis 21. des Monats) gefunden wird; weitere Abgänge an dieselbe IBAN zählen auch als Umbuchung (Timo hat zwei Daueraufträge: Rücklagenbildung + Versicherungsrücklagen, 02.11.2026).
Ergebnisse nur in „Gerade wichtig“: neuer Betrag (Vorschlag „Anpassen“ = `mitBetragsaenderung`; monatlich erst bei zwei gleichen
neuen Beträgen oder sauberem Sprung, schwankende Rechnungen nie), nicht eingeplante regelmäßige Zahlung („Aufnehmen“, 3 Monate
in Folge, bei Lastschrift/Dauerauftrag 2; eigene Umbuchungen/Bargeld/Rücklagen-Dauerauftrag ausgenommen) bzw. „Ist X dein
Posten Y?“ (Zuordnen), fehlende Abbuchung (sonst jeden Monat da, ≥ 5 Tage über dem Tag; „Ist beendet“/„Passt so“).
Abbuchungstag falsch (letzte 2–3 Buchungen alle ≥ 5 Tage neben dem eingetragenen Tag, untereinander ≤ 3 Tage) → „Tag ändern“. Fälligkeiten zeigen ✓ an gefundenen Buchungen. Einlesen: CSV ins Fenster ziehen, Ablage-Menü, Einstellungen → Kontoauszug
(dort auch löschen), vor allem **im Monatsabschluss** (`KontoauszugFeld`): Dann gibt Timo den Stand
ein, den das Banking **jetzt** zeigt; `AuszugRueckrechnung` rechnet aufs Monatsende zurück und – ist das Gehalt schon da
(`gehaltImAuszug`) – auf den Stand kurz davor (echtes Gehalt inkl. Zulagen heraus); mit Puffer wird der Rest darüber wie
kurz vor dem Gehalt verteilt (`abschlussVorGehalt`, Erledigt-Schlüssel `gehaltsSchluessel`). Die Sparkassen-CSV hat keinen Saldo.

## Vorausschau aus dem Kontoauszug (v2.2.0, 04.11.2026)

`Model/Vorausschau.swift`, alles als Vorschlag in „Gerade wichtig“ (über `auszugVorschlaege`), keine neue Oberfläche
(Timo, 04.11.2026: „simpel bleiben, Arbeit abnehmen, nicht hinzufügen“). Grundlage sind `offeneUmsaetze` (Umsätze ohne
Posten, ohne eigene Umbuchungen). **Seltene Abbuchungen** (`selteneZahlungen`): gleicher Zahlungspartner alle 3/6/12 Monate,
Betrag ±10 %, dazwischen nichts und lückenlos eingelesen (2× bei Lastschrift/Dauerauftrag, sonst 3×) → „Einplanen“ als
Quartals-/Halbjahres-/Jahresposten mit `umsatzKennung` (Rücklagen-Check meldet dann ggf. die Lücke); eine Lastschrift mit
Mandat, die vor 9–11 Monaten genau einmal kam → „Jedes Jahr?“; passt ein Posten gleichen Rhythmus (±15 %), wird
zugeordnet und dessen Monat/Tag aus dem Auszug übernommen. **Teure Monate** (`teureMonate`): Lag ein Monat im Vorjahr
≥ 150 € und ≥ 30 % über dem Median der Ausgaben ohne Posten (Einzelausgaben ab 500 € zählen nicht), schlägt die App 1–3 Monate
vorher eine einmalige Ausgabe „Mehr Ausgaben im …“ zum Ansparen vor (abzüglich schon geplanter einmaliger Ausgaben;
nur der nächste solche Monat; braucht ein Jahr Auszüge). **Fehlende Abbuchung** gilt jetzt auch für seltene Posten, wenn sie
beim letzten Fälligkeitstermin im Auszug standen (10 Tage Luft, `FehlendeAbbuchung.zuletzt`).

## Wünsche und Ziele mit eigener Rate (v2.3.0, 04.11.2026)

Ziele ohne Sparposten: Mit selbst eingetragener Rate (`Sparziel.monatlich`, z. B. Gutscheine vom Arbeitgeber) wächst der
Stand jeden Monat von selbst (`aktualisiert` → `mitEigenerRate`, ab `standAm`); die Rate steht in keiner Planung, vom
Girokonto geht nichts ab. Ohne Termin, Sparposten und Rate ist ein Ziel ein **Wunsch** (`istWunsch`): Er bekommt nur beim
Verteilen des Rests über dem Puffer (`verteileMehr(einmalig: true)`) etwas – nach Zielen mit Termin und Notgroschen
**die Hälfte** des übrigen Rests, Wünsche der Reihe nach wie in der Ziele-Liste, nur so viel wie fehlt; die andere Hälfte
(und was die Wünsche nicht brauchen) wie bisher. Ohne andere Empfänger alles. Notgroschen ohne Rate wird wie mit Sparposten
zuerst aufgefüllt. `MehrSparen.posten` ist dafür optional. Der Einrichtungs-Hinweis „Sparziel mit einem Sparposten
verknüpfen“ ist entfallen (Timo hatte ihn für Wünsche zu Recht unpassend gefunden). Manuell dazulegen = Stand im Ziel erhöhen.

## Termin ohne Pflicht (v3.3, 15.12.2026)

Timo will die jährliche Sondertilgung seiner Wohnung als Ziel mit Termin, aber **ohne feste Sparrate** (muss nicht voll werden).
Schalter im Ziel-Editor unter „Bis zu einem Termin“: „Kein Muss – ohne feste Sparrate“ (`Sparziel.freiwillig`, dann ohne
Sparposten/Rate). Der Autopilot rührt es nicht an (`noetigeRate` = nil). Beim Monatsabschluss (`verteileMehr(einmalig:)`, Stufe 2b)
bekommt es **nach Pflicht-Terminzielen und Notgroschen, vor allem ohne Termin** (Timo: höher als ohne Termin, aber nicht primär)
seinen Monatsanteil `kursRate` = Rest / Monate bis zum Termin inkl. diesem – hinkt es hinterher, wächst der Anteil von selbst.
Seit 16.12.2026 (Timo: soll nicht den ganzen Überschuss schlucken) zusammen **höchstens zwei Drittel** des dann noch übrigen Rests (mehrere solche Ziele teilen sich das
im Verhältnis ihrer Monatsanteile);
der Rest geht wie gehabt an Wünsche und Geldanlage. Gibt es danach keinen Empfänger, nur der Monatsanteil als Grenze.
Ab dem Monat vor dem Termin „Gerade wichtig“-Vorschlag (`terminOhnePflicht`): angespart X von Y, „Erledigt“ = Stand 0, Termin
+12 Monate (jährlich wiederkehrend); „Nein danke“ je Termin. Keine Warnung, wenn es nicht reicht.

## Oberfläche glattgezogen (v2.4.0, 08.11.2026)

Timo wollte eine ehrliche Bewertung der Oberfläche und hat dann alle drei Vorschläge beauftragt:
- **Ein Monatsabschluss**: `MonatsabschlussBlatt` ist das einzige Abschluss-Fenster (`RestVorGehaltBlatt`/„Was ist übrig?“ entfernt),
  überall heißt es „<Monat> abschließen“. Es fragt immer „Girokonto jetzt“ (Stand laut Banking-App); die Rechnung steckt in
  `AppDaten.abschlussRechnung` (`AbschlussRechnung`, Model/RestVorGehalt.swift): kurz vor dem Gehalt wie bisher `vorDemGehalt`
  (+ Verteilung mit Puffer), sonst mit Kontoauszug genau zurück, ohne Auszug nach Plan (`planBisMonatsende`: laufender Monat
  ab morgen, Vormonat bis zum 10. – heutige Buchungen gelten als erledigt). Später fragt es den Stand vom Monatsende.
  Das Rücklagenkonto wird nach Monatsende mit Datum abgefragt (am 1. kommt die Umbuchung dazu). Die Menüleiste rechnet genauso.
  Verlauf-Zeile ohne Stand zeigt „Kontostand fehlt“.
  Seit 30.11.2026 (Timo: „Warum finde ich das Abschluss-Fenster im Verlauf nicht wieder?“): Das Abschluss-Fenster
  öffnet sich bewusst **nicht** erneut (es würde den Rest doppelt auf die Ziele buchen, „Girokonto jetzt“ passt nur am Tag
  selbst). Stattdessen merkt sich der Abschluss `MonatsEintrag.abschlussInfo` (`AbschlussInfo`: Tag, Stand laut Banking,
  genau/geschätzt, herausgerechnetes Gehalt, Umbuchungen), und `MonatEditor` im Verlauf zeigt das unter „Beim Abschluss am …“
  nur zum Nachlesen.
- **„Abgebucht“ wie die Haken**: `AppDaten.istAbgebucht` – steht die Buchung im Auszug → ja; taucht der Posten sonst im Auszug
  auf (`Abgleich.kennt`) und reicht der Auszug über den Tag → noch offen; sonst nach Datum (Bar-/Kreditkarten-Posten).
  Gilt für die Summen in Fälligkeiten und „Als Nächstes“. Fehlt eine Buchung nur ganz am Ende des Auszugs (er reicht keine
  `abbuchungsLuft` = 5 Tage, selten 10, über den Termin), gilt sie danach wieder nach Datum – Timo liest den Auszug nur einmal im
  Monat ein (02.12.2026). Die Menüleiste (`nochBisGehalt`) zählt so offene Buchungen aus diesem Monat mit, damit sie und
  „Noch offen“ dasselbe zeigen.
- **Hero schlanker**: ohne „Frei“-Chip und Prozent-Plakette (Balken + drei Chips bleiben).

## Apple-Stil (v3.0, 08.11.2026)

Timo wollte die Oberfläche „mehr im Apple-Design“ (Liquid Glass, er nutzt macOS 26/27) und hat alle fünf Vorschläge beauftragt.
Danach am selben Tag korrigiert: **keine Seitenleiste** („wirkt billig/überholt“) und **kein Apple-Grün** – beides nicht wieder einführen.
- **Reiter statt Seitenleiste**: `NavigationStack` mit `BereichsReiter` (segmentierter Picker, `ToolbarItem(.principal)`) oben mittig
  in der Fensterleiste; ⌘1–⌘5 über `Bereich.reiter` (Befehle → `.zeigeBereich`). Normales Fenster mit `.windowToolbarStyle(.unified)`,
  gebaut mit Xcode 26 → Fensterleiste/Knöpfe bekommen Liquid Glass automatisch (Inhalte bewusst ohne Glas).
  **Die Fensterleiste ist für alle Bereiche gleich** (Reiter Mitte, `NeuKnopf` „+“ rechts – im Reiter Ziele legt er ein Sparziel an (`.neuAnlegen` → `.neuesZiel`), sonst einen Posten –, `UpdateKnopf` links, ab macOS 15
  ohne Titel): Ändern sich Einträge beim Wechsel, ruckelt die Glas-Animation (Timo, 3.1.0). Darum steht der Seitentitel wieder
  groß im Inhalt (`Seite`: `kopf` klein darüber, `aktionen` daneben, z. B. `MonatsUmschalter` „‹ Heute ›“ in Fälligkeiten).
  Alle fünf Bereiche bleiben in `RootView.inhalt` (ZStack) aufgebaut, nur der gewählte ist sichtbar: Laut Timos Bildschirmvideo
  wartete die Reiter-Animation sonst ~0,5 s, bis die neue Seite gebaut war (Verzögern half nicht).
  Seiten bekommen deshalb **keine Bindung an `auswahl`** (Übersicht wechselt per `.zeigeBereich`-Notification), sonst rechnen sie
  bei jedem Reiterwechsel neu (3.1.3 ruckelte so). Wechsel = Überblenden (0,22 s), passend zum Gleiten der Markierung.
  Achtung: `.dropDestination` nie um eine `List(selection:)` legen – schluckt die Klicks (Fehler in 3.0.0).
  „Gerade wichtig“ brauchen Übersicht, Menüleisten-Symbol und -Fenster gleichzeitig: Die teuren Rechnungen darin laufen über
  `Store.gemerkt(schluessel) { … }` (gilt, bis sich `daten` oder der Tag ändern; Einstellungen gehören in den Schlüssel).
- **Farben**: `Theme` mit Apple-Systemwerten (Hintergrund #F5F5F7/#1E1E1E, Flächen weiß/#2A2A2C, Kategorien in Systemfarben).
  Akzent = **Systemfarbe des Macs** (`NSColor.controlAccentColor`, `Theme.akzent`/`akzentText`). **Kein `.tint`** an Fenstern/Blättern:
  das färbt in Formularen alle Auswahlwerte und „Abbrechen“ blau (Timo fand das unschön, 3.1.0). Großer freier Betrag in
  `Theme.text`, „Frei“ im Balken als leere Spur. `IconBadge` = farbiges Quadrat mit weißem Symbol wie in den Systemeinstellungen.
- **Listen statt Karten**: `ListenAbschnitt` (Überschrift über der Fläche, Zeilen mit Trennlinien, `hoverHervorhebung()`) für Posten
  (je Kategorie, Beendet) und Verlauf-Monate; „Gerade wichtig“ und Tagesdetail mit Trennlinien. Rechtsklick auf jede Zeile, die den
  Editor öffnet (`oeffnetEditor` bringt „Bearbeiten …“ mit). Karten: Radius 12, Haarlinie statt Rand. Kalender: heute = Kreis in Akzentfarbe.
- **Einstellungen als eigenes Fenster** (`Settings`-Szene, ⌘,); `Bereich` hat nur noch die fünf Reiter. Meldungen aus den Einstellungen
  zeigt `DatenView` selbst (`hier { … }` holt `store.meldung` ab), nicht das Hauptfenster dahinter.
- „Gerade wichtig“-Knöpfe `.bordered` (ruhig), Hauptaktionen in Blättern/Menüleiste `.borderedProminent`.
- **Hilfe** (v3.1, Timo: „Hilfe-Knopf oben soll sinnvolle Tipps geben“): Hilfe-Menü → „Finanzmappe-Hilfe“ (⌘?) öffnet das Fenster
  `HilfeView` (Window-Szene `hilfe`, Ansichten/HilfeView.swift) mit kurzen Tipps je Thema. **Bei neuen Funktionen oder geänderten
  Abläufen die Tipps dort mitpflegen.**

## Autostart und Rückweg (v3.2, vorbereitet 25.11.2026)

Timo fragte, warum ⌘Q auch die Menüleiste beendet, und welcher Update-Weg (Finanzmappe oder Papierkram-Butler) klüger ist.
Entschieden: **⌘Q bleibt echtes Beenden.** Dazu `Dienste/Autostart.swift`:
- **Beim Anmelden starten** (`SMAppService.mainApp`), gekoppelt an den Menüleisten-Schalter, **kein eigener Schalter**. Eingetragen
  wird nur einmal (`UserDefaults` `autostartEingerichtet`), damit es nach dem Herausnehmen in Systemeinstellungen → Anmeldeobjekte
  nicht wiederkommt. Beim Anmelden (`Autostart.gestartetBeimAnmelden`, Apple-Event `keyAELaunchedAsLogInItem`) startet die App
  ohne Fenster.
- **Dock-Symbol nur mit offenem Fenster** (`DockSymbol`, Beobachter in `AppDelegate`): Fenster zu → `.accessory`, Fenster auf → `.regular`.
  Das Menüleisten-Fenster zählt nicht (NSPanel). Dort gibt es deshalb einen Beenden-Knopf (⏻, ⌘Q).
- **Vorherige Version aufheben**: Das Update packt die alte App als Zip nach
  `~/Library/Application Support/Finanzmappe/Vorherige Version <Version>.zip`; Einstellungen → Updates → „Zurück zu Version …“
  (`Updater.vorherigeWiederherstellen`, packt aus und tauscht). **Nie wieder als `.app` ablegen** (Timo, 30.11.2026: tauchte
  als zweite Finanzmappe in Launchpad/Spotlight auf). Der Umzug einer alten `Vorherige Version.app` (bis 3.2.4)
  ist seit v4.1 entfernt (längst erledigt). Der Papierkram-Butler ist seit 30.11.2026 archiviert. Achtung: Eine ältere Version kennt neuere Datenfelder nicht und lässt sie beim Speichern weg –
  darum Datenformat-Erweiterungen weiter klein halten (tägliche Sicherungen gibt es).
- **Restlos deinstallieren** (Standard für Timos Apps, Skill `mac-app-standard`): Einstellungen ganz unten
  „Finanzmappe restlos deinstallieren …“ (`Dienste/Deinstallation.swift`) bzw. `scripts/Finanzmappe deinstallieren.command`.
  Entfernt App, Application Support (Schlüssel, Vorversion), UserDefaults, Caches, Autostart, Mitteilungen, `tccutil`-Freigaben.
  Finanzdaten + Sicherungen bleiben, außer „Deinstallieren und Finanzdaten löschen“ (nur eigene Datei/Sicherungen, Ordner nur wenn leer).
  **Neue Speicherorte, Freigaben oder Schlüsselbund-Einträge dort und im Skript mitpflegen.** `NachDemBeenden` führt die
  Skripte für Update, Zurückholen und Deinstallieren nach dem Beenden aus.
- **Tagesaktuell** (Fehler vom 26.11.2026: Fenster tagelang offen, Menüleiste zeigte „•“, „Gerade wichtig“ war leer, erst ⌘Q half):
  Ansichten rechneten nur bei Datenänderungen neu, nur das Menüleisten-Symbol hörte auf den Tageswechsel. Jetzt `Store.tagesStand`
  + `tagPruefen()`, ausgelöst vom Store selbst (`tagesBeobachtungStarten`, Dienste/Tageswechsel.swift: Tageswechsel, Aufwachen,
  Uhr umgestellt, App aktiviert) plus alle 5 Minuten in `monatePruefen`. **Am Menüleisten-Symbol (`MenuBarExtra`-Etikett) keine
  eigenen Modifier**. In 3.2.0/3.2.1 war das Symbol (Text mit eingebettetem Symbol) unsichtbar, aber klickbar; seit 3.2.2 malt
  `MenueleistenBild` Symbol + Betrag als Vorlagen-Bild (`ImageRenderer`, `isTemplate`), das macOS selbst einfärbt. Seiten in `RootView.inhalt` und das Menüleisten-Fenster
  hängen an `.id(store.tagesStand)`, `Store.gemerkt` liest den Tagesstand mit. **Neue Ansichten, die von „heute“ abhängen, dort einhängen.**
- **Menüleiste zeigt, was bis zum Gehalt noch abgeht** (Timo, 27.11.2026, statt des freien Betrags, der sich nie bewegte):
  `AppDaten.nochBisGehalt` (Model/RestVorGehalt.swift) = Abbuchungen mit festem Tag von heute bis einschließlich zum nächsten
  Gehaltstag (Kontoführung am Monatsletzten zählt mit; kommt das Gehalt heute, bis zum übernächsten; ohne Gehalt bis Monatsende), Rücklagenkonto-Regeln wie `girokontoAbbuchungen`,
  laut Auszug Abgebuchtes fällt heraus. Anzeige **nur die Zahl, ohne „noch“ und ohne Minus** (Timo); bei 0 nur das Symbol.
  Das Symbol zeigt die Lage (`GeradeWichtig.menueleistenLage`, **nur vier Symbole, kein „•“ mehr**, Timo wollte Symbole statt Wörter):
  Balken = ruhig (gemalt wie im App-Symbol, `AppBalken` – `chart.bar.fill` sah aus wie Mobilfunk-Empfang), Glühbirne = sonstiger Hinweis, `checklist` = Abschluss steht an, Warndreieck = Engpass/Rücklagen-Lücke.
  Das Menüleisten-Fenster sagt dasselbe als „Bis zum Gehalt am … gehen noch … ab“.
Der Update-Weg selbst (CI-Release + Lese-Schlüssel als Datei, nicht im Schlüsselbund wegen Ad-hoc-Signatur) ist laut Timo
**Standard für alle seine Projekte**; der Butler wird in seinem eigenen Chat darauf umgebaut.
GitHub-Actions-Kontingent (private Repos, Mac-Rechner zählen ein Vielfaches) war im November aufgebraucht: **Änderungen pro Runde in
einem Push auf main bündeln.**

## Neues Design (v4.0, 15.12.2026)

Timo wollte die App „marktfähig“: einfacher, moderner, „Apple modern“, mit einem **Begleiter** für Hinweise. Mehrere
Vorschauen (Claude-Artefakt „Finanzmappe – neues Design mit Begleiter“), dann freie Hand und OK für 4.0.
**Symbole bleiben die Systemsymbole wie bisher** (Timo), geändert wurden Farben, Aufbau und Navigation – keine Funktionen.
- **Farben aus dem App-Symbol**: Graphit (`0x121315`) + Limette (`0xD6FF4D`, mittlerer Balken). `Theme.akzent` = Limette als
  Fläche mit `aufAkzent` (Graphit) als Schrift; `akzentText` = Olivgrün `0x4A6400` im Hellen, Limette im Dunkeln;
  `Theme.ring` für Zielringe; `Theme.hero*` = feste Graphit-Farben der großen Karte (immer dunkel, nicht per
  `colorScheme`). Limette nur für Gutes/Aktives. Kein Systemakzent mehr (Abkehr von v3.0), kein `.tint` an Fenstern.
- **Drei Reiter** `Heute · Plan · Ziele` (⌘1–⌘3, `Bereich.reiter`, `BereichsReiter` = eigene Kapseln mit gleitender
  Limetten-Markierung). `Bereich.kalender`/`.verlauf` bleiben als Ziele für Hinweise: `.kalender` → Heute,
  `.verlauf` → Heute + Blatt `VerlaufBlatt` (Notification `.zeigeVerlauf`). „Plan“ = Posten-Liste.
- **Fensterleiste**: rechts `EintragFeld` (Schnelleingabe, ⌘K, `.eintragFokus`; Tooltip zeigt, was erkannt wurde) + „+“.
  Die KI-Fragen („Frag die Finanzmappe“ mit Apples On-Device-Modell) sind **noch nicht gebaut** – nur besprochen.
- **Heute** (`UebersichtView`): `MonatsPille` „‹ Nov · Dezember · Jan ›“ + Knopf Verlauf oben rechts. Laufender Monat:
  `HeuteHero` (Begleiter-Satz aus `GeradeWichtig.menueleistenLage` – Gefahr → Hinweis, Abschluss → Abschluss, sonst
  „Alles im Lot bis zum Gehalt am …“ – plus `Zeitstrahl` bis zum Gehalt aus `NochBisGehalt.punkte`, Punkte anklickbar),
  `FuerDichKarte` (alle Hinweise untereinander, kein Blättern, max. 4 + „weitere“, darunter `AusblickZeilen`),
  dann `MonatsKarte` (drei Balken Fest/Frei/Sparen wie das Symbol), `NaechsteKarte`, `ZieleKurzKarte`, darunter
  `FaelligkeitenInhalt` (früher Reiter Fälligkeiten). Vergangene Monate: `AbschlussKarte` + Fälligkeiten, künftige nur Fälligkeiten.

## Einfacher bedienen (v4.1, 15.12.2026)

Timo fragte, ob es simpler geht, und wählte vier Vorschläge (Alltagswörter statt „Posten“/„Puffer“ ausdrücklich nicht):
- **Ziel-Editor mit einer Frage** „Wie soll das Ziel voll werden?“ (`ZielEditor.Weg`, Radio-Gruppe): feste Sparrate / bis zu einem
  Termin, App rechnet / bis zu einem Termin, wenn etwas übrig bleibt (`freiwillig`) / mit dem, was übrig bleibt (Wunsch, beim
  Notgroschen: zuerst aufgefüllt). Gespeichert wird wie vorher (`bis`, `freiwillig`, `postenID`, `monatlich`), kein neues Feld.
  Notgroschen (automatisch) hat keinen Termin.
- **„Heute“ kürzer**: `Jahresvorschau` steht unter Plan → Ausgaben. Der Kalender war in 4.1.0 eingeklappt; Timo wollte ihn
  wieder dauerhaft sehen (4.1.1) – nicht wieder einklappen.
- **Monatsabschluss in drei Schritten** (`MonatsabschlussBlatt.schritt`, `SchrittLeiste` anklickbar): 1 Kontoauszug (optional,
  nach dem Einlesen geht es selbst weiter), 2 Girokonto + Rücklagenkonto, 3 Verteilung bzw. Zusammenfassung + Notiz → Abschließen.
  Rechnung unverändert (`AbschlussRechnung`). Das Menüleisten-Fenster behält seinen Kurz-Abschluss.
- **Posten-Editor**: Mindestlaufzeit und Schlussrate nur bei Ausgaben, Schalter „In Berechnung einbeziehen“ ersetzt durch
  „Pausieren“/„Wieder einschalten“ unten beim Löschen (`Posten.aktiv` wie bisher).
- Fensterleiste: Reiter-Pille **ohne `matchedGeometryEffect`** (saß in der Fensterleiste versetzt), feste Höhe 24, je Reiter
  eigene Kapsel. `EintragFeld` ist ein `.plain`-Feld mit Symbol und Innenabstand (mit `.roundedBorder` klebte der Platzhalter
  in der Glas-Kapsel am Rand), vor macOS 26 mit eigener Fläche. Menüleisten-Fenster im neuen Stil
  (Graphit-Kopf mit der Zahl aus der Menüleiste, `Logo`, Limetten-Knöpfe). `LimettenKnopf` zeigt `.disabled` blass.
- Nach Timos Screenshot (4.1.3): `HeuteHero` mit Limetten-Schimmer + Limetten-Rand (im Dunkelmodus sah sie aus wie jede Karte),
  ohne Trennlinie/Summenzeile unten (Summe steht im Satz; Tagesdetail nur bei gewähltem Punkt), Zeitstrahl 64 hoch.
  Die drei Karten stehen in einem `HStack` mit `.fixedSize(vertical)` und `Karte(volleHoehe:)` – gleich hoch.
  „Dein Monat“: Balken über ihren Beträgen + Grundlinie. Links in Limette/Olive, nie Systemblau (`.link` färbt blau).
- Aufgeräumt: ungenutzte `FlussBalken`, `MonatsUmschalter`, `MonatsStand`, `stehtEtwasAn`, `heroVerlauf`, nur in Tests genutzte
  Helfer, alte Umzüge (Version 1, `Vorherige Version.app`). Texte „Übersicht/Gerade wichtig“ → „Heute/Für dich“ (intern heißt
  die Logik weiter `GeradeWichtig`).

## Alles im neuen Design (4.1.4, 15.12.2026)

Timo: „Die Popups sehen immer noch so alt aus.“ Darum gibt es in `Design/Komponenten.swift` (Abschnitt „Blätter im neuen Design“):
- **`BlattRahmen`** für jedes Blatt (statt `NavigationStack` + `.toolbar`, dort war der Hauptknopf systemblau): Graphit-Kopf
  `BlattKopf` (Limetten-Symbol, Titel, Untertitel), Inhalt im App-Hintergrund, unten „Abbrechen“ (leise, Esc) und Hauptknopf in
  Limette (Enter), optional `links:` (z. B. „Zurück“ im Monatsabschluss). Umgestellt: Posten-Editor, Neuer Betrag ab …,
  Sparziel, Monatsabschluss, Monat im Verlauf, Abo-Check. **Neue Blätter genauso bauen.**
- `appFormular()` = Form ohne Systemgrau + Schalter in Olive/Limette (`LimettenSchalter`), auch in den Einstellungen.
- `PillenUmschalter` statt segmentiertem Picker (Plan: Einnahmen/Ausgaben/Sparen, Abo-Check: Behalten/Kündigen).
- `MarkenBadge` (Graphit + Limetten-Symbol) für Kennzahl-Kacheln, Ziele und Hilfe. **Kategorie-Symbole bleiben farbig**
  (`IconBadge`, Timo: Symbole wie bisher).
- Ziele: Prozent in `akzentText`, Balken in `Theme.ring` (wie die Ringe auf „Heute“). Verlauf-Diagramm: Einnahmen Olive/Limette,
  Ausgaben Text, Sparen gedämpft, Frei gestrichelt. Willkommen-Knopf und „installieren“ in den Einstellungen in Limette.
- **Fensterleiste (4.1.7, Timo: Radien falsch, Überschneidungen)**: Reiter, Eintragen-Feld und Update-Knopf ohne die gemeinsame
  Glas-Kapsel von macOS 26 (`ToolbarContent.ohneLeistenGlas()` → `sharedBackgroundVisibility(.hidden)`), jedes zeichnet seine
  Kapsel selbst (`View.leistenGlas()` = `glassEffect` in `Capsule`). Alle `Theme.leistenHoehe` (32) hoch; Reiter-Pillen und das „+“
  (jetzt rechts **im** `EintragFeld`) sitzen mit `Theme.leistenRand` (4) rundum = konzentrisch.
- Zeitstrahl: Am Punkt „heute“ und an der Gehalt-Pille steht kein zweites Datum (4.1.6: „16.“ mitten in „HEUTE“), Punkte
  näher als 30 pt daran ohne Datum. Die Linie endet so, dass die Pille rechts so weit übersteht wie der Lichthof links.
- Vom System gezeichnet und bewusst so gelassen: Rückfragen (`confirmationDialog`), Datei-Fenster, Mitteilungen, Rechtsklick-Menüs.

## Fehlerschutz (4.1.x, 17.12.2026)

Timo fragte, was für „alles automatisch + fehlerfrei“ fehlt, und gab vier Punkte frei:
- **Nicht lesbare Datei** (`Model/Laden.swift`, `DatenLader`, `Store.ladeFehler`): Früher startete die App dann still leer und
  der nächste Eintrag überschrieb die echte Datei. Jetzt: `LadeFehlerView` statt Inhalt (Arten `nochInICloud` – wartet und
  versucht es alle 3 s –, `unlesbar`, `fehlt` = Datei weg, aber Sicherungen da), Knöpfe „Sicherung laden“ (neueste lesbare mit
  Posten; die kaputte Datei wird zu `Finanzmappe-nicht-lesbar-<Zeit>.json` umbenannt), „Erneut versuchen“, Ordner zeigen.
  **Solange `ladeFehler` gesetzt ist, speichert `speichernLokal` nichts**, kein Umzug/Löschen, Mitteilungen bleiben stehen,
  Menüleiste zeigt das Warndreieck. `tagPruefen` (App aktiviert) versucht es selbst erneut. `Store(ordner:)` nur für Tests.
- **Sicherung vor riskanten Schritten**: `Store.sichern(anlass:)` jetzt auch vor Kontoauszug und „Zurück zu Version …“;
  davon bleiben die letzten 20 (`maxAnlassSicherungen`), die täglichen (30) getrennt.
- **Bankarbeitstage** (`Model/Bankarbeitstage.swift`): Wochenende, bundesweite Feiertage, 24./31.12. Das Gehalt kommt am
  Bankarbeitstag davor (`gehaltsEingang`, `gehaltAm`), Abbuchungen gehen am nächsten ab (`abbuchungsTage(fuer:)`). Gilt für
  `vorDemGehalt` und `nochBisGehalt` (Menüleiste, Zeitstrahl, Abschluss-Hinweis). **Fälligkeiten, Kalender, Girokonto-Vorschau
  und Mitteilungen zeigen weiter den eingetragenen Tag.** Der Erledigt-Schlüssel (`VorDemGehalt.schluessel`, `planTag`)
  bleibt am eingetragenen Gehaltstag, damit nichts doppelt verteilt wird.
- Tests dafür in `RobustheitTests` (Laden, nie überschreiben, Sicherungen, automatischer Abschluss, Schaltjahr, Bankarbeitstage).
Zurückgestellt (Timo): Kontostand aus MT940/CAMT-XML lesen (Sparkasse bietet beides), neue CSV in Downloads erkennen,
Updates still installieren. FinTS bleibt „erstmal nicht“.

## Ideen für später (mit Timo besprochen, noch nicht gebaut)

- **Budget-Töpfe**: frei verfügbares Geld auf variable Ausgaben (Lebensmittel, Tanken, Freizeit) verteilen.
- **Brutto-Netto-Rechner** („wie Bruno“): Lohnsteuer/Soli/KiSt nach amtlichem Programmablaufplan des BMF,
  Sozialabgaben (KV inkl. Zusatzbeitrag der eigenen Kasse, PV mit Kinderlosenzuschlag/Kinderabschlägen, RV, AV,
  Beitragsbemessungsgrenzen). Netto als Gehalt-Posten übernehmen, Gehaltserhöhung brutto im Szenario.
  Aktualität: Rechenweg ändert sich jährlich → jährliches App-Update; Idee: geplante Aufgabe im Dezember,
  die den neuen PAP einbaut und gegen BMF-Prüfwerte testet. Offen: Umfang (nur eigener Fall vs. alles inkl.
  Dienstwagen, Midijob, PKV, Freibeträge).
- **Vorschläge vom 29.10.2026 (Timo: „für später aufheben“)**, Claudes Empfehlung zuerst 1+2, dabei 3:
  1. ~~Laufzeiten~~, ~~Preisänderungen „gültig ab“~~ (= „Neuer Betrag ab …“), ~~Kündigungsfrist-Erinnerungen~~ (erledigt).
  2. ~~Rücklagen-Prüfung~~ (erledigt) – offen: weitere Konten (Depot, Bausparer) → Vermögenskurve.
  3. ~~Rückgängig + Tests~~ (erledigt).
  - Weitere: Ist-Beträge beim Monatsabschluss (Abweichungen), Jahresrückblick (+ PDF), ~~jährlicher Abo-Check~~ (erledigt),
    Suche ⌘F / Schnelleingabe aus Menüleiste, Touch-ID-Sperre + verschlüsselte Datei.
  - Abgeraten: CSV-Kontoauszug-Import (Datenflut), Schreibtisch-Widgets (bräuchte bezahlten Developer-Account).

- **Weitere Ideen vom 30.10.2026** (noch offen): ~~Rhythmus „alle 2 Jahre“~~ (erledigt), ~~Schnelleingabe in einer
  Zeile~~ (erledigt), saisonale Vorschläge
  („Weihnachtsgeschenke einplanen?“ → einmalige Ausgabe mit einem Klick). Timo wollte Screenshots schicken,
  damit Claude echte Stolperstellen in der Oberfläche findet.
- **Ideen vom 30.10.2026 „App nimmt Arbeit ab“** (Timo fand die Richtung gut, noch nicht beauftragt):
  1. ~~Kontoauszug reinziehen~~ (erledigt als CSV, v2.1.0).
  2. Kontostand vorschlagen statt eintippen (für Tagesgeld schon umgesetzt: „Erwartet laut Plan … Übernehmen“).
     Fürs Girokonto am 31.10.2026 von Timo abgelehnt (zu ungenau, da Alltagsausgaben unbekannt).
  3. Rechnung/Vertrag als PDF/Foto reinziehen → Posten-Vorschlag (Betrag, Datum, Anbieter).
  4. ~~Mitdenkende Vorschläge mit Ein-Klick-Annahme~~ (erledigt, siehe oben).
  5. Fälligkeiten im Apple-Kalender (Achtung: Kalender-Erlaubnis evtl. nach jedem Update neu wegen Ad-hoc-Signatur).
