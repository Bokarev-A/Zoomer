import SwiftUI
import ServiceManagement

// MARK: - Навигация

private enum SettingsSection: CaseIterable, Identifiable {
    case account, meeting, format, setup, about

    var id: Self { self }

    var label: String {
        switch self {
        case .account: return "Учётная запись"
        case .meeting: return "Встреча"
        case .format:  return "Формат вставки"
        case .setup:   return "Активация"
        case .about:   return "О программе"
        }
    }

    var icon: String {
        switch self {
        case .account: return "person.circle"
        case .meeting: return "video"
        case .format:  return "text.alignleft"
        case .setup:   return "gear.badge.checkmark"
        case .about:   return "info.circle"
        }
    }
}

// MARK: - Root

struct SettingsView: View {
    @State private var selection: SettingsSection = .account

    var body: some View {
        HStack(spacing: 0) {
            // Сайдбар — всегда виден, без кнопки скрытия
            sidebar
            Divider()
            // Контент
            detail
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(width: 800, height: 600)
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 2) {
            ForEach(SettingsSection.allCases) { section in
                SidebarItem(
                    label: section.label,
                    icon: section.icon,
                    isSelected: selection == section
                ) { selection = section }
            }
            Spacer()
        }
        .padding(8)
        .frame(width: 200)
        .background(Color(NSColor.controlBackgroundColor))
    }

    @ViewBuilder
    private var detail: some View {
        switch selection {
        case .account: AccountTab()
        case .meeting: MeetingTab()
        case .format:  FormatTab()
        case .setup:   ServiceSetupView()
        case .about:   AboutTab()
        }
    }
}

private struct SidebarItem: View {
    let label: String
    let icon: String
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label(label, systemImage: icon)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(
                    isSelected ? Color.accentColor : Color.clear,
                    in: RoundedRectangle(cornerRadius: 6)
                )
                .foregroundStyle(isSelected ? .white : .primary)
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Учётная запись

private struct AccountTab: View {
    @ObservedObject private var oauthManager = OAuthManager.shared
    @AppStorage(AppConstants.clientIDOverrideKey) private var clientIDOverride = ""
    @State private var profile: ZoomUserProfile?
    @State private var isLoadingProfile = false
    @State private var profileError: String?
    @State private var showDeveloperSettings = false
    @State private var launchAtLogin = (SMAppService.mainApp.status == .enabled)
    @State private var launchAtLoginError: String?

