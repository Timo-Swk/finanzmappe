import SwiftUI
import Charts

/// „Heute“ (früher Übersicht, seit v4.0 mit Fälligkeiten und Monatswechsel):
/// oben die Graphit-Karte mit dem Begleiter und dem Zeitstrahl bis zum Gehalt, darunter „Für dich“,
/// drei ruhige Karten (Monat, Als Nächstes, Ziele) und die Fälligkeiten. Mit ‹ › geht es in andere Monate.
struct UebersichtView: View {
    @Environment(Store.self) private var store
    @State private var versatz = 0
    @State private var verlaufZeigen = false

    var body: some View {
        let ym = Monate.verschoben(um: versatz)
        Seite(kopf: kopf, titel: versatz == 0 ? Monate.begruessung() : Monate.titel(jahr: ym.jahr, monat: ym.monat)) {
            HStack(spacing: 10) {
                Button {
                    verlaufZeigen = true
                } label: {
                    Label("Verlauf", systemImage: "chart.xyaxis.line")
                }
                .help("Deine Entwicklung: alle Monate mit Kontoständen")
                MonatsPille(versatz: $versatz)
            }
        } inhalt: {
            if versatz == 0 {
                HeuteHero()
                FuerDichKarte()
                // Nebeneinander und gleich hoch (das Fenster ist mindestens 1020 pt breit, drei Karten passen immer).
                HStack(alignment: .top, spacing: 16) {
                    MonatsKarte()
                    NaechsteKarte()
                    ZieleKurzKarte()
                }
                .fixedSize(horizontal: false, vertical: true)
            } else if versatz < 0 {
                AbschlussKarte(jahr: ym.jahr, monat: ym.monat)
            }
            FaelligkeitenInhalt(versatz: versatz)
                .padding(.top, versatz == 0 ? 10 : 0)
                .id(Seite<EmptyView, EmptyView>.faelligkeitenID)
        }
        .sheet(isPresented: $verlaufZeigen) {
            VerlaufBlatt()
        }
        .onReceive(NotificationCenter.default.publisher(for: .zeigeVerlauf)) { _ in
            verlaufZeigen = true
        }
    }

    private var kopf: String {
        if versatz == 0 {
            return Date().formatted(.dateTime.weekday(.wide).day().month(.wide).locale(Monate.deutsch))
        }
        return versatz < 0 ? "Rückblick" : "Vorschau"
    }
}

/// Wechselt im Hauptfenster den Bereich. Bewusst über die Notification statt über eine Bindung: So hängt die Übersicht
/// nicht an der Reiter-Auswahl und muss beim Reiterwechsel nicht neu rechnen (sonst ruckelt die Reiter-Animation).
private func zeigeBereich(_ b: Bereich) {
    NotificationCenter.default.post(name: .zeigeBereich, object: b)
}

/// Führt einen Hinweis-Knopf aus, der nicht selbst etwas erledigt.
private func gehe(_ ziel: HinweisZiel, aboCheck: () -> Void) {
    switch ziel {
    case .bereich(let b):
        zeigeBereich(b)
    case .posten(let id):
        NotificationCenter.default.post(name: .bearbeitePosten, object: id)
    case .postenListe(let art):
        UserDefaults.standard.set(art.rawValue, forKey: "postenReiter")
        zeigeBereich(.posten)
    case .abschluss(let schluessel):
        NotificationCenter.default.post(name: .monatAbschliessen, object: schluessel)
    case .aboCheck:
        aboCheck()
    }
}

// MARK: - Begleiter + Zeitstrahl

/// Die große Karte oben: in einem Satz, wie es steht, darunter der Zeitstrahl bis zum Gehalt mit den Abbuchungen.
/// Immer Graphit (wie das App-Symbol), darum mit festen Farben statt Hell/Dunkel.
private struct HeuteHero: View {
    @Environment(Store.self) private var store
    @AppStorage("ruecklagenkontoAn") private var ruecklagenkontoAn = true
    private var wichtig = GeradeWichtig()
    @State private var gewaehlt: String?

    init() {}

