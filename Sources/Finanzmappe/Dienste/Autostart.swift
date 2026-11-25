import AppKit
import CoreServices
import ServiceManagement

/// Mit Menüleiste startet die Finanzmappe beim Anmelden von selbst – ohne eigenen Schalter.
/// Abschalten geht über den Menüleisten-Schalter oder Systemeinstellungen → Allgemein → Anmeldeobjekte.
@MainActor
enum Autostart {
    /// Gemerkt, ob die App sich schon einmal eingetragen hat. So trägt sie sich nicht wieder ein,
    /// wenn du sie in den Systemeinstellungen herausgenommen hast.
    private static let eingerichtetSchluessel = "autostartEingerichtet"

    static var menueleisteAn: Bool {
        UserDefaults.standard.object(forKey: "menueleisteAn") as? Bool ?? true
    }

    /// Nur eine installierte .app kann sich als Anmeldeobjekt eintragen.
    private static var istInstalliert: Bool {
        Bundle.main.bundleURL.pathExtension == "app"
    }

    /// Beim Start und wenn der Menüleisten-Schalter wechselt.
    static func abgleichen() {
        guard istInstalliert else { return }
        let dienst = SMAppService.mainApp
        let defaults = UserDefaults.standard
        if menueleisteAn {
            guard !defaults.bool(forKey: eingerichtetSchluessel) else { return }
            if dienst.status != .enabled { try? dienst.register() }
            defaults.set(true, forKey: eingerichtetSchluessel)
        } else {
            if dienst.status == .enabled { try? dienst.unregister() }
            defaults.set(false, forKey: eingerichtetSchluessel)
        }
    }

    /// Wurde die App gerade von macOS beim Anmelden gestartet (nicht per Klick)?
    static var gestartetBeimAnmelden: Bool {
        guard let ereignis = NSAppleEventManager.shared().currentAppleEvent,
              ereignis.eventID == kAEOpenApplication else { return false }
        return ereignis.paramDescriptor(forKeyword: AEKeyword(keyAEPropData))?.enumCodeValue == keyAELaunchedAsLogInItem
    }
}

/// Dock-Symbol nur, solange ein Fenster offen ist. Ist alles zu, lebt die App nur in der Menüleiste.
@MainActor
enum DockSymbol {
    /// Hauptfenster, Hilfe und Einstellungen – nicht das kleine Menüleisten-Fenster.
    static func istAppFenster(_ fenster: NSWindow) -> Bool {
        !(fenster is NSPanel) && fenster.styleMask.contains(.titled) && fenster.canBecomeMain
    }

    static func zeigen() {
        guard NSApp.activationPolicy() != .regular else { return }
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
    }

    static func ausblendenWennKeinFenster() {
        guard Autostart.menueleisteAn else { return }
        let offen = NSApp.windows.contains { istAppFenster($0) && $0.isVisible }
        if !offen { NSApp.setActivationPolicy(.accessory) }
    }

    /// Beim Anmelden: Fenster gleich wieder zu, nur die Menüleiste bleibt.
    static func nurMenueleiste() {
        for fenster in NSApp.windows where istAppFenster(fenster) && fenster.isVisible {
            fenster.close()
        }
        NSApp.setActivationPolicy(.accessory)
    }
}
