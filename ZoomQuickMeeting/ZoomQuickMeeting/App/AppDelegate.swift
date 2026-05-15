import AppKit
import SwiftUI
import UserNotifications

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem?
    private var settingsWindow: NSWindow?
    private var isCreatingMeeting = false {
        didSet { updateMenuBarIcon() }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        setupMenuBar()
        requestNotificationPermission()
        NSApp.servicesProvider = self
        NSUpdateDynamicServices()

        // Открываем онбординг при первом запуске или если токен сброшен.
        // Без авторизации приложение бесполезно — не ждём пока пользователь
        // сам найдёт пункт меню «Войти в Zoom».
        if !OAuthManager.shared.isAuthenticated {
            openSettings()
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag { openSettings() }
        return true
    }

    // MARK: - NSService handler
    //
    // macOS вызывает метод СИНХРОННО и читает pboard сразу после возврата.
    // RunLoop.run() позволяет обрабатывать продолжения async Task без deadlock.

    @objc func createZoomMeeting(
        _ pboard: NSPasteboard,
        userData: String,
        error: AutoreleasingUnsafeMutablePointer<NSString?>
    ) {
        guard OAuthManager.shared.isAuthenticated else {
            error.pointee = L("Zoom Quick Meeting: требуется авторизация") as NSString
            openSettings()
            return
        }

        let topic = UserDefaults.standard.string(forKey: "meeting_topic") ?? L("Быстрая встреча")
        let joinBeforeHost = UserDefaults.standard.bool(forKey: "join_before_host")
        let waitingRoom = UserDefaults.standard.bool(forKey: "waiting_room")
        let insertFormat = UserDefaults.standard.string(forKey: "insert_format") ?? "{join_url}"

        var resultText: String?
        var serviceError: Error?
        var isDone = false

        isCreatingMeeting = true
        Task { @MainActor in
            defer { isCreatingMeeting = false }
            do {
                let meeting = try await ZoomAPIClient.shared.createMeeting(
                    topic: topic,
                    joinBeforeHost: joinBeforeHost,
                    waitingRoom: waitingRoom
                )
                resultText = applyFormat(insertFormat, meeting: meeting)
            } catch {
                serviceError = error
            }
            isDone = true
        }

        let deadline = Date(timeIntervalSinceNow: 25)
        while !isDone && Date() < deadline {
            RunLoop.current.run(mode: .default, before: Date(timeIntervalSinceNow: 0.05))
        }

        if let text = resultText {
            pboard.clearContents()
            pboard.setString(text, forType: .string)
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(text, forType: .string)
            notify(title: L("Zoom-встреча создана"), body: text)
        } else if let err = serviceError {
            error.pointee = err.localizedDescription as NSString
            ErrorHandler.shared.handle(err, openSettingsIfNeeded: openSettings)
        } else {
            error.pointee = L("Превышено время ожидания ответа от Zoom") as NSString
            notify(title: "Zoom Quick Meeting", body: L("Превышено время ожидания ответа от Zoom"))
        }
    }

    // MARK: - Menu Bar

    private func setupMenuBar() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        updateMenuBarIcon()
        rebuildMenu()
    }

    private func updateMenuBarIcon() {
        let name = isCreatingMeeting ? "arrow.triangle.2.circlepath" : "video.circle"
        statusItem?.button?.image = NSImage(
            systemSymbolName: name,
            accessibilityDescription: "Zoom Quick Meeting"
        )
    }

    private func rebuildMenu() {
        let menu = NSMenu()

        let createItem = NSMenuItem(
            title: L("Создать встречу"),
            action: #selector(quickCreateMeeting),
            keyEquivalent: ""
        )
        createItem.target = self
        createItem.isEnabled = OAuthManager.shared.isAuthenticated && !isCreatingMeeting
        menu.addItem(createItem)

        menu.addItem(.separator())

        let settingsItem = NSMenuItem(
            title: L("Настройки…"),
            action: #selector(openSettings),
            keyEquivalent: ","
        )
        settingsItem.target = self
        menu.addItem(settingsItem)

        menu.addItem(.separator())

        let authItem: NSMenuItem
        if OAuthManager.shared.isAuthenticated {
            authItem = NSMenuItem(
                title: L("Выйти из Zoom"),
                action: #selector(logoutAction),
                keyEquivalent: ""
            )
        } else {
            authItem = NSMenuItem(
                title: L("Войти в Zoom…"),
                action: #selector(openSettings),
                keyEquivalent: ""
            )
        }
        authItem.target = self
        menu.addItem(authItem)

        menu.addItem(.separator())

        let quitItem = NSMenuItem(
            title: L("Выйти из приложения"),
            action: #selector(NSApplication.terminate(_:)),
            keyEquivalent: "q"
        )
        quitItem.keyEquivalentModifierMask = .command
        menu.addItem(quitItem)

        statusItem?.menu = menu
    }

    @objc private func quickCreateMeeting() {
        guard !isCreatingMeeting else { return }

        let topic = UserDefaults.standard.string(forKey: "meeting_topic") ?? L("Быстрая встреча")
        let joinBeforeHost = UserDefaults.standard.bool(forKey: "join_before_host")
        let waitingRoom = UserDefaults.standard.bool(forKey: "waiting_room")
        let insertFormat = UserDefaults.standard.string(forKey: "insert_format") ?? "{join_url}"

        isCreatingMeeting = true
        Task { @MainActor in
            defer { isCreatingMeeting = false }
            do {
                let meeting = try await ZoomAPIClient.shared.createMeeting(
                    topic: topic,
                    joinBeforeHost: joinBeforeHost,
                    waitingRoom: waitingRoom
                )
                let text = applyFormat(insertFormat, meeting: meeting)
                TextInsertionService.shared.insert(text)
                notify(title: L("Zoom-встреча создана"), body: meeting.joinURL)
            } catch {
                ErrorHandler.shared.handle(error, openSettingsIfNeeded: openSettings)
            }
        }
    }

    @objc private func logoutAction() {
        OAuthManager.shared.logout()
        rebuildMenu()
    }

    @objc func openSettings() {
        if let window = settingsWindow, window.isVisible {
            window.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }

        let view = OAuthManager.shared.isAuthenticated
            ? AnyView(SettingsView())
            : AnyView(OnboardingView())

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 800, height: 600),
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

        NotificationCenter.default.addObserver(
            forName: NSWindow.willCloseNotification,
            object: window,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.rebuildMenu() }
        }
    }

    // MARK: - Helpers

    private func applyFormat(_ format: String, meeting: ZoomMeeting) -> String {
        format
            .replacingOccurrences(of: "{join_url}", with: meeting.joinURL)
            .replacingOccurrences(of: "{meeting_id}", with: "\(meeting.id)")
            .replacingOccurrences(of: "{password}", with: meeting.password ?? "")
    }

    private func requestNotificationPermission() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    private func notify(title: String, body: String) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        UNUserNotificationCenter.current().add(
            UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
        )
    }

    private func L(_ key: String) -> String {
        NSLocalizedString(key, comment: "")
    }
}
