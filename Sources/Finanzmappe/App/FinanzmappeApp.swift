import SwiftUI
import AppKit

extension Notification.Name {
    static let neuerPosten = Notification.Name("finanzmappe.neuerPosten")
    /// „+“ bzw. ⌘N: im Reiter Ziele ein neues Sparziel, sonst ein neuer Posten.
    static let neuAnlegen = Notification.Name("finanzmappe.neuAnlegen")
    /// Öffnet den Editor für ein neues Sparziel (Ziele-Seite).
    static let neuesZiel = Notification.Name("finanzmappe.neuesZiel")
    /// Öffnet den Editor für einen Posten (object: UUID), egal von wo.
    static let bearbeitePosten = Notification.Name("finanzmappe.bearbeitePosten")
    /// Öffnet den Monatsabschluss (object: Monatsschlüssel „JJJJ-MM“ oder nil = Vormonat).
    static let monatAbschliessen = Notification.Name("finanzmappe.monatAbschliessen")
    /// Wechselt im Hauptfenster in einen Bereich (object: Bereich) – z. B. aus der Menüleiste.
    static let zeigeBereich = Notification.Name("finanzmappe.zeigeBereich")
    /// Öffnet auf „Heute“ das Blatt „Deine Entwicklung“ (früher eigener Reiter Verlauf).
    static let zeigeVerlauf = Notification.Name("finanzmappe.zeigeVerlauf")
    /// Scrollt auf „Heute“ zu den Fälligkeiten (Hinweis-Knöpfe „Fälligkeiten“).
    static let zeigeFaelligkeiten = Notification.Name("finanzmappe.zeigeFaelligkeiten")
    /// Setzt den Cursor ins Eintrag-Feld oben in der Fensterleiste (⌘K).
    static let eintragFokus = Notification.Name("finanzmappe.eintragFokus")
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var beobachter: [NSObjectProtocol] = []

    func applicationDidFinishLaunching(_ notification: Notification) {
        let beimAnmelden = Autostart.gestartetBeimAnmelden
        Autostart.abgleichen()
        if beimAnmelden && Autostart.menueleisteAn {
            // Beim Anmelden nur in der Menüleiste starten – das Fenster öffnest du, wenn du es brauchst.
            DispatchQueue.main.async { DockSymbol.nurMenueleiste() }
        } else {
            NSApp.setActivationPolicy(.regular)
            NSApp.activate(ignoringOtherApps: true)
        }
        // Dock-Symbol nur, solange ein Fenster offen ist.
        let mitte = NotificationCenter.default
        beobachter.append(mitte.addObserver(forName: NSWindow.didBecomeKeyNotification, object: nil, queue: .main) { n in
            MainActor.assumeIsolated {
                guard let fenster = n.object as? NSWindow, DockSymbol.istAppFenster(fenster) else { return }
                DockSymbol.zeigen()
            }
        })
        beobachter.append(mitte.addObserver(forName: NSWindow.willCloseNotification, object: nil, queue: .main) { n in
            MainActor.assumeIsolated {
                guard let fenster = n.object as? NSWindow, DockSymbol.istAppFenster(fenster) else { return }
                // Erst nach dem Schließen zählen, sonst gilt das Fenster noch als offen.
                DispatchQueue.main.async { DockSymbol.ausblendenWennKeinFenster() }
            }
        })
    }

    /// Mit Menüleisten-Symbol läuft die App weiter, wenn das Fenster geschlossen wird.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        let menueleisteAn = UserDefaults.standard.object(forKey: "menueleisteAn") as? Bool ?? true
        return !menueleisteAn
    }
}

@main
struct FinanzmappeApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var store = Store()
    @State private var updater = Updater()
    @AppStorage("menueleisteAn") private var menueleisteAn = true

    static var bearbeitetText: Bool {
        NSApp.keyWindow?.firstResponder is NSText
    }

    var body: some Scene {
        Window("Finanzmappe", id: "haupt") {
            RootView()
                .environment(store)
                .environment(updater)
                .frame(minWidth: 1020, minHeight: 680)
        }
        .windowToolbarStyle(.unified)
        .defaultSize(width: 1300, height: 880)
        .commands {
            CommandGroup(after: .appInfo) {
                Button("Nach Updates suchen …") {
                    Task { await updater.pruefen(manuell: true) }
                }
            }
            CommandGroup(replacing: .undoRedo) {
                // In Textfeldern wirkt ⌘Z wie gewohnt auf den Text, sonst auf die letzte Änderung.
                Button("Rückgängig") {
                    if FinanzmappeApp.bearbeitetText {
                        NSApp.sendAction(Selector(("undo:")), to: nil, from: nil)
                    } else {
                        store.rueckgaengig()
                    }
                }
                .keyboardShortcut("z", modifiers: .command)
                Button("Wiederholen") {
                    if FinanzmappeApp.bearbeitetText {
                        NSApp.sendAction(Selector(("redo:")), to: nil, from: nil)
                    } else {
                        store.wiederholen()
                    }
                }
                .keyboardShortcut("z", modifiers: [.command, .shift])
            }
            CommandGroup(replacing: .newItem) {
                Button("Neu") {
                    NotificationCenter.default.post(name: .neuAnlegen, object: nil)
                }
                .keyboardShortcut("n", modifiers: .command)
                Button("Schnell eintragen …") {
                    NotificationCenter.default.post(name: .eintragFokus, object: nil)
                }
                .keyboardShortcut("k", modifiers: .command)
            }
            CommandGroup(replacing: .help) {
                HilfeMenueKnopf()
            }
            CommandGroup(before: .toolbar) {
                // Reiter per Tastatur wechseln: ⌘1 bis ⌘3.
                ForEach(Array(Bereich.reiter.enumerated()), id: \.element) { i, b in
                    Button(b.titel) {
                        NotificationCenter.default.post(name: .zeigeBereich, object: b)
                    }
                    .keyboardShortcut(KeyEquivalent(Character(String(i + 1))), modifiers: .command)
                }
                Divider()
            }
            CommandGroup(after: .importExport) {
                Button("Kontoauszug einlesen …") {
                    KontoauszugImport.waehlen(store: store)
                }
            }
        }

        Window("Finanzmappe-Hilfe", id: "hilfe") {
            HilfeView()
        }
        .defaultSize(width: 640, height: 760)

        // Einstellungen wie bei jeder Mac-App: eigenes Fenster über das App-Menü bzw. ⌘,.
        Settings {
            DatenView()
                .environment(store)
                .environment(updater)
                .frame(width: 580, height: 680)
        }

        MenuBarExtra(isInserted: $menueleisteAn) {
            MenueleistenView()
                .environment(store)
                .environment(updater)
        } label: {
            MenueleistenSymbol()
                .environment(store)
        }
        .menuBarExtraStyle(.window)
    }
}
