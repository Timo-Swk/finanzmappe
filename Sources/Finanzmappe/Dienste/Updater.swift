import Foundation
import AppKit
import Observation

/// Speichert den GitHub-Lese-Schlüssel in einer nur für dich lesbaren Datei
/// (~/Library/Application Support/Finanzmappe/github-token, Rechte 600).
/// Der Schlüssel darf nur den Code dieses einen privaten Repositorys lesen.
enum TokenSpeicher {
    static var datei: URL {
        URL.applicationSupportDirectory
            .appendingPathComponent("Finanzmappe", isDirectory: true)
            .appendingPathComponent("github-token")
    }

    static func lesen() -> String? {
        guard let s = try? String(contentsOf: datei, encoding: .utf8) else { return nil }
        let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? nil : t
    }

    static func speichern(_ token: String) throws {
        let ordner = datei.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: ordner, withIntermediateDirectories: true)
        try token.trimmingCharacters(in: .whitespacesAndNewlines)
            .write(to: datei, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: datei.path)
    }

    static func loeschen() {
        try? FileManager.default.removeItem(at: datei)
    }
}

/// Entfernt den Zugangsschlüssel, wenn GitHub den Download an einen Speicherserver weiterleitet.
private final class WeiterleitungOhneSchluessel: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest) async -> URLRequest? {
        var neu = request
        if request.url?.host != "api.github.com" {
            neu.setValue(nil, forHTTPHeaderField: "Authorization")
        }
        return neu
    }
}

/// Prüft auf neue Versionen (GitHub-Releases) und installiert sie.
@MainActor
@Observable
final class Updater {
    static let repository = "Timo-Swk/finanzmappe"

    private(set) var pruefend = false
    private(set) var laedt = false
    private(set) var neueVersion: String? = nil
    private(set) var neueNotizen: String = ""
    private(set) var letztePruefung: Date? = nil
    private(set) var meldung: String? = nil
    private(set) var hatSchluessel = TokenSpeicher.lesen() != nil
    /// Version, die vor dem letzten Update installiert war (aufgehoben zum Zurückholen).
    private(set) var vorherigeVersion: String? = Updater.versionDerSicherung()

    @ObservationIgnored private var assetID: Int? = nil

    var updateVerfuegbar: Bool { neueVersion != nil }

