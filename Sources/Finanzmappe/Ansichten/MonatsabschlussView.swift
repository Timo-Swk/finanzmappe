import SwiftUI

/// Monatsabschluss: Nichts abhaken – die App zeigt nur, was laut Plan abgebucht wurde.
/// Am Monatsende trägst du die Kontostände ein (Girokonto, optional Rücklagenkonto).
struct MonatsabschlussView: View {
    @Environment(Store.self) private var store
    @AppStorage("ruecklagenkontoAn") private var ruecklagenkontoAn = true
    @AppStorage("ruecklagenkontoName") private var kontoName = "Tagesgeld"

    @State private var versatz: Int
    @State private var kontostandText = ""
    @State private var tagesgeldText = ""
    @State private var notiz = ""
    @State private var bearbeiten = false

    init(startVersatz: Int = 0) {
        _versatz = State(initialValue: startVersatz)
    }

    var body: some View {
        let ym = Monate.verschoben(um: versatz)
        let eintrag = store.eintrag(jahr: ym.jahr, monat: ym.monat)

        Seite(kopf: "Monatsabschluss", titel: "\(Monate.name(ym.monat)) \(String(ym.jahr))") {
            MonatsUmschalter(versatz: $versatz)
        } inhalt: {
            HStack(alignment: .top, spacing: 18) {
                MonatsBuchungen(jahr: ym.jahr, monat: ym.monat, versatz: versatz)
                    .frame(maxWidth: .infinity)
                abschlussKarte(ym: ym, eintrag: eintrag)
                    .frame(width: 360)
            }
        }
        .onAppear { ladeEingaben() }
        .onChange(of: versatz) { _, _ in
            bearbeiten = false
            ladeEingaben()
        }
    }

    // MARK: Abschluss

