import SwiftUI

// MARK: - Seite

/// Rahmen für jede Ansicht: großer Titel mit optionalen Aktionen, darunter scrollender Inhalt.
/// Bewusst nichts in der Fensterleiste – die bleibt beim Wechsel der Reiter gleich und ruckelt so nicht.
struct Seite<Aktionen: View, Inhalt: View>: View {
    /// Kleine Zeile über dem Titel (z. B. Bereich oder Begrüßung).
    let kopf: String
    let titel: String
    @ViewBuilder var aktionen: Aktionen
    @ViewBuilder var inhalt: Inhalt

    var body: some View {
        ScrollViewReader { leser in
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                // Passt der Titel nicht neben die Knöpfe, rutschen die Knöpfe darunter.
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .bottom, spacing: 16) {
                        titelBlock
                        Spacer(minLength: 16)
                        aktionen
                    }
                    VStack(alignment: .leading, spacing: 12) {
                        titelBlock
                        aktionen
                    }
                }
                inhalt
            }
            .padding(.horizontal, 32)
            .padding(.top, 22)
            .padding(.bottom, 36)
            .frame(maxWidth: 1180, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.automatic)
        .background(Theme.hintergrund)
        // Hinweis-Knopf „Fälligkeiten“: scrollt auf „Heute“ zum Kalender (nur dort gibt es die ID).
        .onReceive(NotificationCenter.default.publisher(for: .zeigeFaelligkeiten)) { _ in
            withAnimation(.easeInOut(duration: 0.3)) { leser.scrollTo(Seite.faelligkeitenID, anchor: .top) }
        }
        }
    }

    static var faelligkeitenID: String { "faelligkeiten" }

    private var titelBlock: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(kopf)
                .font(.callout)
                .foregroundStyle(Theme.gedaempft)
            Text(titel)
                .font(.zahl(32, .bold))
                .foregroundStyle(Theme.text)
                .lineLimit(1)
        }
    }
}

extension Seite where Aktionen == EmptyView {
    init(kopf: String, titel: String, @ViewBuilder inhalt: () -> Inhalt) {
        self.kopf = kopf
        self.titel = titel
        self.aktionen = EmptyView()
        self.inhalt = inhalt()
    }
}

// MARK: - Karte

struct Karte<Inhalt: View>: View {
    var titel: String? = nil
    var polsterung: CGFloat = 18
    var hintergrund: AnyShapeStyle = AnyShapeStyle(Theme.flaeche)
    /// Füllt die Höhe, die der Platz vorgibt – für Karten nebeneinander, die gleich hoch sein sollen.
    var volleHoehe = false
    @ViewBuilder var inhalt: Inhalt

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if let titel {
                Text(titel)
                    .font(.headline)
                    .foregroundStyle(Theme.text)
            }
            inhalt
        }
        .padding(polsterung)
        .frame(maxWidth: .infinity, maxHeight: volleHoehe ? .infinity : nil, alignment: .topLeading)
        .background(hintergrund, in: RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: Theme.radius, style: .continuous)
                .strokeBorder(Theme.rand.opacity(0.8), lineWidth: 0.5)
        )
    }
}

// MARK: - Gruppierte Liste

/// Liste wie in den Systemeinstellungen: Überschrift über der Fläche, Zeilen mit feinen Trennlinien.
struct ListenAbschnitt<Element: Identifiable, Kopf: View, Zeile: View>: View {
    let elemente: [Element]
    @ViewBuilder var kopf: Kopf
    @ViewBuilder var zeile: (Element) -> Zeile

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            kopf
                .padding(.horizontal, 6)
            VStack(spacing: 0) {
                ForEach(Array(elemente.enumerated()), id: \.element.id) { i, e in
                    if i > 0 {
                        Divider()
                            .padding(.leading, 14)
                    }
                    zeile(e)
                }
            }
            .background(Theme.flaeche)
            .clipShape(RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: Theme.radius, style: .continuous)
                    .strokeBorder(Theme.rand.opacity(0.8), lineWidth: 0.5)
            )
        }
    }
}

