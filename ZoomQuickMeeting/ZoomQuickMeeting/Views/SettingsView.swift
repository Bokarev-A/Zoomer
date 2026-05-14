import SwiftUI

struct SettingsView: View {
    @ObservedObject private var oauthManager = OAuthManager.shared

    var body: some View {
        TabView {
            AccountTab()
                .tabItem { Label("Учётная запись", systemImage: "person.circle") }

            MeetingTab()
                .tabItem { Label("Параметры встречи", systemImage: "video") }

            FormatTab()
                .tabItem { Label("Формат вставки", systemImage: "text.alignleft") }

            AboutTab()
                .tabItem { Label("О программе", systemImage: "info.circle") }
        }
        .frame(width: 520, height: 340)
    }
}

// MARK: - Вкладка «Учётная запись»

private struct AccountTab: View {
    @ObservedObject private var oauthManager = OAuthManager.shared
    @AppStorage("zoom_client_id") private var clientID = "bqjf4_eHQbygxHABAHgwOQ"
    @State private var profile: ZoomUserProfile?
    @State private var isLoadingProfile = false
    @State private var profileError: String?

    var body: some View {
        Form {
            Section("Zoom аккаунт") {
                if oauthManager.isAuthenticated {
                    profileRow
                    Button("Выйти из аккаунта", role: .destructive) {
                        oauthManager.logout()
                        profile = nil
                    }
                } else {
                    Text("Вы не авторизованы")
                        .foregroundStyle(.secondary)
                    Button("Войти в Zoom") {
                        Task { try? await oauthManager.startOAuthFlow() }
                    }
                    .buttonStyle(.borderedProminent)
                }
            }

            Section {
                LabeledContent("Public Client ID") {
                    TextField("Client ID", text: $clientID)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 230)
                        .font(.system(.body, design: .monospaced))
                }
                Text("Создайте General App на marketplace.zoom.us и вставьте Public Client ID")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } header: {
                Text("Приложение Zoom")
            }
        }
        .formStyle(.grouped)
        .task(id: oauthManager.isAuthenticated) {
            await loadProfile()
        }
    }

    @ViewBuilder
    private var profileRow: some View {
        if isLoadingProfile {
            LabeledContent("Профиль") {
                ProgressView().controlSize(.small)
            }
        } else if let profile {
            LabeledContent("Имя", value: profile.fullName)
            LabeledContent("Email", value: profile.email)
        } else {
            LabeledContent("Статус", value: "Авторизован")
            if let err = profileError {
                VStack(alignment: .leading, spacing: 4) {
                    Text(err)
                        .font(.caption)
                        .foregroundStyle(.orange)
                    // Если ошибка scope — подсказываем что делать
                    if err.contains("401") || err.contains("403") || err.contains("scope") {
                        Text("Добавьте scope user:read:user в Zoom App и войдите повторно")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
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
            // Показываем реальную ошибку чтобы понять причину
            profileError = error.localizedDescription
        }
    }
}

// MARK: - Вкладка «Параметры встречи»

private struct MeetingTab: View {
    @AppStorage("meeting_topic") private var meetingTopic = "Быстрая встреча"
    @AppStorage("join_before_host") private var joinBeforeHost = true
    @AppStorage("waiting_room") private var waitingRoom = false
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
                        // Zoom: waiting_room и join_before_host несовместимы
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
                if joinBeforeHost && waitingRoom {
                    Text("Зал ожидания и присоединение до хоста несовместимы в Zoom")
                        .foregroundStyle(.red)
                } else {
                    Text("Зал ожидания и «присоединение до хоста» взаимоисключают друг друга")
                        .foregroundStyle(.secondary)
                }
            }
        }
        .formStyle(.grouped)
    }
}

// MARK: - Вкладка «Формат вставки»

private struct FormatTab: View {
    @AppStorage("insert_format") private var insertFormat = "{join_url}"

    private let exampleURL = "https://zoom.us/j/123456789?pwd=abc"
    private let exampleID = "123 456 789"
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
            .replacingOccurrences(of: "{join_url}", with: exampleURL)
            .replacingOccurrences(of: "{meeting_id}", with: exampleID)
            .replacingOccurrences(of: "{password}", with: examplePassword)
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
                .font(.caption)
                .foregroundStyle(.secondary)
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

// MARK: - Вкладка «О программе»

private struct AboutTab: View {
    var body: some View {
        VStack(spacing: 20) {
            Image(systemName: "video.circle.fill")
                .font(.system(size: 56))
                .foregroundStyle(.blue)

            VStack(spacing: 4) {
                Text("Zoom Quick Meeting")
                    .font(.title2).bold()
                Text("Версия \(appVersion)")
                    .foregroundStyle(.secondary)
            }

            Divider().frame(width: 200)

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
                .font(.caption)
                .foregroundStyle(.tertiary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding()
    }

    private var appVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
    }
}