    @ViewBuilder
    private func abschlussKarte(ym: (jahr: Int, monat: Int), eintrag: MonatsEintrag?) -> some View {
        let erwartet = ruecklagenkontoAn ? store.erwartetesTagesgeld(jahr: ym.jahr, monat: ym.monat) : nil
        Karte(titel: "Kontostände am Monatsende", polsterung: 24) {
            if let e = eintrag, e.abgeschlossen, !bearbeiten {
                HStack(spacing: 10) {
                    Image(systemName: "checkmark.seal.fill")
                        .font(.system(size: 22))
                        .foregroundStyle(Theme.akzentText)
                    Text(e.automatisch ? "Automatisch abgeschlossen" : "Abgeschlossen")
                        .font(.system(size: 14, weight: .semibold))
                }
                standZeile("Girokonto", e.kontostand)
                if ruecklagenkontoAn {
                    standZeile(kontoName, e.tagesgeld)
                }
                if !e.notiz.isEmpty {
                    Text(e.notiz)
                        .font(.system(size: 13))
                        .foregroundStyle(Theme.gedaempft)
                }
                if e.kontostand == nil || (ruecklagenkontoAn && e.tagesgeld == nil) {
                    Text("Trag die fehlenden Stände nach, dann sind Verlauf und Rücklagen-Prüfung vollständig.")
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.gedaempft)
                    Button("Stände nachtragen") { bearbeiten = true }
                        .buttonStyle(.akzent)
                } else {
                    Button("Bearbeiten") { bearbeiten = true }
                        .buttonStyle(.leise)
                }
            } else {
                eingabe(titel: "Girokonto", text: $kontostandText, beispiel: "z. B. 1.250,00")
                if ruecklagenkontoAn {
                    eingabe(titel: kontoName, text: $tagesgeldText, beispiel: "z. B. 3.400,00")
                    if let erwartet, tagesgeldText.isEmpty {
                        HStack {
                            Text("Erwartet laut Plan: \(erwartet.euro)")
                                .font(.system(size: 12))
                                .monospacedDigit()
                                .foregroundStyle(Theme.gedaempft)
                            Spacer()
                            Button("Übernehmen") { tagesgeldText = Zahl.text(erwartet) }
                                .buttonStyle(.plain)
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(Theme.akzentText)
                        }
                    }
                }
                eingabe(titel: "Notiz (optional)", text: $notiz, beispiel: "z. B. Autoreparatur, Urlaub")
                Button {
                    store.schliesseMonat(jahr: ym.jahr, monat: ym.monat,
                                         kontostand: Zahl.wert(kontostandText),
                                         tagesgeld: ruecklagenkontoAn ? Zahl.wert(tagesgeldText) : eintrag?.tagesgeld,
                                         notiz: notiz)
                    bearbeiten = false
                } label: {
                    Text("\(Monate.name(ym.monat)) abschließen")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.akzent)
                .disabled(!gueltig(kontostandText) || !gueltig(tagesgeldText))
                Text("Mehr ist nicht zu tun – die Abbuchungen kennt die App bereits. Vergisst du den Abschluss, erledigt sie ihn nach ein paar Tagen selbst.")
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.leise)
            }
        }
    }

    private func standZeile(_ titel: String, _ wert: Double?) -> some View {
        HStack {
            Text(titel)
                .font(.system(size: 13))
                .foregroundStyle(Theme.gedaempft)
            Spacer()
            Text(wert?.euro ?? "fehlt")
                .font(.system(size: 14, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(wert == nil ? Theme.ruecklagen : Theme.text)
        }
    }

    private func eingabe(titel: String, text: Binding<String>, beispiel: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(titel)
                .font(.system(size: 12))
                .foregroundStyle(Theme.gedaempft)
            TextField(beispiel, text: text)
                .textFieldStyle(.plain)
                .font(.system(size: 14))
                .padding(.horizontal, 12)
                .frame(height: 38)
                .background(Theme.flaeche2, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
    }

    private func gueltig(_ text: String) -> Bool {
        text.trimmingCharacters(in: .whitespaces).isEmpty || Zahl.wert(text) != nil
    }

    private func ladeEingaben() {
        let ym = Monate.verschoben(um: versatz)
        let e = store.eintrag(jahr: ym.jahr, monat: ym.monat)
        kontostandText = e?.kontostand.map { Zahl.text($0) } ?? ""
        tagesgeldText = e?.tagesgeld.map { Zahl.text($0) } ?? ""
        notiz = e?.notiz ?? ""
    }
}

// MARK: - Buchungen des Monats (nur Anzeige)

private struct MonatsBuchungen: View {
    @Environment(Store.self) private var store
    let jahr: Int
    let monat: Int
    let versatz: Int

    var body: some View {
        let buchungen = store.daten.posten.buchungen(jahr: jahr, monat: monat)
        let abgaenge = buchungen.filter { !$0.istEinnahme }
        let erledigt = abgaenge.filter { istErledigt($0) }
        let summeErledigt = erledigt.reduce(0.0) { $0 + $1.betrag }
        let summe = abgaenge.reduce(0.0) { $0 + $1.betrag }

        Karte(polsterung: 18) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Laut Plan abgebucht")
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.gedaempft)
                    Text(summeErledigt.euro)
                        .font(.zahl(30))
                        .monospacedDigit()
                }
                Spacer()
                Text("von \(summe.euro)")
                    .font(.system(size: 13))
                    .monospacedDigit()
                    .foregroundStyle(Theme.gedaempft)
            }
            .padding(.horizontal, 6)
            Fortschrittsbalken(anteil: summe > 0 ? summeErledigt / summe : 0, farbe: Theme.akzentText)
                .padding(.horizontal, 6)
                .padding(.bottom, 4)
            if buchungen.isEmpty {
                LeerHinweis(text: "In diesem Monat sind keine Buchungen geplant.")
                    .padding(.horizontal, 6)
            }
            VStack(spacing: 4) {
                ForEach(buchungen) { b in
                    let fertig = istErledigt(b)
                    HStack(spacing: 12) {
                        Image(systemName: fertig ? "checkmark.circle.fill" : "circle")
                            .font(.system(size: 15))
                            .foregroundStyle(fertig ? Theme.akzentText : Theme.leise)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(b.posten.name)
                                .font(.system(size: 14))
                                .foregroundStyle(fertig ? Theme.gedaempft : Theme.text)
                            Text("\(b.tag.map { "\($0)." } ?? "ohne festen Tag") · \(b.posten.kategorie.kurzTitel)")
                                .font(.system(size: 12))
                                .foregroundStyle(Theme.leise)
                        }
                        Spacer()
                        Text((b.istEinnahme ? "+ " : "") + b.betrag.euro)
                            .font(.system(size: 14, weight: .semibold))
                            .monospacedDigit()
                            .foregroundStyle(b.istEinnahme ? Theme.einnahmen : (fertig ? Theme.gedaempft : Theme.text))
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .oeffnetEditor(fuer: b.posten.id)
                }
            }
        }
    }

    /// Erledigt = Tag ist vorbei (bzw. ganzer Monat in der Vergangenheit).
    private func istErledigt(_ b: Buchung) -> Bool {
        if versatz < 0 { return true }
        if versatz > 0 { return false }
        guard let t = b.tag else { return false }
        return t <= Monate.heute().tag
    }
}
