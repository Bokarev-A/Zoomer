import SwiftUI

// LSUIElement=true: приложение живёт только в menu bar.
// Вся UI-логика управляется AppDelegate через NSStatusItem и NSWindow.
@main
struct ZoomQuickMeetingApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate

    var body: some Scene {
        // Settings-сцена недоступна при LSUIElement=true (нет app menu),
        // поэтому окно настроек открывается вручную из AppDelegate.
        Settings { EmptyView() }
    }
}
