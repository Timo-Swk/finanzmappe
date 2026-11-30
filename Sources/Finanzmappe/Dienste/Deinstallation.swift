import AppKit
import ServiceManagement
import UserNotifications

/// Führt ein kleines Shell-Skript aus, sobald die App beendet ist, und beendet sie (Update, Zurückholen, Deinstallieren).
@MainActor
enum NachDemBeenden {
    static func ausfuehren(_ befehle: String, name: String) throws {
        let pid = ProcessInfo.processInfo.processIdentifier
        let skript = """
        #!/bin/sh
        while kill -0 \(pid) 2>/dev/null; do sleep 0.3; done
        \(befehle)
        """
        let datei = FileManager.default.temporaryDirectory.appendingPathComponent("finanzmappe-\(name).sh")
        try skript.write(to: datei, atomically: true, encoding: .utf8)
        let start = Process()
        start.executableURL = URL(fileURLWithPath: "/bin/sh")
        start.arguments = [datei.path]
        try start.run()
        NSApp.terminate(nil)
    }
}

/// „Finanzmappe restlos deinstallieren …“: entfernt die App und alles, was zu ihr gehört.
/// Deine Finanzdaten (Datei + Sicherungen) bleiben, außer du wählst ausdrücklich, sie mitzulöschen.
/// Dasselbe macht `scripts/Finanzmappe deinstallieren.command`.
@MainActor
enum Deinstallation {
    static var moeglich: Bool {
        Bundle.main.bundleURL.pathExtension == "app"
    }

    static func ausfuehren(datenOrdner: URL, mitDaten: Bool) throws {
        guard moeglich else { return }
        let bundleID = Bundle.main.bundleIdentifier ?? "de.privat.finanzmappe"
        if Bundle.main.bundleIdentifier != nil {
            let mitte = UNUserNotificationCenter.current()
            mitte.removeAllPendingNotificationRequests()
            mitte.removeAllDeliveredNotifications()
        }
        if SMAppService.mainApp.status == .enabled { try? SMAppService.mainApp.unregister() }

        let app = Bundle.main.bundleURL.path
        let support = URL.applicationSupportDirectory.appendingPathComponent("Finanzmappe", isDirectory: true).path
        var befehle = """
        rm -rf "\(app)" "\(app).weg"
        "\(Updater.lsregister)" -u "\(Updater.alteSicherung.path)" >/dev/null 2>&1
        rm -rf "\(support)"
        defaults delete \(bundleID) >/dev/null 2>&1
        rm -f "$HOME/Library/Preferences/\(bundleID).plist"
        rm -rf "$HOME/Library/Caches/\(bundleID)" "$HOME/Library/HTTPStorages/\(bundleID)" "$HOME/Library/HTTPStorages/\(bundleID).binarycookies"
        rm -rf "$HOME/Library/Saved Application State/\(bundleID).savedState"
        tccutil reset All \(bundleID) >/dev/null 2>&1
        launchctl remove \(bundleID) >/dev/null 2>&1
        """
        if mitDaten {
            // Nur die eigene Datei und die eigenen Sicherungen – der Ordner selbst nur, wenn er danach leer ist.
            let ordner = datenOrdner.path
            befehle += """

            rm -f "\(ordner)/\(Store.dateiname)"
            rm -rf "\(ordner)/Sicherungen"
            rm -f "\(ordner)/.DS_Store"
            rmdir "\(ordner)" 2>/dev/null
            """
        }
        try NachDemBeenden.ausfuehren(befehle, name: "deinstallieren")
    }
}