    var body: some View {
        let noch = store.nochBisGehalt(mitRuecklagenkonto: ruecklagenkontoAn)
        let satz = begleiterSatz(noch)
        VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .top, spacing: 14) {
                BegleiterSymbol(lage: satz.lage)
                VStack(alignment: .leading, spacing: 4) {
                    Text(satz.titel)
                        .font(.system(size: 24, weight: .semibold))
                        .foregroundStyle(Theme.heroText)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(satz.text)
                        .font(.body)
                        .foregroundStyle(Theme.heroGedaempft)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            Zeitstrahl(noch: noch, gewaehlt: $gewaehlt)
                .padding(.horizontal, 34)
            // Nur wenn ein Punkt gewählt ist: was an dem Tag abgeht (die Summe steht schon oben im Satz).
            if let detail = detailText(noch) {
                Text(detail)
                    .font(.callout)
                    .foregroundStyle(Theme.heroText)
                    .lineLimit(1)
                    .transition(.opacity)
            }
        }
        .padding(.horizontal, 28)
        .padding(.top, 26)
        .padding(.bottom, 22)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            // Graphit mit einem leichten Limetten-Schimmer oben links – hebt die Karte auch im Dunkelmodus ab.
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(Theme.hero)
                .overlay(
                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                        .fill(RadialGradient(colors: [Theme.akzent.opacity(0.16), .clear],
                                             center: .topLeading, startRadius: 0, endRadius: 520))
                )
        }
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(Theme.akzent.opacity(0.22), lineWidth: 1))
        .shadow(color: .black.opacity(0.14), radius: 18, y: 8)
    }

    private func detailText(_ noch: NochBisGehalt) -> String? {
        guard let id = gewaehlt, let p = noch.punkte.first(where: { $0.id == id }) else { return nil }
        let t = Monate.ausIndex(p.index)
        return "\(p.tag). \(Monate.name(t.monat)) · \(p.namen.joined(separator: ", ")) · \(p.betrag.euro)"
    }

    /// Was der Begleiter oben sagt: bei Gefahr fürs Geld der wichtigste Hinweis, beim anstehenden Abschluss
    /// der Abschluss, sonst „Alles im Lot“.
    private func begleiterSatz(_ noch: NochBisGehalt) -> (titel: String, text: String, lage: MenueleistenLage) {
        let lage = wichtig.menueleistenLage
        let hinweise = wichtig.hinweise(gehe: { _ in })
        switch lage {
        case .achtung:
            if let h = hinweise.first(where: { $0.id == "engpass" || $0.id == "ruecklagen-luecke" || $0.id.hasPrefix("vorschlag-ruecklage-") }) {
                return (h.titel, h.text, lage)
            }
        case .abschluss:
            if let h = hinweise.first(where: { $0.id == "abschluss" || $0.id == "rest-vor-gehalt" }) {
                return (h.titel, h.text, lage)
            }
            return ("Zeit für den Monatsabschluss", "Trag kurz den Kontostand ein, den Rest erledigt die App.", lage)
        default:
            break
        }
        let bis = noch.gehaltText.map { "bis zum Gehalt am \($0)" } ?? "bis zum Monatsende"
        let abgang = noch.betrag >= 0.01 ? "Bis dahin gehen noch \(noch.betrag.euro) ab." : "Bis dahin geht nichts mehr ab."
        let offen = hinweise.filter { !$0.einrichtung }.count
        let rest = offen == 0 ? " Du musst nichts tun."
            : (offen == 1 ? " Eine Sache kannst du unten erledigen." : " \(offen) Sachen kannst du unten erledigen.")
        return ("Alles im Lot \(bis).", abgang + rest, lage)
    }
}

/// Kleines Symbol des Begleiters: die drei Balken aus dem App-Symbol, bei Gefahr ein Warndreieck.
private struct BegleiterSymbol: View {
    let lage: MenueleistenLage

