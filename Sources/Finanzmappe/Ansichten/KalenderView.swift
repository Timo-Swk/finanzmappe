import SwiftUI
import Charts

/// Fälligkeiten eines Monats (seit v4.0 auf „Heute“ unter den Karten, Monat über die `MonatsPille`):
/// Summen und Monatskalender mit Tagesdetail. Im laufenden Monat ist der Kalender eingeklappt (v4.1, „Heute“ kürzer –
/// was als Nächstes abgeht, zeigen schon Zeitstrahl und „Als Nächstes“); die Jahresvorschau steht unter „Plan“.
struct FaelligkeitenInhalt: View {
    @Environment(Store.self) private var store
    let versatz: Int
    @State private var gewaehlterTag: Int?
    @AppStorage("kalenderOffen") private var kalenderOffen = false

    private var zeigtKalender: Bool { versatz != 0 || kalenderOffen }

    var body: some View {
        let ym = Monate.verschoben(um: versatz)
        let buchungen = store.daten.posten.buchungen(jahr: ym.jahr, monat: ym.monat)
        let abgaenge = buchungen.filter { !$0.istEinnahme }
        let geplant = abgaenge.reduce(0.0) { $0 + $1.betrag }
        // „Abgebucht“ wie die Haken: aus dem Kontoauszug, wo er etwas weiß – sonst nach Datum.
        let abgleich = store.abgleich
        let heute = Tage.heute()
        let offen = abgaenge
            .filter { !store.daten.istAbgebucht($0, jahr: ym.jahr, monat: ym.monat, abgleich: abgleich, heute: heute) }
            .reduce(0.0) { $0 + $1.betrag }

        VStack(alignment: .leading, spacing: 16) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .center, spacing: 10) {
                    ueberschrift(ym.monat)
                    Spacer(minLength: 12)
                    kennwerte(geplant: geplant, offen: offen)
                }
                VStack(alignment: .leading, spacing: 10) {
                    ueberschrift(ym.monat)
                    kennwerte(geplant: geplant, offen: offen)
                }
            }
            if zeigtKalender {
            HStack(alignment: .top, spacing: 18) {
                Karte(polsterung: 18) {
                    Monatsraster(jahr: ym.jahr, monat: ym.monat, buchungen: buchungen,
                                 gewaehlt: tagAuswahl(ym: ym, buchungen: buchungen),
                                 status: status(fuerTag:)) { tag in
                        gewaehlterTag = tag
                    }
                }
                .frame(maxWidth: .infinity)
                TagesDetail(jahr: ym.jahr, monat: ym.monat,
                            tag: tagAuswahl(ym: ym, buchungen: buchungen),
                            buchungen: buchungen)
                    .frame(width: 320)
            }
            .transition(.opacity)
            }
        }
        .onChange(of: versatz) { _, _ in gewaehlterTag = nil }
    }

    @ViewBuilder
    private func ueberschrift(_ monat: Int) -> some View {
        HStack(spacing: 10) {
            Text("Fälligkeiten im \(Monate.name(monat))")
                .font(.title2.weight(.semibold))
            if versatz == 0 {
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) { kalenderOffen.toggle() }
                } label: {
                    Label(kalenderOffen ? "Kalender ausblenden" : "Kalender zeigen",
                          systemImage: kalenderOffen ? "chevron.up" : "calendar")
                }
                .buttonStyle(.link)
                .help(kalenderOffen ? "Kalender einklappen" : "Alle Fälligkeiten des Monats im Kalender zeigen")
            }
        }
    }

    private func kennwerte(geplant: Double, offen: Double) -> some View {
        HStack(spacing: 10) {
            Kennwert(titel: "Geplant", wert: geplant.euro)
            Kennwert(titel: "Abgebucht", wert: Zahl.cent(geplant - offen).euro)
            Kennwert(titel: "Noch offen", wert: offen.euro, hervorgehoben: true)
        }
    }

    /// Ausgewählter Tag – sonst der nächste Tag mit Buchungen.
    private func tagAuswahl(ym: (jahr: Int, monat: Int), buchungen: [Buchung]) -> Int {
        if let t = gewaehlterTag { return t }
        let heute = Monate.heute()
        let tage = buchungen.compactMap(\.tag).sorted()
        if versatz == 0 {
            return tage.first { $0 >= heute.tag } ?? heute.tag
        }
        return tage.first ?? 1
    }

    private func status(fuerTag tag: Int) -> BuchungsStatus {
        if versatz < 0 { return .erledigt }
        if versatz > 0 { return .offen }
        let heute = Monate.heute().tag
        if tag < heute { return .erledigt }
        if tag == heute { return .heute }
        return .offen
    }
}