/// Leichte Hervorhebung, solange der Mauszeiger über einer Zeile steht.
struct HoverHervorhebung: ViewModifier {
    @State private var darueber = false

    func body(content: Content) -> some View {
        content
            .background(darueber ? Theme.flaeche2 : Color.clear)
            .onHover { darueber = $0 }
    }
}

extension View {
    func hoverHervorhebung() -> some View {
        modifier(HoverHervorhebung())
    }
}

// MARK: - Kleine Bausteine

struct IconBadge: View {
    let symbol: String
    let farbe: Color
    var groesse: CGFloat = 36

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: groesse * 0.46, weight: .medium))
            .foregroundStyle(.white)
            .frame(width: groesse, height: groesse)
            .background(farbe.gradient, in: RoundedRectangle(cornerRadius: groesse * 0.24, style: .continuous))
    }
}

struct Chip: View {
    let text: String
    var farbe: Color? = nil

    var body: some View {
        HStack(spacing: 7) {
            if let farbe {
                Circle().fill(farbe).frame(width: 8, height: 8)
            }
            Text(text)
                .font(.callout)
                .monospacedDigit()
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 6)
        .foregroundStyle(Theme.text)
        .background(Theme.flaeche2, in: Capsule())
    }
}

/// „+“ in der Fensterleiste: neuer Posten – im Reiter Ziele ein neues Sparziel.
/// Bleibt für alle Bereiche derselbe Knopf (sonst springt die Reiter-Animation). Sitzt rechts im `EintragFeld`,
/// als runde Fläche mit `leistenRand` Abstand rundum – wie die Reiter-Pillen.
struct NeuKnopf: View {
    var body: some View {
        let groesse = Theme.leistenHoehe - 2 * Theme.leistenRand
        Button {
            NotificationCenter.default.post(name: .neuAnlegen, object: nil)
        } label: {
            Image(systemName: "plus")
                .font(.callout.weight(.semibold))
                .foregroundStyle(Theme.text)
                .frame(width: groesse, height: groesse)
                .background(Theme.spur, in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Neu")
        .help("Neuer Posten – im Reiter Ziele ein neues Sparziel (⌘N)")
    }
}

/// Eintrag-Feld in der Fensterleiste (⌘K): eine Zeile wie „Netflix 13,99 monatlich am 15.“ tippen, Enter – angelegt.
/// Fehlt etwas (z. B. der Betrag), geht es im Editor weiter. Dieselbe Erkennung wie die Schnelleingabe.
struct EintragFeld: View {
    @Environment(Store.self) private var store
    @State private var text = ""
    @FocusState private var fokus: Bool

    var body: some View {
        // Eigenes Feld statt `.roundedBorder`: In der Glas-Kapsel der Fensterleiste (macOS 26) klebte der Platzhalter
        // sonst am linken Rand (Timo, 4.1.0). Symbol + Innenabstand wie bei einem Suchfeld, „+“ rechts in derselben
        // Kapsel (seit 4.1.7, vorher eigenes Element, das in der gemeinsamen Glas-Kapsel am Rand klebte).
        HStack(spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "square.and.pencil")
                    .foregroundStyle(Theme.gedaempft)
                TextField("Schnell eintragen", text: $text, prompt: Text("Eintragen, z. B. Netflix 13,99"))
                    .textFieldStyle(.plain)
                    .focused($fokus)
                    .onSubmit { absenden() }
            }
            .help(hilfe)
            NeuKnopf()
        }
        .padding(.leading, 12)
        .padding(.trailing, Theme.leistenRand)
        .frame(width: 280, height: Theme.leistenHoehe)
        .leistenGlas()
        .onReceive(NotificationCenter.default.publisher(for: .eintragFokus)) { _ in fokus = true }
    }