    var body: some View {
        RoundedRectangle(cornerRadius: 11, style: .continuous)
            .fill(Color.white.opacity(0.07))
            .frame(width: 40, height: 40)
            .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).strokeBorder(Color.white.opacity(0.1), lineWidth: 1))
            .overlay {
                switch lage {
                case .achtung:
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(Theme.ruecklagen)
                case .abschluss:
                    Image(systemName: "checklist")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(Theme.akzent)
                default:
                    HStack(alignment: .bottom, spacing: 3.5) {
                        Capsule().fill(Color.white).frame(width: 5, height: 9)
                        Capsule().fill(Theme.akzent).frame(width: 5, height: 17)
                        Capsule().fill(Color.white).frame(width: 5, height: 12)
                    }
                    .frame(maxHeight: .infinity, alignment: .bottom)
                    .padding(.bottom, 10)
                }
            }
    }
}

/// Zeitstrahl von heute bis zum Gehalt: ein Punkt je Tag mit Abbuchungen, anklickbar.
private struct Zeitstrahl: View {
    let noch: NochBisGehalt
    @Binding var gewaehlt: String?

    let hoehe: CGFloat = 64
    /// Höhe der Linie (Mitte der Punkte).
    let linie: CGFloat = 30
    /// Halbe Breite des Lichthofs um „heute“ – so weit ragt der Anfang links über die Linie hinaus.
    let hofRadius: CGFloat = 14
    /// Näher als das an „Heute“ oder am Ende steht kein eigenes Datum über dem Punkt (es überdeckte die Beschriftung dort).
    let datumAbstand: CGFloat = 30

    var body: some View {
        let h = Monate.heute()
        let start = Tage.nummer(h.jahr, h.monat, h.tag)
        let endeT = Monate.ausIndex(noch.bisIndex)
        let ende = max(Tage.nummer(endeT.jahr, endeT.monat, noch.bisTag), start + 1)
        let endText = noch.gehaltTag == nil ? "Monatsende" : "Gehalt"
        // Ungefähre halbe Breite der End-Pille: Sie ragt rechts genauso weit über wie der Lichthof links.
        let pilleHalb: CGFloat = noch.gehaltTag == nil ? 43 : 28
        GeometryReader { geo in
            let breite = geo.size.width
            let endeX = breite + hofRadius - pilleHalb
            let lage: (AbbuchungsPunkt) -> CGFloat = { p in
                let t = Monate.ausIndex(p.index)
                let n = Tage.nummer(t.jahr, t.monat, p.tag)
                let anteil = Double(n - start) / Double(ende - start)
                return endeX * CGFloat(min(max(anteil, 0), 1))
            }
            let xs = noch.punkte.map(lage)
            ZStack(alignment: .topLeading) {
                Capsule()
                    .fill(Theme.heroSpur)
                    .frame(width: endeX, height: 6)
                    .offset(y: linie - 3)
                // Heute – Beschriftung auf derselben Höhe wie die Daten der Punkte (je 13 hoch, Punktmitte = `linie`).
                VStack(spacing: linie - 13 - 8) {
                    Text("HEUTE")
                        .font(.caption2.weight(.bold))
                        .tracking(0.8)
                        .foregroundStyle(Theme.akzent)
                        .frame(height: 13)
                    Circle()
                        .fill(Theme.akzent)
                        .frame(width: 16, height: 16)
                        .background(Circle().fill(Theme.akzent.opacity(0.25)).frame(width: 2 * hofRadius, height: 2 * hofRadius))
                }
                .frame(width: 70)
                .offset(x: -35)
                // Ende: Gehalt bzw. Monatsende
                VStack(spacing: linie - 13 - 12) {
                    Text("\(noch.bisTag).")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(Theme.heroGedaempft)
                        .frame(height: 13)
                    Text(endText)
                        .font(.caption.weight(.bold))
                        .foregroundStyle(Theme.hero)
                        .padding(.horizontal, 10)
                        .frame(height: 24)
                        .background(Theme.heroText, in: Capsule())
                        .fixedSize()
                }
                .frame(width: 110)
                .offset(x: endeX - 55)
                ForEach(Array(noch.punkte.enumerated()), id: \.element.id) { i, p in
                    let x = xs[i]
                    let heute = x < 1
                    let amEnde = x > endeX - 1
                    // Betrag nur zeigen, wenn genug Platz zu den Nachbarn ist (sonst beim Klick unten).
                    // Unter „heute“ und der End-Pille steht nichts anderes, dort zählt nur die andere Seite.
                    let links: CGFloat = heute ? .infinity : (i == 0 ? x : x - xs[i - 1])
                    let rechts: CGFloat = amEnde ? .infinity : (i == xs.count - 1 ? endeX - x : xs[i + 1] - x)
                    let platz: Bool = links >= 58 && rechts >= 58
                    let art: PunktKnopf.Art = heute ? .heute : amEnde ? .ende
                        : (x < datumAbstand || x > endeX - datumAbstand) ? .ohneDatum : .normal
                    PunktKnopf(punkt: p, art: art, zeigeBetrag: platz, gewaehlt: gewaehlt == p.id, linie: linie) {
                        withAnimation(.spring(duration: 0.25)) { gewaehlt = gewaehlt == p.id ? nil : p.id }
                    }
                    .offset(x: x - 32)
                }
            }
        }
        .frame(height: hoehe)
    }
}

