import SwiftUI

// MARK: - Seite

/// Rahmen für jede Ansicht: Überschrift, optionale Aktionen, scrollender Inhalt.
struct Seite<Aktionen: View, Inhalt: View>: View {
    let kopf: String
    let titel: String
    @ViewBuilder var aktionen: Aktionen
    @ViewBuilder var inhalt: Inhalt

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                // Passt der Titel nicht neben die Knöpfe (schmales Fenster, langer Monatsname),
                // rutschen die Knöpfe unter den Titel, statt gequetscht zu werden.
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
            .padding(.top, 34)
            .padding(.bottom, 44)
            .frame(maxWidth: 1240, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.automatic)
        .background(Theme.hintergrund)
    }

    private var titelBlock: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(kopf)
                .font(.callout)
                .foregroundStyle(Theme.gedaempft)
            Text(titel)
                .font(.zahl(32))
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
    var polsterung: CGFloat = 22
    var hintergrund: AnyShapeStyle = AnyShapeStyle(Theme.flaeche)
    @ViewBuilder var inhalt: Inhalt

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if let titel {
                Text(titel)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Theme.text)
            }
            inhalt
        }
        .padding(polsterung)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(hintergrund, in: RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: Theme.radius, style: .continuous)
                .strokeBorder(Theme.rand.opacity(0.7), lineWidth: 1)
        )
    }
}

// MARK: - Kleine Bausteine

struct IconBadge: View {
    let symbol: String
    let farbe: Color
    var groesse: CGFloat = 36

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: groesse * 0.42, weight: .semibold))
            .foregroundStyle(farbe)
            .frame(width: groesse, height: groesse)
            .background(farbe.opacity(0.15), in: RoundedRectangle(cornerRadius: groesse * 0.32, style: .continuous))
    }
}

struct Chip: View {
    let text: String
    var farbe: Color? = nil
    var betont: Bool = false

    var body: some View {
        HStack(spacing: 7) {
            if let farbe {
                Circle().fill(farbe).frame(width: 8, height: 8)
            }
            Text(text)
                .font(.system(size: 12, weight: betont ? .semibold : .regular))
                .monospacedDigit()
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 6)
        .foregroundStyle(Theme.text)
        .background(Theme.flaeche2, in: Capsule())
    }
}

struct AkzentButtonStil: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .bold))
            .padding(.horizontal, 16)
            .frame(height: 36)
            .foregroundStyle(Theme.aufAkzent)
            .background(Theme.akzent, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
            .opacity(configuration.isPressed ? 0.8 : 1)
            .contentShape(Rectangle())
    }
}

struct LeiserButtonStil: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .semibold))
            .padding(.horizontal, 14)
            .frame(height: 34)
            .foregroundStyle(Theme.text)
            .background(Theme.flaeche2, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .opacity(configuration.isPressed ? 0.7 : 1)
            .contentShape(Rectangle())
    }
}

extension ButtonStyle where Self == AkzentButtonStil {
    static var akzent: AkzentButtonStil { AkzentButtonStil() }
}

extension ButtonStyle where Self == LeiserButtonStil {
    static var leise: LeiserButtonStil { LeiserButtonStil() }
}

// MARK: - Ring

struct Fortschrittsring: View {
    let anteil: Double
    var farbe: Color = Theme.fixkosten
    var linie: CGFloat = 12

    var body: some View {
        ZStack {
            Circle()
                .stroke(Theme.spur, lineWidth: linie)
            Circle()
                .trim(from: 0, to: max(0.001, min(anteil, 1)))
                .stroke(farbe, style: StrokeStyle(lineWidth: linie, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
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
                        .font(.system(size: 12))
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

struct MonatsUmschalter: View {
    @Binding var versatz: Int

    var body: some View {
        HStack(spacing: 2) {
            Button {
                versatz -= 1
            } label: {
                Image(systemName: "chevron.left")
                    .frame(width: 30, height: 28)
            }
            .help("Voriger Monat")
            Button {
                versatz = 0
            } label: {
                Text("Heute")
                    .lineLimit(1)
                    .fixedSize()
            }
            .disabled(versatz == 0)
            .padding(.horizontal, 6)
            Button {
                versatz += 1
            } label: {
                Image(systemName: "chevron.right")
                    .frame(width: 30, height: 28)
            }
            .help("Nächster Monat")
        }
        .buttonStyle(.plain)
        .font(.system(size: 13, weight: .semibold))
        .foregroundStyle(Theme.text)
        .padding(3)
        .background(Theme.flaeche, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Theme.rand.opacity(0.7)))
        .fixedSize()
    }
}

/// Grauer Hinweis, wenn eine Liste leer ist.
struct LeerHinweis: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(size: 13))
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
            .help("Zum Bearbeiten klicken")
    }
}