    /// Beim Tippen steht im Tooltip, was die App verstanden hat.
    private var hilfe: String {
        guard let e = Schnelleingabe.verstehe(text) else {
            return "Schnell eintragen (⌘K): z. B. „Netflix 13,99 monatlich am 15.“ oder „+ Gehalt 2400 am 30.“ – Enter legt an."
        }
        return e.vollstaendig ? e.beschreibung + " – Enter legt an" : e.beschreibung + " – Enter öffnet den Editor"
    }

    private func absenden() {
        guard let e = Schnelleingabe.verstehe(text) else { return }
        if e.vollstaendig {
            store.legeAn(e.posten)
        } else {
            NotificationCenter.default.post(name: .neuerPosten, object: e.posten)
        }
        text = ""
        fokus = false
    }
}

// MARK: - Balken

struct Fortschrittsbalken: View {
    let anteil: Double
    var farbe: Color = Theme.ring
    var hoehe: CGFloat = 10

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Theme.spur)
                Capsule()
                    .fill(farbe)
                    .frame(width: geo.size.width * CGFloat(max(0, min(anteil, 1))))
            }
        }
        .frame(height: hoehe)
    }
}

// MARK: - Kennzahl-Kachel

struct KennzahlKachel: View {
    let titel: String
    let wert: String
    let symbol: String

    var body: some View {
        Karte(polsterung: 18) {
            HStack(spacing: 14) {
                MarkenBadge(symbol: symbol, groesse: 40)
                VStack(alignment: .leading, spacing: 2) {
                    Text(titel)
                        .font(.callout)
                        .foregroundStyle(Theme.gedaempft)
                    Text(wert)
                        .font(.zahl(22))
                        .monospacedDigit()
                        .foregroundStyle(Theme.text)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
            }
        }
    }
}

// MARK: - Monatsauswahl

/// Monat wechseln auf „Heute“: „‹ Nov · Dezember · Jan ›“ – ein Klick auf den Monat führt zurück zu heute.
struct MonatsPille: View {
    @Binding var versatz: Int

    var body: some View {
        let jetzt = Monate.verschoben(um: versatz)
        let vor = Monate.verschoben(um: versatz - 1)
        let nach = Monate.verschoben(um: versatz + 1)
        HStack(spacing: 2) {
            Button {
                withAnimation(.easeInOut(duration: 0.2)) { versatz -= 1 }
            } label: {
                Text("‹ \(Monate.kurz(vor.monat))")
                    .padding(.horizontal, 12)
                    .frame(height: 28)
                    .contentShape(Capsule())
            }
            .help("Voriger Monat")
            Button {
                withAnimation(.easeInOut(duration: 0.2)) { versatz = 0 }
            } label: {
                Text(jetzt.jahr == Monate.heute().jahr ? Monate.name(jetzt.monat) : Monate.titel(jahr: jetzt.jahr, monat: jetzt.monat))
                    .font(.callout.weight(.semibold))
                    .foregroundStyle(Theme.text)
                    .padding(.horizontal, 14)
                    .frame(height: 28)
                    .background(Theme.flaeche, in: Capsule())
                    .shadow(color: .black.opacity(0.08), radius: 1, y: 1)
                    .contentShape(Capsule())
            }
            .help(versatz == 0 ? "Laufender Monat" : "Zurück zu heute")
            Button {
                withAnimation(.easeInOut(duration: 0.2)) { versatz += 1 }
            } label: {
                Text("\(Monate.kurz(nach.monat)) ›")
                    .padding(.horizontal, 12)
                    .frame(height: 28)
                    .contentShape(Capsule())
            }
            .help("Nächster Monat")
        }
        .buttonStyle(.plain)
        .font(.callout)
        .foregroundStyle(Theme.gedaempft)
        .padding(3)
        .background(Theme.flaeche2, in: Capsule())
        .overlay(Capsule().strokeBorder(Theme.rand.opacity(0.8), lineWidth: 0.5))
    }
}

/// Grauer Hinweis, wenn eine Liste leer ist.
struct LeerHinweis: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.body)
            .foregroundStyle(Theme.gedaempft)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Direkt bearbeiten