private struct Kennwert: View {
    let titel: String
    let wert: String
    var hervorgehoben = false

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(titel)
                .font(.subheadline)
                .foregroundStyle(hervorgehoben ? Theme.ruecklagen : Theme.gedaempft)
            Text(wert)
                .font(.body.weight(.bold))
                .monospacedDigit()
                .foregroundStyle(hervorgehoben ? Theme.ruecklagen : Theme.text)
        }
        .lineLimit(1)
        .fixedSize()
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(hervorgehoben ? Theme.ruecklagen.opacity(0.12) : Theme.flaeche,
                    in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous)
            .strokeBorder(hervorgehoben ? Theme.ruecklagen.opacity(0.3) : Theme.rand.opacity(0.8), lineWidth: 0.5))
    }
}

// MARK: - Raster

private struct Monatsraster: View {
    let jahr: Int
    let monat: Int
    let buchungen: [Buchung]
    let gewaehlt: Int
    let status: (Int) -> BuchungsStatus
    let waehle: (Int) -> Void

    private let spalten = Array(repeating: GridItem(.flexible(), spacing: 7), count: 7)

    var body: some View {
        let leer = Monate.ersterWochentag(jahr: jahr, monat: monat)
        let tage = Monate.anzahlTage(jahr: jahr, monat: monat)
        VStack(spacing: 10) {
            LazyVGrid(columns: spalten, spacing: 7) {
                ForEach(["Mo", "Di", "Mi", "Do", "Fr", "Sa", "So"], id: \.self) { w in
                    Text(w)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.leise)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.leading, 4)
                }
            }
            LazyVGrid(columns: spalten, spacing: 7) {
                ForEach((0..<leer).map { -($0 + 1) }, id: \.self) { _ in
                    Color.clear.frame(height: 84)
                }
                ForEach(1...tage, id: \.self) { tag in
                    zelle(tag)
                }
            }
        }
    }

    private func zelle(_ tag: Int) -> some View {
        let posten = buchungen.filter { $0.tag == tag && !$0.istEinnahme }
        let eingang = buchungen.contains { $0.tag == tag && $0.istEinnahme }
        let summe = posten.reduce(0.0) { $0 + $1.betrag }
        let st = status(tag)
        let istGewaehlt = tag == gewaehlt
        let hintergrund: Color = posten.isEmpty
            ? Theme.flaeche2.opacity(0.45)
            : (st == .erledigt ? Theme.flaeche2 : Theme.akzent.opacity(0.10))
        let rahmen: Color = istGewaehlt ? Theme.akzentText : Color.clear

        return Button {
            waehle(tag)
        } label: {
            VStack(alignment: .leading, spacing: 5) {
                HStack {
                    Text(String(tag))
                        .font(.body.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(st == .heute ? Theme.aufAkzent : (st == .erledigt ? Theme.leise : Theme.text))
                        .frame(minWidth: 22, minHeight: 22)
                        .background(st == .heute ? Theme.akzent : Color.clear, in: Circle())
                    Spacer()
                    if eingang {
                        Circle().fill(Theme.einnahmen).frame(width: 6, height: 6)
                    }
                }
                if !posten.isEmpty {
                    Text(summe.euroGerundet)
                        .font(.subheadline.weight(.bold))
                        .monospacedDigit()
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .foregroundStyle(st == .erledigt ? Theme.gedaempft : Theme.akzentText)
                        .background(st == .erledigt ? Theme.spur : Theme.akzent.opacity(0.15),
                                    in: Capsule())
                    Text(posten.count == 1 ? posten[0].posten.anzeigeName : "\(posten.count) Zahlungen")
                        .font(.subheadline)
                        .foregroundStyle(Theme.leise)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .padding(9)
            .frame(maxWidth: .infinity, minHeight: 84, maxHeight: 84, alignment: .topLeading)
            .background(hintergrund, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(rahmen, lineWidth: 1.5))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Tagesdetail

private struct TagesDetail: View {
    @Environment(Store.self) private var store
    let jahr: Int
    let monat: Int
    let tag: Int
    let buchungen: [Buchung]

    var body: some View {
        let amTag = buchungen.filter { $0.tag == tag }
        let ohneTag = buchungen.filter { $0.tag == nil }
        let summe = amTag.filter { !$0.istEinnahme }.reduce(0.0) { $0 + $1.betrag }
        let datum = Monate.datum(jahr: jahr, monat: monat, tag: tag)
        Karte(polsterung: 20) {
            VStack(alignment: .leading, spacing: 2) {
                Text(datum.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(Monate.deutsch)))
                    .font(.callout)
                    .foregroundStyle(Theme.gedaempft)
                Text(summe.euro)
                    .font(.zahl(36))
                    .monospacedDigit()
            }
            if amTag.isEmpty {
                LeerHinweis(text: "An diesem Tag wird nichts abgebucht.")
            }
            VStack(spacing: 8) {
                ForEach(Array(amTag.enumerated()), id: \.element.id) { i, b in
                    if i > 0 {
                        Divider()
                            .padding(.leading, 38)
                    }
                    HStack(spacing: 12) {
                        IconBadge(symbol: b.posten.kategorie.symbol, farbe: b.posten.kategorie.farbe, groesse: 26)
                        // Name oben, Haken aus dem Kontoauszug darunter – so bleibt für den Namen die ganze Breite.
                        VStack(alignment: .leading, spacing: 1) {
                            Text(b.posten.anzeigeName)
                                .font(.body)
                                .lineLimit(1)
                            if let u = store.abgleich.umsatz(fuer: b.posten.id, monat: Monate.index(jahr: jahr, monat: monat)) {
                                // Gefunden im Kontoauszug: Haken mit Buchungstag (und Betrag, falls er abweicht).
                                Label(Tage.text(u.tagNummer)
                                      + (abs(abs(u.betrag) - b.betrag) >= 0.005 ? " · " + abs(u.betrag).euro : "")
                                      + " abgebucht",
                                      systemImage: "checkmark.circle.fill")
                                    .font(.subheadline)
                                    .foregroundStyle(Theme.gedaempft)
                                    .labelStyle(HakenLabelStil())
                                    .lineLimit(1)
                            }
                        }
                        Spacer(minLength: 8)
                        Text((b.istEinnahme ? "+ " : "") + b.betrag.euro)
                            .font(.body.weight(.semibold))
                            .monospacedDigit()
                            .lineLimit(1)
                            .fixedSize()
                            .foregroundStyle(b.istEinnahme ? Theme.einnahmen : Theme.text)
                    }
                    .oeffnetEditor(fuer: b.posten.id)
                }
            }
            if !ohneTag.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Ohne festen Tag")
                        .font(.callout)
                        .foregroundStyle(Theme.gedaempft)
                    ForEach(ohneTag) { b in
                        HStack {
                            Text(b.posten.anzeigeName).font(.body)
                            Spacer()
                            Text(b.betrag.euro).font(.body.weight(.semibold)).monospacedDigit()
                        }
                        .oeffnetEditor(fuer: b.posten.id)
                    }
                }
                .padding(12)
                .background(Theme.flaeche2, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            }
        }
    }
}

/// Grüner Haken vor dem Text, etwas enger als der Standard.
private struct HakenLabelStil: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 3) {
            configuration.icon
                .foregroundStyle(Theme.einnahmen)
            configuration.title
        }
    }
}