private struct PunktKnopf: View {
    /// `heute`/`ende`: Dort stehen schon „HEUTE“ bzw. die Gehalt-Pille mit Datum – kein zweites Datum darüber
    /// (Timo, 4.1.6: „16.“ stand mitten im Wort „HEUTE“). `ohneDatum`: zu nah daran, nur der Punkt.
    enum Art { case normal, ohneDatum, heute, ende }

    let punkt: AbbuchungsPunkt
    let art: Art
    let zeigeBetrag: Bool
    let gewaehlt: Bool
    let linie: CGFloat
    let aktion: () -> Void

    var body: some View {
        let groesse: CGFloat = gewaehlt ? 20 : (art == .heute ? 16 : 15)
        Button(action: aktion) {
            VStack(spacing: 0) {
                Text("\(punkt.tag).")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(Theme.heroGedaempft)
                    .frame(height: 13)
                    .opacity(art == .normal ? 1 : 0)
                kreis
                    .frame(width: groesse, height: groesse)
                    .frame(height: 2 * (linie - 13))
                Text("−\(punkt.betrag.euroGerundet)")
                    .font(.caption.weight(.medium))
                    .monospacedDigit()
                    .foregroundStyle(Theme.heroText.opacity(0.85))
                    .opacity(zeigeBetrag || gewaehlt ? 1 : 0)
            }
            .frame(width: 64)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("\(punkt.namen.joined(separator: ", ")): \(punkt.betrag.euro)")
    }

    @ViewBuilder private var kreis: some View {
        switch art {
        case .heute where !gewaehlt:
            // Verschmilzt mit dem Heute-Punkt darunter.
            Circle().fill(Theme.akzent)
        case .ende:
            // Die Gehalt-Pille ist der Punkt; klickbar bleibt er trotzdem (gewählt zeigt der Betrag darunter).
            Color.clear
        default:
            Circle()
                .fill(gewaehlt ? Theme.akzent : Theme.hero)
                .overlay(Circle().strokeBorder(Theme.heroText, lineWidth: 3))
        }
    }
}

// MARK: - Für dich

/// Was der Begleiter zu tun vorschlägt – alles sichtbar untereinander, jeweils mit einem Knopf.
/// Darunter ruhige Ausblick-Zeilen (Rücklagen, „Bald mehr frei“, größte Jahreszahlung).
private struct FuerDichKarte: View {
    private var wichtig = GeradeWichtig()
    @State private var alleZeigen = false
    @State private var zeigeAboCheck = false

    init() {}

