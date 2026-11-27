import AppKit

/// Hält „heute“ aktuell: Beim Tageswechsel, nach dem Aufwachen aus dem Ruhezustand, wenn die Uhr umgestellt wird
/// und wenn die App wieder nach vorn kommt, prüft der Store den Tag (`Store.tagPruefen`). Ansichten, die
/// `tagesStand` lesen (Hauptfenster, Menüleisten-Symbol und -Fenster), rechnen dann von selbst neu.
///
/// Bewusst im Store und nicht als Modifier an den Ansichten: Am Menüleisten-Symbol ließ ein eigener Modifier
/// das Symbol unsichtbar werden (3.2.0, 27.11.2026) – das Etikett dort verträgt nur schlichten Text.
extension Store {
    func tagesBeobachtungStarten() -> [NSObjectProtocol] {
        let pruefen: @Sendable (Notification) -> Void = { [weak self] _ in self?.tagPruefen() }
        let mitte = NotificationCenter.default
        return [
            mitte.addObserver(forName: .NSCalendarDayChanged, object: nil, queue: .main, using: pruefen),
            mitte.addObserver(forName: .NSSystemClockDidChange, object: nil, queue: .main, using: pruefen),
            // = NSApplication.didBecomeActiveNotification (als Name, damit der Store nicht an den Hauptthread gebunden sein muss)
            mitte.addObserver(forName: Notification.Name("NSApplicationDidBecomeActiveNotification"), object: nil, queue: .main, using: pruefen),
            NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil,
                                                              queue: .main, using: pruefen),
        ]
    }
}