    var aktuelleVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "Entwicklung"
    }

    var aktuellerBuild: Int {
        Int(Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "") ?? 0
    }

    /// Nur eine echte .app kann sich selbst ersetzen (nicht beim Start aus Xcode).
    var kannInstallieren: Bool {
        Bundle.main.bundleURL.pathExtension == "app"
    }

    /// Hier hebt jedes Update die bisherige Version auf (wie beim Papierkram-Butler).
    nonisolated static var sicherung: URL {
        URL.applicationSupportDirectory
            .appendingPathComponent("Finanzmappe", isDirectory: true)
            .appendingPathComponent("Vorherige Version.app", isDirectory: true)
    }

    nonisolated private static func versionDerSicherung() -> String? {
        let plist = sicherung.appendingPathComponent("Contents/Info.plist")
        guard let info = NSDictionary(contentsOf: plist) else { return nil }
        return info["CFBundleShortVersionString"] as? String
    }

    private struct Release: Decodable {
        struct Asset: Decodable {
            let id: Int
            let name: String
        }
        let tag_name: String
        let name: String?
        let body: String?
        let assets: [Asset]
    }

    private enum Fehler: LocalizedError {
        case keinSchluessel, http(Int), keineDatei, entpacken

        var errorDescription: String? {
            switch self {
            case .keinSchluessel: return "Es ist noch kein GitHub-Schlüssel hinterlegt."
            case .http(let code):
                if code == 401 || code == 403 { return "GitHub hat den Schlüssel abgelehnt (\(code)). Ist er abgelaufen?" }
                if code == 404 { return "Noch keine Version gefunden (404)." }
                return "GitHub antwortet mit Fehler \(code)."
            case .keineDatei: return "Das Release enthält keine App-Datei."
            case .entpacken: return "Die heruntergeladene App konnte nicht entpackt werden."
            }
        }
    }

    // MARK: Schlüssel

    func schluesselSpeichern(_ token: String) {
        do {
            try TokenSpeicher.speichern(token)
            hatSchluessel = true
            meldung = nil
            Task { await pruefen(manuell: true) }
        } catch {
            meldung = "Schlüssel konnte nicht gespeichert werden: \(error.localizedDescription)"
        }
    }

    func schluesselEntfernen() {
        TokenSpeicher.loeschen()
        hatSchluessel = false
        neueVersion = nil
    }

    // MARK: Prüfen

    /// Beim Start höchstens alle 6 Stunden automatisch prüfen.
    func automatischPruefen() async {
        guard hatSchluessel else { return }
        let letzte = UserDefaults.standard.double(forKey: "letzteUpdatePruefung")
        if Date().timeIntervalSince1970 - letzte < 6 * 3600, neueVersion == nil, letzte > 0 {
            return
        }
        await pruefen(manuell: false)
    }

    func pruefen(manuell: Bool) async {
        guard !pruefend else { return }
        guard let token = TokenSpeicher.lesen() else {
            if manuell { meldung = Fehler.keinSchluessel.errorDescription }
            return
        }
        pruefend = true
        defer { pruefend = false }
        do {
            var anfrage = URLRequest(url: URL(string: "https://api.github.com/repos/\(Updater.repository)/releases/latest")!)
            anfrage.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
            anfrage.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
            let (data, antwort) = try await URLSession.shared.data(for: anfrage)
            let code = (antwort as? HTTPURLResponse)?.statusCode ?? 0
            guard code == 200 else { throw Fehler.http(code) }
            let release = try JSONDecoder().decode(Release.self, from: data)
            let build = Int(release.tag_name.split(separator: "-").last ?? "") ?? 0
            letztePruefung = Date()
            UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: "letzteUpdatePruefung")
            if build > aktuellerBuild, let asset = release.assets.first(where: { $0.name.hasSuffix(".zip") }) {
                neueVersion = release.name ?? release.tag_name
                neueNotizen = release.body ?? ""
                assetID = asset.id
                meldung = nil
            } else {
                neueVersion = nil
                assetID = nil
                meldung = manuell ? "Du hast die neueste Version (\(aktuelleVersion))." : nil
            }
        } catch {
            if manuell { meldung = error.localizedDescription }
        }
    }

    // MARK: Installieren

    func installieren() async {
        guard let id = assetID, let token = TokenSpeicher.lesen() else { return }
        guard kannInstallieren else {
            meldung = "Updates lassen sich nur in der installierten App einspielen, nicht beim Start aus Xcode."
            return
        }
        laedt = true
        defer { laedt = false }
        do {
            var anfrage = URLRequest(url: URL(string: "https://api.github.com/repos/\(Updater.repository)/releases/assets/\(id)")!)
            anfrage.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
            anfrage.setValue("application/octet-stream", forHTTPHeaderField: "Accept")
            let (temp, antwort) = try await URLSession.shared.download(for: anfrage, delegate: WeiterleitungOhneSchluessel())
            let code = (antwort as? HTTPURLResponse)?.statusCode ?? 0
            guard code == 200 else { throw Fehler.http(code) }

            let fm = FileManager.default
            let arbeit = fm.temporaryDirectory.appendingPathComponent("finanzmappe-update-\(UUID().uuidString)")
            try fm.createDirectory(at: arbeit, withIntermediateDirectories: true)
            let zip = arbeit.appendingPathComponent("Finanzmappe.zip")
            try fm.moveItem(at: temp, to: zip)

            let entpacken = Process()
            entpacken.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
            entpacken.arguments = ["-x", "-k", zip.path, arbeit.path]
            try entpacken.run()
            entpacken.waitUntilExit()
            let neu = arbeit.appendingPathComponent("Finanzmappe.app")
            guard entpacken.terminationStatus == 0, fm.fileExists(atPath: neu.path) else { throw Fehler.entpacken }

            // Die bisherige Version wird aufgehoben statt gelöscht – so lässt sie sich zurückholen.
            let ziel = Bundle.main.bundleURL.path
            let alt = Updater.sicherung.path
            try nachDemBeenden("""
            mkdir -p "\(Updater.sicherung.deletingLastPathComponent().path)"
            rm -rf "\(alt)"
            mv "\(ziel)" "\(alt)" 2>/dev/null || rm -rf "\(ziel)"
            mv "\(neu.path)" "\(ziel)"
            xattr -dr com.apple.quarantine "\(ziel)" 2>/dev/null
            open "\(ziel)"
            rm -rf "\(arbeit.path)"
            """)
        } catch {
            meldung = "Update fehlgeschlagen: \(error.localizedDescription)"
        }
    }

    // MARK: Zurück zur vorherigen Version

    /// Setzt die aufgehobene Version wieder ein und startet sie. Die Daten bleiben, wie sie sind.
    func vorherigeWiederherstellen() {
        guard kannInstallieren, vorherigeVersion != nil else { return }
        let ziel = Bundle.main.bundleURL.path
        let alt = Updater.sicherung.path
        do {
            // Erst tauschen, wenn alles klappt – sonst bleibt die jetzige Version stehen.
            try nachDemBeenden("""
            rm -rf "\(ziel).weg"
            if mv "\(ziel)" "\(ziel).weg" && mv "\(alt)" "\(ziel)"; then
                rm -rf "\(ziel).weg"
            else
                [ -d "\(ziel)" ] || mv "\(ziel).weg" "\(ziel)"
            fi
            xattr -dr com.apple.quarantine "\(ziel)" 2>/dev/null
            open "\(ziel)"
            """)
        } catch {
            meldung = "Zurückholen fehlgeschlagen: \(error.localizedDescription)"
        }
    }

    /// Führt ein kleines Skript aus, sobald die App beendet ist, und beendet sie.
    private func nachDemBeenden(_ befehle: String) throws {
        let pid = ProcessInfo.processInfo.processIdentifier
        let skript = """
        #!/bin/sh
        while kill -0 \(pid) 2>/dev/null; do sleep 0.3; done
        \(befehle)
        """
        let skriptDatei = FileManager.default.temporaryDirectory.appendingPathComponent("finanzmappe-update.sh")
        try skript.write(to: skriptDatei, atomically: true, encoding: .utf8)
        let start = Process()
        start.executableURL = URL(fileURLWithPath: "/bin/sh")
        start.arguments = [skriptDatei.path]
        try start.run()
        NSApp.terminate(nil)
    }
}
