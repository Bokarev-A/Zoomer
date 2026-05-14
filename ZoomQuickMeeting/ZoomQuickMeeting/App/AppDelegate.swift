import AppKit
import SwiftUI
import UserNotifications

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem?
    private var settingsWindow: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        setupMenuBar()
        requestNotificationPermission()
        NSApp.servicesProvider = self
        NSUpdateDynamicServices()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag { openSettings() }
        return true
    }

    // MARK: - NSService handler

    @objc func createZoomMeeting(
        _ pboard: NSPasteboard,
        userData: String,
        error: AutoreleasingUnsafeMutablePointer<NSString?>
    ) {
        let topic = UserDefaults.standard.string(forKey: "meeting_topic") ?? "Быстрая встреча"
        let joinBeforeHost = UserDefaults.standard.bool(forKey: "join_before_host")
        let waitingRoom = UserDefaults.standard.bool(forKey: "waiting_room")
        let insertFormat = UserDefaults.standard.string(forKey: "insert_format") ?? "{join_url}"

        Task { @MainActor in
            do {
                let meeting = try await ZoomAPIClient.shared.createMeeting(
                    topic: topic,
                    joinBeforeHost: joinBeforeHost,
                    waitingRoom: waitingRoom
                )

                let text = insertFormat
                    .replacingOccurrences(of: "{join_url}", with: meeting.joinURL)
                    .replacingOccurrences(of: "{meeting_id}", with: "\(meeting.id)")
                    .replacingOccurrences(of: "{password}", with: meeting.password ?? "")

                pboard.clearContents()
                pboard.setString(text, forType: .string)
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(text, forType: .string)

                showNotification(title: "Встреча создана", body: meeting.joinURL)
            } catch OAuthError.noTokenStored, OAuthError.sessionExpired, KeychainError.itemNotFound {
                openSettings()
            } catch {
                showAlert(title: "Ошибка", message: error.localizedDescription)
            }
        }
    }

    // MARK: - Menu Bar

    private func setupMenuBar() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem?.button?.image = NSImage(systemSymbolName: "video.circle", accessibilityDescription: "Zoom Quick Meeting")

        let menu = NSMenu()
        menu.addItem(withTitle: "Создать встречу", action: #selector(quickCreateMeeting), keyEquivalent: "")
        menu.addItem(.separator())
        menu.addItem(withTitle: "Настройки…", action: #selector(openSettings), keyEquivalent: ",")
        menu.addItem(.separator())
        menu.addItem(withTitle: "Выйти", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")

        menu.items.forEach { $0.target = self }
        statusItem?.menu = menu
    }

    @objc private func quickCreateMeeting() {
        let topic = UserDefaults.standard.string(forKey: "meeting_topic") ?? "Быстрая встреча"
        let joinBeforeHost = UserDefaults.standard.bool(forKey: "join_before_host")
        let waitingRoom = UserDefaults.standard.bool(forKey: "waiting_room")

        Task { @MainActor in
            do {
                let meeting = try await ZoomAPIClient.shared.createMeeting(
                    topic: topic,
                    joinBeforeHost: joinBeforeHost,
                    waitingRoom: waitingRoom
                )
                TextInsertionService.shared.insert(meeting.joinURL)
                showNotification(title: "Встреча создана", body: meeting.joinURL)
            } catch {
                showAlert(title: "Ошибка", message: error.localizedDescription)
            }
        }
    }

    @objc func openSettings() {
        if let window = settingsWindow {
            window.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }

        let view = OAuthManager.shared.isAuthenticated
            ? AnyView(SettingsView())
            : AnyView(OnboardingView())

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 480, height: 360),
            styleMask: [.titled, .closable, .miniaturizable],
            backing: .buffered,
            defer: false
        )
        window.title = "Zoom Quick Meeting"
        window.center()
        window.contentView = NSHostingView(rootView: view)
        window.isReleasedWhenClosed = false
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        settingsWindow = window
    }

    // MARK: - Helpers

    private func requestNotificationPermission() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    private func showNotification(title: String, body: String) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        let request = UNNotificationRequest(
            identifier: UUID().uuidString,
            content: content,
            trigger: nil
        )
        UNUserNotificationCenter.current().add(request)
    }

    private func showAlert(title: String, message: String) {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = message
        alert.alertStyle = .warning
        alert.runModal()
    }
}
