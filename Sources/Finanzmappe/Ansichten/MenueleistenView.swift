import SwiftUI
import AppKit

/// Kleines Fenster, das sich über das Symbol in der Menüleiste öffnet.
struct MenueleistenView: View {
    @Environment(Store.self) private var store
    @Environment(\.openWindow) private var openWindow
    @AppStorage("ruecklagenkontoAn") private var ruecklagenkontoAn = true
    @AppStorage("ruecklagenkontoName") private var kontoName = "Tagesgeld"
    @AppStorage("girokontoPuffer") private var puffer = 0.0
    @AppStorage("restVorGehaltErledigt") private var restErledigt = ""
    /// Dieselben Hinweise wie „Gerade wichtig“ in der Übersicht.
    private var wichtig = GeradeWichtig()
    @State private var giroText = ""
    @State private var tagesgeldText = ""
    @State private var schnellText = ""
    @State private var angelegt: String?

    var body: some View {
        let k = store.kennzahlen
        let heute = Monate.heute()
        // Monatliche Abbuchungen laufen von selbst – einzeln gezeigt werden nur die seltenen (wie bei den Mitteilungen).
        let seltene = store.daten.posten.anstehendeJahreszahlungen()
        // Dieselbe Zahl wie in der Menüleiste.
        let noch = store.nochBisGehalt(mitRuecklagenkonto: ruecklagenkontoAn)
        let ziel = wichtig.abschlussZiel
        // Höchstens ein Punkt zum Erledigen: der Monatsabschluss, sonst der wichtigste Hinweis.
        let hinweis = ziel == nil ? wichtig.fuerMenueleiste(gehe: gehe).first : nil

        VStack(alignment: .leading, spacing: 14) {
            // Kopf wie auf „Heute“: Graphit-Karte, die Zahl aus der Menüleiste groß (seit v4.1).
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    Logo(groesse: 20)
                    Text("Finanzmappe · \(Monate.name(heute.monat))")
                        .font(.callout.weight(.semibold))
                        .foregroundStyle(Theme.heroGedaempft)
                    Spacer()
                    Text(Monate.resttage() == 1 ? "noch 1 Tag" : "noch \(Monate.resttage()) Tage")
                        .font(.subheadline)
                        .foregroundStyle(Theme.heroGedaempft)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(nochTitel(noch))
                        .font(.callout)
                        .foregroundStyle(Theme.heroGedaempft)
                    Text(noch.betrag >= 0.5 ? noch.betrag.euro : "Nichts mehr offen")
                        .font(.zahl(noch.betrag >= 0.5 ? 32 : 24))
                        .monospacedDigit()
                        .foregroundStyle(Theme.heroText)
                }
                .help("Alle geplanten Abbuchungen mit festem Tag bis zum nächsten Gehalt, die noch nicht abgebucht sind (dieselbe Zahl wie oben in der Menüleiste).")
                HStack(spacing: 6) {
                    Circle()
                        .fill(k.frei >= 0 ? Theme.akzent : Theme.fehler)
                        .frame(width: 7, height: 7)
                    Text("Frei im Monat \(k.frei.euro)")
                        .font(.callout)
                        .monospacedDigit()
                        .foregroundStyle(Theme.heroText)
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.hero, in: RoundedRectangle(cornerRadius: 16, style: .continuous))

            if let fehler = store.ladeFehler {
                // Datei nicht lesbar: nur darauf hinweisen, geklärt wird im Fenster.
                VStack(alignment: .leading, spacing: 8) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundStyle(Theme.ruecklagen)
                        Text(fehler.titel)
                            .font(.body.weight(.semibold))
                            .foregroundStyle(Theme.text)
                    }
                    Text("Bis das geklärt ist, speichert die App nichts.")
                        .font(.callout)
                        .foregroundStyle(Theme.gedaempft)
                    Button("Finanzmappe öffnen") { oeffnen() }
                        .buttonStyle(.limette)
                }
            } else if let ziel {
                abschlussBereich(ziel)
            } else if let hinweis {
                hinweisBereich(hinweis)
            }

            Divider()

            VStack(alignment: .leading, spacing: 9) {
                Text("SELTENE ZAHLUNGEN")
                    .font(.subheadline.weight(.semibold))
                    .tracking(0.6)
                    .foregroundStyle(Theme.leise)
                if seltene.isEmpty {
                    LeerHinweis(text: "Keine Jahres- oder Einmalzahlungen in den nächsten 12 Monaten.")
                }
                ForEach(Array(seltene.prefix(3))) { b in
                    // Ohne festen Tag zählt nur der Monat.
                    let bald = b.posten.tag != nil && tageBis(b.datum) <= 1
                    HStack(spacing: 10) {
                        Text(b.posten.tag == nil ? b.datum.formatted(.dateTime.month(.abbreviated).locale(Monate.deutsch)) : wann(b.datum))
                            .font(.callout.weight(bald ? .semibold : .regular))
                            .foregroundStyle(bald ? Theme.ruecklagen : Theme.gedaempft)
                            .frame(width: 58, alignment: .leading)
                        Text(b.posten.anzeigeName)
                            .font(.body)
                            .lineLimit(1)
                        Spacer()
                        Text(b.betrag.euro)
                            .font(.body.weight(.semibold))
                            .monospacedDigit()
                    }
                    .contentShape(Rectangle())
                    .onTapGesture {
                        oeffnen()
                        NotificationCenter.default.post(name: .bearbeitePosten, object: b.posten.id)
                    }
                }
            }

            // Steht ein Abschluss an, bekommt der den Cursor – sonst die Schnelleingabe.
            SchnelleingabeFeld(text: $schnellText, kompakt: true, autofokus: ziel == nil, fertig: { p in
                store.legeAn(p)
                angelegt = "„\(p.anzeigeName)“ angelegt"
            }, unvollstaendig: { p in
                oeffnen()
                NotificationCenter.default.post(name: .neuerPosten, object: p)
            })

            if let a = angelegt {
                HStack {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(Theme.akzentText)
                    Text(a)
                        .font(.callout)
                        .lineLimit(1)
                    Spacer()
                    Button("Rückgängig") {
                        store.rueckgaengig()
                        angelegt = nil
                    }
                    .buttonStyle(.plain)
                    .font(.callout.weight(.semibold))
                    .foregroundStyle(Theme.akzentText)
                }
                .task(id: a) {
                    try? await Task.sleep(for: .seconds(6))
                    if angelegt == a { angelegt = nil }
                }
            }

            HStack(spacing: 8) {
                Button {
                    oeffnen()
                } label: {
                    Text("App öffnen").frame(maxWidth: .infinity)
                }
                .buttonStyle(.limette)
                Button {
                    oeffnen()
                    NotificationCenter.default.post(name: .neuerPosten, object: nil)
                } label: {
                    Text("+ Posten").frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                // Ohne offenes Fenster gibt es kein App-Menü – hier lässt sich die App beenden.
                Button {
                    NSApp.terminate(nil)
                } label: {
                    Image(systemName: "power")
                }
                .buttonStyle(.bordered)
                .keyboardShortcut("q", modifiers: .command)
                .help("Finanzmappe beenden (⌘Q)")
            }
        }
        .padding(18)
        .frame(width: 340)
        .id(store.tagesStand)
    }

    private func nochTitel(_ n: NochBisGehalt) -> String {
        let bis = n.gehaltText.map { "Bis zum Gehalt am \($0)" } ?? "Bis Monatsende"
        return n.betrag >= 0.5 ? "\(bis) geht noch ab" : bis
    }

    // MARK: Wichtigster Hinweis

    private func hinweisBereich(_ h: Hinweis) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Image(systemName: h.symbol)
                    .foregroundStyle(h.farbe)
                Text(h.titel)
                    .font(.body.weight(.semibold))
                    .fixedSize(horizontal: false, vertical: true)
            }
            Text(h.text)
                .font(.callout)
                .foregroundStyle(Theme.gedaempft)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 12) {
                Button(action: h.aktion) {
                    Text(h.knopf).frame(maxWidth: .infinity)
                }
                .buttonStyle(.limette)
                if let neben = h.nebenKnopf, let nebenAktion = h.nebenAktion {
                    Button(neben, action: nebenAktion)
                        .buttonStyle(.plain)
                        .font(.callout)
                        .foregroundStyle(Theme.gedaempft)
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.flaeche, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Theme.rand, lineWidth: 0.5))
        .help(h.hilfe ?? h.titel)
    }

    /// Knöpfe, die nicht direkt etwas erledigen, führen ins Hauptfenster.
    private func gehe(_ ziel: HinweisZiel) {
        oeffnen()
        switch ziel {
        case .bereich(let b):
            NotificationCenter.default.post(name: .zeigeBereich, object: b)
        case .aboCheck:
            // Der Abo-Check steht in der Übersicht unter „Gerade wichtig“.
            NotificationCenter.default.post(name: .zeigeBereich, object: Bereich.uebersicht)
        case .posten(let id):
            NotificationCenter.default.post(name: .bearbeitePosten, object: id)
        case .postenListe(let art):
            UserDefaults.standard.set(art.rawValue, forKey: "postenReiter")
            NotificationCenter.default.post(name: .zeigeBereich, object: Bereich.posten)
        case .abschluss(let schluessel):
            NotificationCenter.default.post(name: .monatAbschliessen, object: schluessel)
        }
    }

    // MARK: Monatsabschluss in 20 Sekunden

    /// Wie im großen Abschluss-Blatt: der Stand von jetzt, die App rechnet aufs Monatsende um
    /// (liegt der Monat länger zurück, der Stand vom Monatsende).
    private func rechnung(_ e: MonatsEintrag) -> AbschlussRechnung {
        store.daten.abschlussRechnung(index: e.index, jetzt: Zahl.wert(giroText), auszug: nil, puffer: puffer,
                                      erledigt: restErledigt, mitRuecklagenkonto: ruecklagenkontoAn,
                                      heute: Monate.heute())
    }

    private func abschlussBereich(_ e: MonatsEintrag) -> some View {
        let r = rechnung(e)
        let stichtag = r.kannUmrechnen ? "Stand jetzt" : "Stand am \(Tage.text(Tage.monatsende(e.index)))"
        return VStack(alignment: .leading, spacing: 8) {
            Label("\(Monate.name(e.monat)) abschließen", systemImage: "checklist")
                .font(.body.weight(.semibold))
            feld("Girokonto", hinweis: stichtag, text: $giroText)
            if let m = r.monatsende {
                HStack(spacing: 6) {
                    Spacer().frame(width: 80)
                    Text("Am Monatsende ≈ \(m.euro)")
                        .monospacedDigit()
                        .foregroundStyle(Theme.gedaempft)
                }
                .font(.subheadline)
            }
            if ruecklagenkontoAn {
                // Am 1. kommt die Umbuchung dazu – darum beim Rücklagenkonto der Stand vom Monatsende.
                let ende = Tage.monatsende(e.index)
                feld(kontoName, hinweis: ende >= Tage.heute() ? "Stand jetzt" : "Stand am \(Tage.text(ende))", text: $tagesgeldText)
                // Plan-Wert nur anbieten, nicht vorausfüllen – sonst prüft der Rücklagen-Check sich selbst.
                if tagesgeldText.isEmpty, let erwartet = store.erwartetesTagesgeld(jahr: e.jahr, monat: e.monat) {
                    HStack(spacing: 6) {
                        Spacer().frame(width: 80)
                        Text("Erwartet \(erwartet.euro)")
                            .monospacedDigit()
                            .foregroundStyle(Theme.gedaempft)
                        Button("Übernehmen") { tagesgeldText = Zahl.text(erwartet) }
                            .buttonStyle(.plain)
                            .fontWeight(.semibold)
                            .foregroundStyle(Theme.akzentText)
                    }
                    .font(.subheadline)
                }
            }
            Button {
                abschliessen(e)
            } label: {
                Text("Abschließen").frame(maxWidth: .infinity)
            }
            .buttonStyle(.limette)
            .disabled(Zahl.wert(giroText) == nil && Zahl.wert(tagesgeldText) == nil)
        }
        .padding(14)
        .background(Theme.flaeche, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Theme.rand, lineWidth: 0.5))
        .task(id: e.id) {
            // Ein früher eingetragener Stand ist vom Monatsende – vorbelegt nur, wo auch danach gefragt wird.
            giroText = r.kannUmrechnen ? "" : (e.kontostand.map { Zahl.text($0) } ?? "")
            tagesgeldText = e.tagesgeld.map { Zahl.text($0) } ?? ""
        }
    }

    private func feld(_ titel: String, hinweis: String, text: Binding<String>) -> some View {
        HStack {
            Text(titel)
                .font(.callout)
                .foregroundStyle(Theme.gedaempft)
                .frame(width: 80, alignment: .leading)
            TextField(hinweis, text: text)
                .textFieldStyle(.roundedBorder)
                .font(.body)
                .onSubmit {
                    if let ziel = wichtig.abschlussZiel { abschliessen(ziel) }
                }
        }
    }

    private func abschliessen(_ e: MonatsEintrag) {
        let r = rechnung(e)
        let kontostand = r.kannUmrechnen ? r.monatsende : Zahl.wert(giroText)
        store.schliesseMonat(jahr: e.jahr, monat: e.monat,
                             kontostand: kontostand ?? e.kontostand,
                             tagesgeld: ruecklagenkontoAn ? (Zahl.wert(tagesgeldText) ?? e.tagesgeld) : e.tagesgeld,
                             notiz: e.notiz,
                             info: r.kannUmrechnen ? r.info(jetzt: Zahl.wert(giroText), mitUmbuchung: false, heute: Tage.heute())
                                                   : nil)
        giroText = ""
        tagesgeldText = ""
    }

    private func oeffnen() {
        openWindow(id: "haupt")
        NSApp.activate(ignoringOtherApps: true)
    }

    private func tageBis(_ datum: Date) -> Int {
        let start = Monate.kalender.startOfDay(for: Date())
        let ziel = Monate.kalender.startOfDay(for: datum)
        return Monate.kalender.dateComponents([.day], from: start, to: ziel).day ?? 0
    }

    private func wann(_ datum: Date) -> String {
        switch tageBis(datum) {
        case 0: return "heute"
        case 1: return "morgen"
        default: return datum.formatted(.dateTime.day().month(.abbreviated).locale(Monate.deutsch))
        }
    }
}