    var body: some View {
        Form {
            Section("Zoom аккаунт") {
                if oauthManager.isAuthenticated {
                    profileRow
                    Button("Выйти из аккаунта", role: .destructive) {
                        oauthManager.logout()
                        profile = nil
                        profileError = nil
                    }
                } else {
                    Text("Вы не авторизованы").foregroundStyle(.secondary)
                    Button("Войти в Zoom") {
                        Task { try? await oauthManager.startOAuthFlow() }
                    }
                    .buttonStyle(.borderedProminent)
                }
            }

            Section {
                Toggle("Запускать при входе в систему", isOn: $launchAtLogin)
                    .onChange(of: launchAtLogin) { enabled in
                        setLaunchAtLogin(enabled)
                    }
                if let err = launchAtLoginError {
                    Text(err).font(.caption).foregroundStyle(.orange)
                }
                if SMAppService.mainApp.status == .requiresApproval {
                    HStack {
                        Text("Требуется разрешение в Настройках")
                            .font(.caption).foregroundStyle(.secondary)
                        Button("Открыть") {
                            SMAppService.openSystemSettingsLoginItems()
                        }
                        .font(.caption)
                        .buttonStyle(.borderless)
                    }
                }
            } header: {
                Text("Приложение")
            }

            // Скрытый раздел для разработчиков / форков
            Section {
                DisclosureGroup("Для разработчиков", isExpanded: $showDeveloperSettings) {
                    LabeledContent("Client ID override") {
                        TextField(AppConstants.zoomClientID, text: $clientIDOverride)
                            .textFieldStyle(.roundedBorder)
                            .frame(width: 220)
                            .font(.system(.body, design: .monospaced))
                    }
                    Text("Оставьте пустым чтобы использовать встроенный Client ID. Нужно только при форке проекта.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        .formStyle(.grouped)
        .task(id: oauthManager.isAuthenticated) { await loadProfile() }
    }

    private func setLaunchAtLogin(_ enabled: Bool) {
        launchAtLoginError = nil
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            launchAtLogin = (SMAppService.mainApp.status == .enabled)
        } catch {
            launchAtLoginError = error.localizedDescription
            launchAtLogin = (SMAppService.mainApp.status == .enabled)
        }
    }

    @ViewBuilder
    private var profileRow: some View {
        if isLoadingProfile {
            LabeledContent("Профиль") { ProgressView().controlSize(.small) }
        } else if let profile {
            LabeledContent("Имя",   value: profile.fullName)
            LabeledContent("Email", value: profile.email)
        } else {
            LabeledContent("Статус", value: "Авторизован")
            if let err = profileError {
                VStack(alignment: .leading, spacing: 4) {
                    Text(err).font(.caption).foregroundStyle(.orange)
                    if err.contains("401") || err.contains("403") {
                        Text("Добавьте scope user:read:user в Zoom App и войдите повторно")
                            .font(.caption2).foregroundStyle(.secondary)
                    }
                }
            }
        }
    }

    private func loadProfile() async {
        guard oauthManager.isAuthenticated else { return }
        isLoadingProfile = true
        defer { isLoadingProfile = false }
        do {
            profile = try await ZoomAPIClient.shared.getUserProfile()
            profileError = nil
        } catch {
            profileError = error.localizedDescription
        }
    }
}

// MARK: - Параметры встречи

private struct MeetingTab: View {
    @AppStorage("meeting_topic")    private var meetingTopic  = "Быстрая встреча"
    @AppStorage("join_before_host") private var joinBeforeHost = true
    @AppStorage("waiting_room")     private var waitingRoom   = false
    @AppStorage("require_password") private var requirePassword = false

    var body: some View {
        Form {
            Section("Название") {
                TextField("Тема по умолчанию", text: $meetingTopic)
                    .textFieldStyle(.roundedBorder)
            }
            Section {
                Toggle("Разрешить присоединение до хоста", isOn: $joinBeforeHost)
                    .onChange(of: joinBeforeHost) { newValue in
                        if newValue { waitingRoom = false }
                    }
                Toggle("Зал ожидания", isOn: $waitingRoom)
                    .onChange(of: waitingRoom) { newValue in
                        if newValue { joinBeforeHost = false }
                    }
                Toggle("Требовать пароль", isOn: $requirePassword)
            } header: {
                Text("Безопасность")
            } footer: {
                Text(joinBeforeHost && waitingRoom
                     ? "Зал ожидания и присоединение до хоста несовместимы в Zoom"
                     : "Зал ожидания и «присоединение до хоста» взаимоисключают друг друга")
                .foregroundStyle(joinBeforeHost && waitingRoom ? .red : .secondary)
            }
        }
        .formStyle(.grouped)
    }
}

// MARK: - Формат вставки

private struct FormatTab: View {
    @AppStorage("insert_format") private var insertFormat = "{join_url}"

    private let exampleURL      = "https://zoom.us/j/123456789?pwd=abc"
    private let exampleID       = "123 456 789"
    private let examplePassword = "abc123"

    private var presets: [(String, String)] {
        [
            (String(localized: "Только ссылка"), "{join_url}"),
            (String(localized: "Ссылка + пароль"),
             String(localized: "Zoom: {join_url}\nПароль: {password}")),
            (String(localized: "Полный формат"),
             String(localized: "Zoom-конференция: {join_url}\nID: {meeting_id}\nПароль: {password}"))
        ]
    }

    var preview: String {
        insertFormat
            .replacingOccurrences(of: "{join_url}",   with: exampleURL)
            .replacingOccurrences(of: "{meeting_id}", with: exampleID)
            .replacingOccurrences(of: "{password}",   with: examplePassword)
    }

    var body: some View {
        Form {
            presetsSection
            customSection
            previewSection
        }
        .formStyle(.grouped)
    }

    private var presetsSection: some View {
        Section("Готовые шаблоны") {
            ForEach(presets, id: \.0) { name, template in
                presetRow(name: name, template: template)
            }
        }
    }

    private func presetRow(name: String, template: String) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(name).fontWeight(.medium)
                Text(template)
                    .font(.system(.caption, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
            Spacer()
            if insertFormat == template {
                Image(systemName: "checkmark").foregroundColor(.accentColor)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { insertFormat = template }
    }

    private var customSection: some View {
        Section("Свой шаблон") {
            TextEditor(text: $insertFormat)
                .font(.system(.body, design: .monospaced))
                .frame(height: 56)
                .scrollContentBackground(.hidden)
            Text("Переменные: {join_url} · {meeting_id} · {password}")
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    private var previewSection: some View {
        Section("Предпросмотр") {
            Text(preview)
                .font(.system(.callout, design: .monospaced))
                .foregroundStyle(.secondary)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

// MARK: - О программе

private struct AboutTab: View {
    var body: some View {
        VStack(spacing: 20) {
            Image(systemName: "video.circle.fill")
                .font(.system(size: 52))
                .foregroundStyle(.blue)

            VStack(spacing: 4) {
                Text("Zoom Quick Meeting").font(.title2).bold()
                Text("Версия \(appVersion)").foregroundStyle(.secondary)
            }

            Divider().frame(width: 180)

            HStack(spacing: 24) {
                Link(destination: URL(string: "https://github.com/bokarev/zoom-quick-meeting")!) {
                    Label("GitHub", systemImage: "chevron.left.forwardslash.chevron.right")
                }
                Link(destination: URL(string: "https://developers.zoom.us/docs/api/")!) {
                    Label("Zoom API", systemImage: "doc.text")
                }
            }
            .buttonStyle(.borderless)

            Text("Лицензия MIT · Токены хранятся только в Keychain")
                .font(.caption).foregroundStyle(.tertiary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding()
    }

    private var appVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
    }
}
