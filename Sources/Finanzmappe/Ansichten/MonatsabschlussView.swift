import SwiftUI

struct MonatsabschlussView: View {
    @Environment(Store.self) private var store
    @State private var versatz: Int
    @State private var kontostandText = ""
    @State private var notiz = ""
    @State private var kontostandNachtragen = false

    init(startVersatz: Int = 0) {
        _versatz = State(initialValue: startVersatz)
    }

    var body: some View {
        let ym = Monate.verschoben(um: versatz)
        let buchungen = store.daten.posten.buchungen(jahr: ym.jahr, monat: ym.monat)
        let eintrag = store.eintrag(jahr: ym.jahr, monat: ym.monat)
        let bestaetigt = Set(eintrag?.bestaetigt ?? [])
        let abgaenge = buchungen.filter { !$0.istEinnahme }
        let geplant = abgaenge.reduce(0.0) { $0 + $1.betrag }
        let bestaetigtSumme = abgaenge.filter { bestaetigt.contains($0.posten.id) }.reduce(0.0) { $0 + $1.betrag }
        let anzahlBestaetigt = buchungen.filter { bestaetigt.contains($0.posten.id) }.count

        Seite(kopf: "Monatsabschluss", titel: "\(Monate.name(ym.monat)) abschließen") {
            MonatsUmschalter(versatz: $versatz)
        } inhalt: {
            HStack(alignment: .top, spacing: 18) {
                Karte(polsterung: 18) {
                    HStack {
                        Text("Buchungen abhaken")
                            .font(.system(size: 15, weight: .semibold))
                        Text("\(anzahlBestaetigt) von \(buchungen.count)")
                            .font(.system(size: 13))
                            .monospacedDigit()
                            .foregroundStyle(Theme.gedaempft)
                        Spacer()
                        Button("Alle fälligen abhaken") {
                            store.bestaetigeAlle(faellige(buchungen).map(\.posten.id), jahr: ym.jahr, monat: ym.monat)
                        }
                        .buttonStyle(.leise)
                        .disabled(faellige(buchungen).isEmpty)
                    }
                    .padding(.horizontal, 6)
                    .padding(.bottom, 4)
                    if buchungen.isEmpty {
                        LeerHinweis(text: "In diesem Monat sind keine Buchungen geplant.")
                            .padding(.horizontal, 6)
                    }
                    VStack(spacing: 6) {
                        ForEach(buchungen) { b in
                            AbhakZeile(buchung: b, an: bestaetigt.contains(b.posten.id)) { neu in
                                store.setzeBestaetigt(b.posten.id, neu, jahr: ym.jahr, monat: ym.monat)
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity)

                VStack(spacing: 18) {
                    Karte(polsterung: 24, hintergrund: AnyShapeStyle(
                        RadialGradient(colors: [Theme.fixkosten.opacity(0.18), Theme.flaeche],
                                       center: .topTrailing, startRadius: 0, endRadius: 360)
                    )) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Abbuchungen bestätigt")
                                .font(.system(size: 12))
                                .foregroundStyle(Theme.gedaempft)
                            Text(bestaetigtSumme.euro)
                                .font(.zahl(38))
                                .monospacedDigit()
                            Text("von \(geplant.euro) geplant")
                                .font(.system(size: 13))
                                .foregroundStyle(Theme.gedaempft)
                        }
                        Fortschrittsbalken(anteil: geplant > 0 ? bestaetigtSumme / geplant : 0, farbe: Theme.akzentText)
                        HStack {
                            Text("Noch offen")
                                .font(.system(size: 13))
                                .foregroundStyle(Theme.gedaempft)
                            Spacer()
                            Text(Zahl.cent(geplant - bestaetigtSumme).euro)
                                .font(.system(size: 14, weight: .semibold))
                                .monospacedDigit()
                                .foregroundStyle(Theme.ruecklagen)
                        }
                    }

                    abschlussKarte(ym: ym, eintrag: eintrag)
                }
                .frame(width: 340)
            }
        }
        .onAppear { ladeEingaben() }
        .onChange(of: versatz) { _, _ in
            kontostandNachtragen = false
            ladeEingaben()
        }
    }

    @ViewBuilder
    private func abschlussKarte(ym: (jahr: Int, monat: Int), eintrag: MonatsEintrag?) -> some View {
        Karte(titel: "Abschluss", polsterung: 24) {
            if let e = eintrag, e.abgeschlossen, !kontostandNachtragen {
                HStack(spacing: 10) {
                    Image(systemName: "checkmark.seal.fill")
                        .font(.system(size: 22))
                        .foregroundStyle(Theme.akzentText)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(e.automatisch ? "Automatisch abgeschlossen" : "Monat abgeschlossen")
                            .font(.system(size: 14, weight: .semibold))
                        if let k = e.kontostand {
                            Text("Kontostand \(k.euro)")
                                .font(.system(size: 13))
                                .monospacedDigit()
                                .foregroundStyle(Theme.gedaempft)
                        }
                    }
                }
                if !e.notiz.isEmpty {
                    Text(e.notiz)
                        .font(.system(size: 13))
                        .foregroundStyle(Theme.gedaempft)
                }
                if e.automatisch && e.kontostand == nil {
                    Text("Die geplanten Buchungen wurden als erledigt übernommen. Trag noch deinen Kontostand nach, dann ist der Verlauf vollständig.")
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.gedaempft)
                    Button("Kontostand nachtragen") {
                        kontostandNachtragen = true
                    }
                    .buttonStyle(.akzent)
                }
                Button("Wieder öffnen") {
                    store.oeffneMonat(jahr: ym.jahr, monat: ym.monat)
                }
                .buttonStyle(.leise)
            } else {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Kontostand am Monatsende")
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.gedaempft)
                    TextField("Betrag eingeben, z. B. 1.250,00", text: $kontostandText)
                        .textFieldStyle(.plain)
                        .font(.system(size: 14))
                        .padding(.horizontal, 12)
                        .frame(height: 38)
                        .background(Theme.flaeche2, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                VStack(alignment: .leading, spacing: 6) {
                    Text("Notiz (optional)")
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.gedaempft)
                    TextField("z. B. Autoreparatur, Urlaub", text: $notiz)
                        .textFieldStyle(.plain)
                        .font(.system(size: 14))
                        .padding(.horizontal, 12)
                        .frame(height: 38)
                        .background(Theme.flaeche2, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                Button {
                    store.schliesseMonat(jahr: ym.jahr, monat: ym.monat,
                                         kontostand: Zahl.wert(kontostandText), notiz: notiz)
                    kontostandNachtragen = false
                } label: {
                    Text("\(Monate.name(ym.monat)) abschließen")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.akzent)
                .disabled(!kontostandText.trimmingCharacters(in: .whitespaces).isEmpty && Zahl.wert(kontostandText) == nil)
                Text("Der Kontostand landet im Verlauf. So siehst du, wie sich dein Konto wirklich entwickelt.")
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.leise)
            }
        }
    }

    /// Buchungen, deren Tag bereits erreicht ist (bzw. alle in vergangenen Monaten).
    private func faellige(_ buchungen: [Buchung]) -> [Buchung] {
        if versatz < 0 { return buchungen }
        if versatz > 0 { return [] }
        let heute = Monate.heute().tag
        return buchungen.filter { ($0.tag ?? 99) <= heute }
    }

    private func ladeEingaben() {
        let ym = Monate.verschoben(um: versatz)
        let e = store.eintrag(jahr: ym.jahr, monat: ym.monat)
        kontostandText = e?.kontostand.map { Zahl.text($0) } ?? ""
        notiz = e?.notiz ?? ""
    }
}

