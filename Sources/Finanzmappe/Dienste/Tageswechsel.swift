import SwiftUI
import AppKit
import Combine

/// Hält „heute“ aktuell: Beim Tageswechsel, nach dem Aufwachen aus dem Ruhezustand, wenn die Uhr umgestellt wird
/// und wenn die App wieder nach vorn kommt, prüft der Store den Tag (`Store.tagPruefen`).
/// Hängt am Hauptfenster und am Menüleisten-Symbol – so sind beide immer gleich aktuell.
private struct Tagesaktuell: ViewModifier {
    @Environment(Store.self) private var store

    func body(content: Content) -> some View {
        content
            .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged).receive(on: RunLoop.main)) { _ in
                store.tagPruefen()
            }
            .onReceive(NotificationCenter.default.publisher(for: .NSSystemClockDidChange).receive(on: RunLoop.main)) { _ in
                store.tagPruefen()
            }
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
                store.tagPruefen()
            }
            .onReceive(NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didWakeNotification).receive(on: RunLoop.main)) { _ in
                store.tagPruefen()
            }
    }
}

extension View {
    func tagesaktuell() -> some View {
        modifier(Tagesaktuell())
    }
}