    var body: some View {
        let liste = wichtig.hinweise(gehe: { ziel in gehe(ziel) { zeigeAboCheck = true } })
        let sichtbar = alleZeigen ? liste : Array(liste.prefix(4))
        Karte(polsterung: 22) {
            HStack(alignment: .firstTextBaseline) {
                Text(kopf(liste.count))
                    .font(.title3.weight(.semibold))
                Spacer()
                if liste.count > 4 {
                    Button(alleZeigen ? "Weniger zeigen" : "+\(liste.count - 4) weitere") {
                        withAnimation(.easeOut(duration: 0.2)) { alleZeigen.toggle() }
                    }
                    .buttonStyle(.plain)
                    .font(.callout)
                    .foregroundStyle(Theme.gedaempft)
                } else {
                    Text("Dein Begleiter meldet sich nur, wenn es zählt")
                        .font(.callout)
                        .foregroundStyle(Theme.leise)
                }
            }
            if liste.isEmpty {
                HStack(spacing: 12) {
                    Image(systemName: "checkmark")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(Theme.aufAkzent)
                        .frame(width: 32, height: 32)
                        .background(Theme.akzent, in: Circle())
                    Text("Nichts zu tun. Alles läuft von selbst.")
                        .foregroundStyle(Theme.gedaempft)
                }
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(sichtbar.enumerated()), id: \.element.id) { i, h in
                        if i > 0 {
                            Divider()
                                .padding(.leading, 48)
                        }
                        zeile(h)
                    }
                }
            }
            AusblickZeilen()
        }
        .sheet(isPresented: $zeigeAboCheck) {
            AboCheckBlatt()
        }
    }

    private func kopf(_ anzahl: Int) -> String {
        switch anzahl {
        case 0: return "Für dich"
        case 1: return "Eine Sache für dich"
        case 2: return "Zwei Sachen für dich"
        case 3: return "Drei Sachen für dich"
        default: return "\(anzahl) Sachen für dich"
        }
    }

    private func zeile(_ h: Hinweis) -> some View {
        HStack(spacing: 14) {
            IconBadge(symbol: h.symbol, farbe: h.farbe, groesse: 34)
            VStack(alignment: .leading, spacing: 2) {
                Text(h.titel)
                    .font(.body.weight(.semibold))
                Text(h.text)
                    .font(.callout)
                    .foregroundStyle(Theme.gedaempft)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 12)
            if let neben = h.nebenKnopf, let nebenAktion = h.nebenAktion {
                Button(neben, action: nebenAktion)
                    .buttonStyle(.plain)
                    .font(.callout)
                    .foregroundStyle(Theme.gedaempft)
            }
            Button(h.knopf, action: h.aktion)
                .buttonStyle(.limette)
                .help(h.hilfe ?? h.titel)
        }
        .padding(.vertical, 11)
    }
}

// MARK: - Dein Monat

/// Der Monat als drei Balken wie im App-Symbol: Fest (Fixkosten + Rücklagen), Frei (Limette), Sparen.
private struct MonatsKarte: View {
    @Environment(Store.self) private var store