private struct AbhakZeile: View {
    let buchung: Buchung
    let an: Bool
    let umschalten: (Bool) -> Void

    var body: some View {
        Button {
            umschalten(!an)
        } label: {
            HStack(spacing: 14) {
                ZStack {
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(an ? Theme.akzent : Color.clear)
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .strokeBorder(an ? Theme.akzent : Theme.leise, lineWidth: 1.5)
                    if an {
                        Image(systemName: "checkmark")
                            .font(.system(size: 12, weight: .heavy))
                            .foregroundStyle(Theme.aufAkzent)
                    }
                }
                .frame(width: 22, height: 22)
                VStack(alignment: .leading, spacing: 2) {
                    Text(buchung.posten.name)
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(an ? Theme.gedaempft : Theme.text)
                    Text(info)
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.leise)
                }
                Spacer()
                Text((buchung.istEinnahme ? "+ " : "") + buchung.betrag.euro)
                    .font(.system(size: 14, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(buchung.istEinnahme ? Theme.einnahmen : (an ? Theme.gedaempft : Theme.text))
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 11)
            .background(Theme.flaeche2.opacity(an ? 0.5 : 1), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityValue(an ? "bestätigt" : "offen")
    }

    private var info: String {
        let tag = buchung.tag.map { "\($0)." } ?? "ohne festen Tag"
        return "\(tag) · \(buchung.posten.kategorie.kurzTitel)"
    }
}