// MARK: - Jahresvorschau

/// Jahres- und Quartalszahlungen der nächsten 12 Monate – seit v4.1 im Reiter „Plan“ (Ausgaben).
struct Jahresvorschau: View {
    @Environment(Store.self) private var store

    var body: some View {
        let zahlungen = store.daten.posten.anstehendeJahreszahlungen()
        let werte: [MonatsSumme] = Monate.naechsteMonate(12).map { d in
            let j = Monate.kalender.component(.year, from: d)
            let m = Monate.kalender.component(.month, from: d)
            let summe = zahlungen.filter { $0.jahr == j && $0.monat == m }.reduce(0.0) { $0 + $1.betrag }
            return MonatsSumme(datum: d, summe: summe)
        }
        let ruecklage = store.kennzahlen.ruecklagen
        let fehlend = store.daten.posten.ohneFaelligkeitsmonat

        Karte(polsterung: 20) {
            HStack(alignment: .firstTextBaseline) {
                Text("Jahres- & Quartalszahlungen · nächste 12 Monate")
                    .font(.headline)
                Spacer()
                Text("Du legst monatlich \(ruecklage.euro) zurück")
                    .font(.callout)
                    .foregroundStyle(Theme.gedaempft)
            }
            Chart {
                ForEach(werte) { w in
                    BarMark(x: .value("Monat", w.datum, unit: .month),
                            y: .value("Betrag", w.summe))
                        .foregroundStyle(Theme.ruecklagen.gradient)
                        .cornerRadius(6)
                }
                if ruecklage > 0 {
                    RuleMark(y: .value("Monatliche Rücklage", ruecklage))
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 3]))
                        .foregroundStyle(Theme.gedaempft)
                }
            }
            .chartXAxis {
                AxisMarks(values: .stride(by: .month)) { _ in
                    AxisValueLabel(format: .dateTime.month(.abbreviated), centered: true)
                }
            }
            .chartYAxis {
                AxisMarks { wert in
                    AxisGridLine().foregroundStyle(Theme.rand)
                    AxisValueLabel {
                        if let v = wert.as(Double.self) {
                            Text(v.euroGerundet)
                        }
                    }
                }
            }
            .frame(height: 180)

            if zahlungen.isEmpty && fehlend.isEmpty {
                LeerHinweis(text: "In den nächsten 12 Monaten stehen keine Jahreszahlungen an.")
            }
            FlowZeilen {
                ForEach(zahlungen) { z in
                    Chip(text: "\(z.kurzText) · \(z.posten.anzeigeName) · \(z.betrag.euroGerundet)")
                }
                ForEach(fehlend) { p in
                    Button {
                        NotificationCenter.default.post(name: .bearbeitePosten, object: p.id)
                    } label: {
                        Text("\(p.anzeigeName): Monat ergänzen")
                            .font(.callout.weight(.bold))
                            .padding(.horizontal, 11)
                            .padding(.vertical, 6)
                            .foregroundStyle(Theme.aufAkzent)
                            .background(Theme.akzent, in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}

/// Einfaches Umbruch-Layout für Chips.
struct FlowZeilen: Layout {
    var abstand: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let breite = proposal.width ?? 600
        var x: CGFloat = 0, y: CGFloat = 0, zeile: CGFloat = 0
        for s in subviews {
            let g = s.sizeThatFits(.unspecified)
            if x > 0 && x + g.width > breite {
                x = 0
                y += zeile + abstand
                zeile = 0
            }
            x += g.width + abstand
            zeile = max(zeile, g.height)
        }
        return CGSize(width: breite, height: y + zeile)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, zeile: CGFloat = 0
        for s in subviews {
            let g = s.sizeThatFits(.unspecified)
            if x > bounds.minX && x + g.width > bounds.maxX {
                x = bounds.minX
                y += zeile + abstand
                zeile = 0
            }
            s.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(g))
            x += g.width + abstand
            zeile = max(zeile, g.height)
        }
    }
}
