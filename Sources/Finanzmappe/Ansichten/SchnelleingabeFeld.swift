import SwiftUI

/// Eine Zeile tippen, Enter – fertig. Darunter steht beim Tippen, was die App verstanden hat.
/// Fehlt etwas (z. B. der Betrag), geht es mit Enter im Editor weiter.
struct SchnelleingabeFeld: View {
    @Binding var text: String
    /// Kleine Variante fürs Menüleisten-Fenster.
    var kompakt = false
    /// Cursor beim Öffnen gleich ins Feld setzen.
    var autofokus = true
    /// Name und Betrag erkannt: direkt anlegen.
    let fertig: (Posten) -> Void
    /// Etwas fehlt: im Editor weitermachen.
    let unvollstaendig: (Posten) -> Void
    @FocusState private var fokus: Bool

    var body: some View {
        let ergebnis = Schnelleingabe.verstehe(text)
        VStack(alignment: .leading, spacing: 5) {
            feld
            if let e = ergebnis {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Image(systemName: e.vollstaendig ? "return" : "square.and.pencil")
                    Text(e.vollstaendig ? e.beschreibung
                         : e.beschreibung + (e.betragErkannt && e.fehltZweck ? " – Enter fragt noch: Wofür?" : " – Enter öffnet den Editor"))
                        .fixedSize(horizontal: false, vertical: true)
                }
                .font(.system(size: 11))
                .foregroundStyle(e.vollstaendig ? Theme.akzentText : Theme.gedaempft)
            }
        }
        .onAppear { if autofokus { fokus = true } }
    }

    @ViewBuilder private var feld: some View {
        let f = TextField("Schnelleingabe", text: $text, prompt: Text("z. B. Netflix 13,99 monatlich am 15."))
            .font(.system(size: kompakt ? 13 : 14))
            .focused($fokus)
            .onSubmit { absenden() }
        if kompakt {
            f.textFieldStyle(.roundedBorder)
        } else {
            f
        }
    }

    private func absenden() {
        guard let e = Schnelleingabe.verstehe(text) else { return }
        if e.vollstaendig { fertig(e.posten) } else { unvollstaendig(e.posten) }
        text = ""
    }
}