extension View {
    /// Macht eine Zeile anklickbar: öffnet den Posten-Editor.
    func oeffnetEditor(fuer id: UUID) -> some View {
        self
            .contentShape(Rectangle())
            .onTapGesture {
                NotificationCenter.default.post(name: .bearbeitePosten, object: id)
            }
            .contextMenu {
                Button("Bearbeiten …") {
                    NotificationCenter.default.post(name: .bearbeitePosten, object: id)
                }
            }
            .help("Zum Bearbeiten klicken")
    }
}

extension View {
    /// Kapsel eines Elements in der Fensterleiste: ab macOS 26 Liquid Glass (die gemeinsame Kapsel der Leiste ist
    /// dort aus, siehe `ohneLeistenGlas`), davor eine ruhige Fläche.
    @ViewBuilder func leistenGlas() -> some View {
        if #available(macOS 26.0, *) {
            self.glassEffect(.regular, in: Capsule())
        } else {
            self.background(Theme.flaeche2, in: Capsule())
        }
    }
}

extension ToolbarContent {
    /// macOS 26: ohne die gemeinsame Glas-Kapsel der Fensterleiste – das Element zeichnet seine Form selbst,
    /// damit Radien und Abstände genau passen (Timo, 4.1.6: Pillen nicht konzentrisch, Rand unter dem Update-Knopf).
    func ohneLeistenGlas() -> some ToolbarContent {
        if #available(macOS 26.0, *) {
            return self.sharedBackgroundVisibility(.hidden)
        } else {
            return self
        }
    }
}

// MARK: - Blätter im neuen Design (seit 4.1.4)

/// Graphit-Streifen oben in jedem Blatt – wie die Begleiter-Karte auf „Heute“.
struct BlattKopf: View {
    let symbol: String
    let titel: String
    var untertitel: String? = nil

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Theme.akzent)
                .frame(width: 32, height: 32)
                .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            VStack(alignment: .leading, spacing: 1) {
                Text(titel)
                    .font(.headline)
                    .foregroundStyle(Theme.heroText)
                    .lineLimit(1)
                if let untertitel, !untertitel.isEmpty {
                    Text(untertitel)
                        .font(.caption)
                        .foregroundStyle(Theme.heroGedaempft)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.hero)
    }
}

/// Rahmen für alle Blätter: Graphit-Kopf, Inhalt (meist ein Formular), unten „Abbrechen“ und der Hauptknopf in Limette.
/// Ersetzt `NavigationStack` + Toolbar (dort war der Hauptknopf systemblau). Esc und Enter funktionieren wie vorher.
struct BlattRahmen<Inhalt: View, Links: View>: View {
    @Environment(\.dismiss) private var dismiss
    let symbol: String
    let titel: String
    let untertitel: String?
    let hauptTitel: String
    let hauptAktiv: Bool
    let abbrechenTitel: String?
    let haupt: () -> Void
    let inhalt: Inhalt
    let links: Links

    init(symbol: String, titel: String, untertitel: String? = nil, hauptTitel: String, hauptAktiv: Bool = true,
         abbrechenTitel: String? = "Abbrechen", haupt: @escaping () -> Void,
         @ViewBuilder inhalt: () -> Inhalt, @ViewBuilder links: () -> Links) {
        self.symbol = symbol
        self.titel = titel
        self.untertitel = untertitel
        self.hauptTitel = hauptTitel
        self.hauptAktiv = hauptAktiv
        self.abbrechenTitel = abbrechenTitel
        self.haupt = haupt
        self.inhalt = inhalt()
        self.links = links()
    }