    var body: some View {
        let k = store.kennzahlen
        let h = Monate.heute()
        let fest = k.fixkosten + k.ruecklagen
        let frei = k.frei
        let groesster = max(fest, max(frei, 0), k.sparen, 1)
        Karte(polsterung: 20, volleHoehe: true) {
            HStack(alignment: .firstTextBaseline) {
                Text("Dein \(Monate.name(h.monat))")
                    .font(.title3.weight(.semibold))
                Spacer()
                Text("\(k.einnahmen.euroGerundet) rein")
                    .font(.callout)
                    .monospacedDigit()
                    .foregroundStyle(Theme.gedaempft)
            }
            // Jeder Balken steht genau über seinem Betrag, darunter eine Grundlinie als Bezug.
            VStack(spacing: 0) {
                HStack(alignment: .bottom, spacing: 0) {
                    balken(fest / groesster, farbe: Theme.text.opacity(0.88))
                    balken(max(frei, 0) / groesster, farbe: Theme.akzent)
                    balken(k.sparen / groesster, farbe: Theme.text.opacity(0.88))
                }
                .frame(height: 120, alignment: .bottom)
                Rectangle()
                    .fill(Theme.rand)
                    .frame(height: 1)
            }
            HStack(spacing: 0) {
                wert(fest.euroGerundet, "Fest", farbe: Theme.text)
                wert(frei.euroGerundet, frei >= 0 ? "Frei" : "Fehlt", farbe: frei >= 0 ? Theme.akzentText : Theme.fehler)
                wert(k.sparen.euroGerundet, "Sparen", farbe: Theme.text)
            }
            if frei > 0 {
                let tage = Double(Monate.anzahlTage(jahr: h.jahr, monat: h.monat))
                Text("Frei heißt: nach Fixkosten, Rücklagen und Sparen. Etwa \((frei / tage).euro) pro Tag.")
                    .font(.footnote)
                    .foregroundStyle(Theme.leise)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .help("Was im Monat reinkommt, aufgeteilt: Fest = Fixkosten und Rücklagen, Frei = zum Ausgeben, Sparen = Sparposten.")
    }

    private func balken(_ anteil: Double, farbe: Color) -> some View {
        UnevenRoundedRectangle(topLeadingRadius: 10, bottomLeadingRadius: 0, bottomTrailingRadius: 0,
                               topTrailingRadius: 10, style: .continuous)
            .fill(farbe)
            .frame(width: 52, height: max(6, 120 * CGFloat(min(max(anteil, 0), 1))))
            .frame(maxWidth: .infinity)
    }

    private func wert(_ betrag: String, _ titel: String, farbe: Color) -> some View {
        VStack(spacing: 1) {
            Text(betrag)
                .font(.zahl(17, .semibold))
                .monospacedDigit()
                .foregroundStyle(farbe)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(titel)
                .font(.caption)
                .foregroundStyle(Theme.gedaempft)
        }
        .frame(maxWidth: .infinity)
    }
}

// MARK: - Ziele (kurz)

private struct ZieleKurzKarte: View {
    @Environment(Store.self) private var store

    var body: some View {
        let k = store.kennzahlen
        let ziele = store.daten.ziele.map { store.aktuell($0) }
        Karte(polsterung: 20, volleHoehe: true) {
            HStack(alignment: .firstTextBaseline) {
                Text("Ziele")
                    .font(.title3.weight(.semibold))
                Spacer()
                Button("Alle") { zeigeBereich(.ziele) }
                    .buttonStyle(.plain)
                    .font(.callout.weight(.semibold))
                    .foregroundStyle(Theme.akzentText)
            }
            if ziele.isEmpty {
                LeerHinweis(text: "Noch kein Sparziel. Leg eins unter „Ziele“ an, z. B. einen Notgroschen.")
            }
            VStack(spacing: 0) {
                ForEach(Array(ziele.prefix(4).enumerated()), id: \.element.id) { i, z in
                    if i > 0 {
                        Divider().padding(.leading, 50)
                    }
                    let anteil = min(max(z.anteil(bei: k), 0), 1)
                    Button {
                        zeigeBereich(.ziele)
                    } label: {
                        HStack(spacing: 12) {
                            ZStack {
                                Circle().stroke(Theme.spur, lineWidth: 5)
                                Circle()
                                    .trim(from: 0, to: anteil)
                                    .stroke(Theme.ring, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                                    .rotationEffect(.degrees(-90))
                                Image(systemName: z.symbol)
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(Theme.gedaempft)
                            }
                            .frame(width: 38, height: 38)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(z.name.isEmpty ? "Ziel" : z.name)
                                    .font(.body)
                                    .lineLimit(1)
                                Text("\(z.stand.euroGerundet) von \(z.ziel(bei: k).euroGerundet)")
                                    .font(.caption)
                                    .monospacedDigit()
                                    .foregroundStyle(Theme.gedaempft)
                            }
                            Spacer(minLength: 8)
                            Text(anteil.prozentGerundet)
                                .font(.zahl(14, .semibold))
                                .monospacedDigit()
                        }
                        .padding(.vertical, 8)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}

// MARK: - Rückblick auf einen vergangenen Monat

/// Was beim Abschluss eines vergangenen Monats eingetragen wurde (früher im Reiter Verlauf).
private struct AbschlussKarte: View {
    @Environment(Store.self) private var store
    @AppStorage("ruecklagenkontoName") private var kontoName = "Tagesgeld"
    let jahr: Int
    let monat: Int
    @State private var bearbeiten: MonatsEintrag?

    var body: some View {
        let e = store.eintrag(jahr: jahr, monat: monat)
        VStack(alignment: .leading, spacing: 8) {
            Text("Monatsabschluss")
                .font(.title3.weight(.semibold))
            if let e {
                Button {
                    bearbeiten = e
                } label: {
                    MonatsZeile(eintrag: e, istAktuell: false, kontoName: kontoName)
                }
                .buttonStyle(.plain)
                .background(Theme.flaeche, in: RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
                .clipShape(RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: Theme.radius, style: .continuous)
                    .strokeBorder(Theme.rand.opacity(0.8), lineWidth: 0.5))
                .help("Kontostände ansehen oder korrigieren")
            } else {
                Karte {
                    LeerHinweis(text: "Für \(Monate.titel(jahr: jahr, monat: monat)) gibt es keinen Eintrag im Verlauf.")
                }
            }
        }
        .sheet(item: $bearbeiten) { m in
            MonatEditor(eintrag: m)
        }
    }
}

// MARK: - Ausblick

/// Ruhige Zeilen unter dem Hero: was in den nächsten Monaten kommt. Wo etwas zu tun ist, steht der Hinweis
/// in „Gerade wichtig“ – hier nicht noch einmal (nur, wenn er dort mit „Nein danke“ ausgeblendet wurde).
private struct AusblickZeilen: View {
    @Environment(Store.self) private var store
    @AppStorage("ruecklagenkontoAn") private var ruecklagenkontoAn = true
    @AppStorage("ruecklagenkontoName") private var kontoName = "Tagesgeld"
    @AppStorage("einrichtungUebersprungen") private var uebersprungenText = ""

    var body: some View {
        let jetzt = Monate.aktuellerIndex()
        let prognose = ruecklagenkontoAn ? store.ruecklagenPrognose() : nil
        let minus = prognose?.monate.first(where: { $0.stand < 0 && $0.index >= jetzt })
        // Die Warnung steht schon in „Gerade wichtig“ (als Vorschlag oder Hinweis) – außer nach „Nein danke“.
        let obenSichtbar = minus.map { e in
            !uebersprungenText.split(separator: ",").contains { $0 == "vorschlag-ruecklage-\(Monate.schluessel(index: e.index))" }
        } ?? false
        let ende = store.daten.posten.naechstesLaufzeitende()
        let grosse = store.daten.posten.anstehendeJahreszahlungen().max { $0.betrag < $1.betrag }
        if (prognose != nil && !obenSichtbar) || ende != nil || grosse != nil {
            VStack(alignment: .leading, spacing: 8) {
                Divider()
                    .padding(.vertical, 4)
                if let p = prognose, !obenSichtbar {
                    if let e = minus {
                        zeile(symbol: "exclamationmark.triangle.fill", farbe: Theme.ruecklagen,
                              text: "\(kontoName) reicht im \(Monate.titel(index: e.index)) nicht",
                              wert: "\((-e.stand).euroGerundet) fehlen",
                              hilfe: "Gerechnet ab deinem letzten \(kontoName)-Stand mit allen Rücklagen und Jahreszahlungen.") {
                            zeigeBereich(.kalender)
                        }
                    } else {
                        zeile(symbol: "checkmark.circle.fill", farbe: Theme.einnahmen,
                              text: "\(kontoName) reicht für alle Jahreszahlungen",
                              wert: p.stand(amEndeVon: jetzt).map { "Ende \(Monate.name(Monate.heute().monat)) ≈ \($0.euroGerundet)" },
                              hilfe: "Gerechnet ab deinem letzten \(kontoName)-Stand mit allen Rücklagen und Jahreszahlungen.") {
                            zeigeBereich(.kalender)
                        }
                    }
                }
                if let ende {
                    zeile(symbol: "arrow.up.forward.circle", farbe: Theme.akzentText,
                          text: "Ab \(Monate.titel(index: ende.abIndex)) mehr frei · \(ende.posten.anzeigeName) endet",
                          wert: "+\(ende.posten.monatsbetrag.euroGerundet)/Mon.",
                          hilfe: "Zum Bearbeiten klicken") {
                        NotificationCenter.default.post(name: .bearbeitePosten, object: ende.posten.id)
                    }
                }
                if let g = grosse {
                    zeile(symbol: "calendar", farbe: Theme.ruecklagen,
                          text: "Größte Jahreszahlung · \(g.posten.anzeigeName) am \(g.datumText)",
                          wert: g.betrag.euroGerundet,
                          hilfe: "Die größte Zahlung der nächsten 12 Monate – kommt aus deinen Rücklagen.") {
                        NotificationCenter.default.post(name: .bearbeitePosten, object: g.posten.id)
                    }
                }
            }
        }
    }

    private func zeile(symbol: String, farbe: Color, text: String, wert: String?, hilfe: String,
                       aktion: @escaping () -> Void) -> some View {
        Button(action: aktion) {
            HStack(spacing: 10) {
                Image(systemName: symbol)
                    .font(.callout)
                    .foregroundStyle(farbe)
                    .frame(width: 16)
                Text(text)
                    .font(.body)
                    .foregroundStyle(Theme.gedaempft)
                    .lineLimit(1)
                Spacer(minLength: 12)
                if let wert {
                    Text(wert)
                        .font(.body.weight(.medium))
                        .monospacedDigit()
                        .foregroundStyle(Theme.text)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(hilfe)
    }
}

// MARK: - Als Nächstes

private struct NaechsteKarte: View {
    @Environment(Store.self) private var store

    var body: some View {
        let alle = store.daten.posten.naechsteBuchungen()
        let gezeigt = Array(alle.prefix(4))
        let rest = Array(alle.dropFirst(4).prefix(12))
        Karte(polsterung: 20, volleHoehe: true) {
            Text("Als Nächstes")
                .font(.title3.weight(.semibold))
            if gezeigt.isEmpty {
                LeerHinweis(text: "Keine anstehenden Abbuchungen mit festem Tag.")
            }
            VStack(spacing: 0) {
                ForEach(Array(gezeigt.enumerated()), id: \.element.id) { i, b in
                    if i > 0 {
                        Divider().padding(.leading, 44)
                    }
                    HStack(spacing: 12) {
                        IconBadge(symbol: b.posten.kategorie.symbol, farbe: b.posten.kategorie.farbe, groesse: 32)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(b.posten.anzeigeName)
                                .font(.body)
                                .lineLimit(1)
                            Text(relativ(b))
                                .font(.caption)
                                .foregroundStyle(istMorgenOderHeute(b) ? Theme.ruecklagen : Theme.gedaempft)
                        }
                        Spacer(minLength: 8)
                        Text(b.betrag.euro)
                            .font(.zahl(14, .semibold))
                            .monospacedDigit()
                    }
                    .padding(.vertical, 8)
                    .oeffnetEditor(fuer: b.posten.id)
                }
            }
            if !rest.isEmpty {
                let summe = rest.reduce(0.0) { $0 + $1.betrag }
                HStack {
                    Text("+\(rest.count) weitere bis \(rest.last?.kurzText ?? "")")
                        .font(.callout)
                        .foregroundStyle(Theme.gedaempft)
                    Spacer()
                    Text(summe.euro)
                        .font(.callout.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(Theme.gedaempft)
                }
            }
        }
    }

    private func tageBis(_ b: DatierteBuchung) -> Int {
        let start = Monate.kalender.startOfDay(for: Date())
        let ziel = Monate.kalender.startOfDay(for: b.datum)
        return Monate.kalender.dateComponents([.day], from: start, to: ziel).day ?? 0
    }

    private func istMorgenOderHeute(_ b: DatierteBuchung) -> Bool {
        tageBis(b) <= 1
    }

    private func relativ(_ b: DatierteBuchung) -> String {
        switch tageBis(b) {
        case 0: return "heute"
        case 1: return "morgen · \(b.kurzText)"
        default: return b.kurzText
        }
    }
}