/// Symbol und „240 €“ in der Menüleiste (bewusst ohne Minus, Timo 27.11.2026): was bis zum nächsten Gehalt noch abgeht (wird mit jeder Abbuchung
/// kleiner, Alltagseinkäufe muss niemand eintragen). Ist bis dahin nichts mehr offen, nur das Symbol.
/// Das Symbol zeigt die Lage (`MenueleistenLage`): Warndreieck, Liste mit Haken für den Abschluss,
/// Glühbirne für einen anderen Hinweis im Fenster, sonst die Balken.
struct MenueleistenSymbol: View {
    @Environment(Store.self) private var store
    @AppStorage("ruecklagenkontoAn") private var ruecklagenkontoAn = true
    private var wichtig = GeradeWichtig()

    var body: some View {
        let lage = wichtig.menueleistenLage
        let noch = store.nochBisGehalt(mitRuecklagenkonto: ruecklagenkontoAn).betrag
        // Gleicher Tagesstand wie das Hauptfenster (`Store.tagesStand`), damit Symbol und „Gerade wichtig“ zusammenpassen.
        // Als fertiges Vorlagen-Bild: Text mit eingebettetem Symbol blieb in 3.2.0/3.2.1 unsichtbar (nur klickbar).
        Image(nsImage: MenueleistenBild.bild(symbol: lage.symbol, text: noch >= 0.5 ? noch.euroGerundet : nil))
            .id(store.tagesStand)
    }
}