    var body: some View {
        VStack(spacing: 0) {
            BlattKopf(symbol: symbol, titel: titel, untertitel: untertitel)
            inhalt
                .appFormular()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            Rectangle()
                .fill(Theme.rand)
                .frame(height: 0.5)
            HStack(spacing: 14) {
                links
                Spacer(minLength: 8)
                if let abbrechenTitel {
                    Button(abbrechenTitel) { dismiss() }
                        .buttonStyle(.plain)
                        .foregroundStyle(Theme.gedaempft)
                        .keyboardShortcut(.cancelAction)
                }
                Button(hauptTitel, action: haupt)
                    .buttonStyle(.limette)
                    .keyboardShortcut(.defaultAction)
                    .disabled(!hauptAktiv)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .background(Theme.flaeche)
        }
        .background(Theme.hintergrund)
    }
}

extension BlattRahmen where Links == EmptyView {
    init(symbol: String, titel: String, untertitel: String? = nil, hauptTitel: String, hauptAktiv: Bool = true,
         abbrechenTitel: String? = "Abbrechen", haupt: @escaping () -> Void, @ViewBuilder inhalt: () -> Inhalt) {
        self.init(symbol: symbol, titel: titel, untertitel: untertitel, hauptTitel: hauptTitel, hauptAktiv: hauptAktiv,
                  abbrechenTitel: abbrechenTitel, haupt: haupt, inhalt: inhalt, links: { EmptyView() })
    }
}

/// Schalter in Limette bzw. Olive statt Systemblau – nur der Schalter selbst, nicht das ganze Formular
/// (ein `.tint` am Fenster färbt auch Auswahlwerte und „Abbrechen“, das wollte Timo nicht).
struct LimettenSchalter: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Toggle(configuration)
            .toggleStyle(.switch)
            .tint(Theme.akzentText)
    }
}

extension ToggleStyle where Self == LimettenSchalter {
    static var limette: LimettenSchalter { LimettenSchalter() }
}

extension View {
    /// Formulare im App-Hintergrund statt Systemgrau, Schalter in Limette.
    func appFormular() -> some View {
        self
            .scrollContentBackground(.hidden)
            .toggleStyle(.limette)
    }
}

/// Umschalter wie die Reiter oben: Kapseln, die gewählte in Limette. Ersetzt den segmentierten Standard-Umschalter.
struct PillenUmschalter<Wert: Hashable>: View {
    @Binding var auswahl: Wert
    let optionen: [(wert: Wert, titel: String)]
    var klein = false

    var body: some View {
        HStack(spacing: 2) {
            ForEach(optionen.indices, id: \.self) { i in
                let o = optionen[i]
                let gewaehlt = o.wert == auswahl
                Button {
                    withAnimation(.easeInOut(duration: 0.18)) { auswahl = o.wert }
                } label: {
                    Text(o.titel)
                        .font((klein ? Font.callout : Font.body).weight(gewaehlt ? .semibold : .regular))
                        .foregroundStyle(gewaehlt ? Theme.aufAkzent : Theme.gedaempft)
                        .lineLimit(1)
                        .padding(.horizontal, klein ? 10 : 14)
                        .frame(height: klein ? 22 : 28)
                        .background(Capsule().fill(Theme.akzent).opacity(gewaehlt ? 1 : 0))
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(gewaehlt ? .isSelected : [])
            }
        }
        .padding(3)
        .background(Theme.flaeche2, in: Capsule())
        .overlay(Capsule().strokeBorder(Theme.rand, lineWidth: 0.5))
        .fixedSize()
    }
}

/// Graphit-Quadrat mit Limetten-Symbol – wie das App-Symbol. Für Kacheln und Ziele.
struct MarkenBadge: View {
    let symbol: String
    var groesse: CGFloat = 36

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: groesse * 0.44, weight: .semibold))
            .foregroundStyle(Theme.akzent)
            .frame(width: groesse, height: groesse)
            .background(Theme.hero, in: RoundedRectangle(cornerRadius: groesse * 0.26, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: groesse * 0.26, style: .continuous)
                .strokeBorder(Color.white.opacity(0.08), lineWidth: 0.5))
    }
}
