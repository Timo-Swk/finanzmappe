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
    }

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
        .frame(maxWidth: .infinity, alignment: .leading)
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
/// Bleibt für alle Bereiche derselbe Knopf (sonst springt die Reiter-Animation).
struct NeuKnopf: View {
    var body: some View {
        Button {
            NotificationCenter.default.post(name: .neuAnlegen, object: nil)
        } label: {
            Label("Neu", systemImage: "plus")
        }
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
        TextField("Schnell eintragen", text: $text, prompt: Text("Eintragen, z. B. Netflix 13,99"))
            .textFieldStyle(.roundedBorder)
            .frame(width: 230)
            .focused($fokus)
            .onSubmit { absenden() }
            .help(hilfe)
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

struct FlussSegment: Identifiable {
    let id: String
    let titel: String
    let betrag: Double
    let farbe: Color
}

/// Gestapelter Balken, z. B. Aufteilung des Einkommens.
struct FlussBalken: View {
    let segmente: [FlussSegment]
    var hoehe: CGFloat = 14

    private var sichtbar: [FlussSegment] { segmente.filter { $0.betrag > 0 } }

    var body: some View {
        let gesamt = sichtbar.reduce(0.0) { $0 + $1.betrag }
        GeometryReader { geo in
            let luecke: CGFloat = 4
            let nutzbar = max(0, geo.size.width - CGFloat(max(sichtbar.count - 1, 0)) * luecke)
            HStack(spacing: luecke) {
                ForEach(sichtbar) { s in
                    RoundedRectangle(cornerRadius: hoehe / 2, style: .continuous)
                        .fill(s.farbe)
                        .frame(width: gesamt > 0 ? nutzbar * CGFloat(s.betrag / gesamt) : 0)
                }
            }
        }
        .frame(height: hoehe)
    }
}

struct Fortschrittsbalken: View {
    let anteil: Double
    var farbe: Color = Theme.fixkosten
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
    let farbe: Color

    var body: some View {
        Karte(polsterung: 18) {
            HStack(spacing: 14) {
                IconBadge(symbol: symbol, farbe: farbe, groesse: 40)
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

struct MonatsUmschalter: View {
    @Binding var versatz: Int

    var body: some View {
        ControlGroup {
            Button {
                versatz -= 1
            } label: {
                Label("Voriger Monat", systemImage: "chevron.left")
            }
            .help("Voriger Monat")
            Button("Heute") {
                versatz = 0
            }
            .disabled(versatz == 0)
            Button {
                versatz += 1
            } label: {
                Label("Nächster Monat", systemImage: "chevron.right")
            }
            .help("Nächster Monat")
        }
        .labelStyle(.iconOnly)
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