/// Malt Symbol und Betrag für die Menüleiste als Vorlagen-Bild (`isTemplate`): macOS färbt es dann selbst
/// passend zur Menüleiste ein (hell/dunkel, ausgegraut) – der verlässlichste Weg für ein Menüleisten-Etikett.
@MainActor
enum MenueleistenBild {
    static func bild(symbol: String, text: String?) -> NSImage {
        // Schwarz ist hier nur die Maske für das Vorlagen-Bild, keine sichtbare Farbe (darum nicht über `Theme`).
        let inhalt = HStack(spacing: 4) {
            if symbol == MenueleistenLage.normal.symbol {
                AppBalken(hoehe: 15)
            } else {
                Image(systemName: symbol)
            }
            if let text {
                Text(text).monospacedDigit()
            }
        }
        .font(.system(size: 13))
        .foregroundStyle(Color.black)
        .fixedSize()
        .padding(.vertical, 1)

        let maler = ImageRenderer(content: inhalt)
        maler.scale = NSScreen.main?.backingScaleFactor ?? 2
        let bild = maler.nsImage
            ?? NSImage(systemSymbolName: symbol, accessibilityDescription: "Finanzmappe")
            ?? NSImage(size: NSSize(width: 16, height: 16))
        bild.isTemplate = true
        bild.accessibilityDescription = text.map { "Finanzmappe, \($0)" } ?? "Finanzmappe"
        return bild
    }
}

/// Die drei Balken aus dem App-Symbol (Resources/AppIcon.icon: Breite 178, Abstand 54, Höhen 306 / 582 / 426 bei 1024 px),
/// abgerundet wie dort – statt `chart.bar.fill`, das in der Menüleiste wie der Mobilfunk-Empfang aussah (Timo, 27.11.2026).
struct AppBalken: View {
    /// Höhe des mittleren (höchsten) Balkens.
    var hoehe: CGFloat

    var body: some View {
        let f = hoehe / 582
        HStack(alignment: .bottom, spacing: 54 * f) {
            ForEach([306.0, 582.0, 426.0], id: \.self) { h in
                Capsule().frame(width: 178 * f, height: h * f)
            }
        }
        .frame(height: hoehe, alignment: .bottom)
    }
}
