import SwiftUI

struct SettingsView: View {
    @ObservedObject private var oauthManager = OAuthManager.shared
    @AppStorage("meeting_topic") private var meetingTopic = "Быстрая встреча"
    @AppStorage("join_before_host") private var joinBeforeHost = true
    @AppStorage("waiting_room") private var waitingRoom = false
    @AppStorage("require_password") private var requirePassword = false
    @AppStorage("insert_format") private var insertFormat = "{join_url}"
    @AppStorage("zoom_client_id") private var clientID = "bqjf4_eHQbygxHABAHgwOQ"

    var body: some View {
        TabView {
            accountTab
                .tabItem { Label("Учётная запись", systemImage: "person.circle") }

            meetingTab
                .tabItem { Label("Параметры встречи", systemImage: "video") }

            formatTab
                .tabItem { Label("Формат вставки", systemImage: "doc.text") }

            aboutTab
                .tabItem { Label("О программе", systemImage: "info.circle") }
        }
        .frame(width: 480, height: 320)
    }

    private var accountTab: some View {
        Form {
            if oauthManager.isAuthenticated {
                Section("Zoom аккаунт") {
                    LabeledContent("Статус", value: "Авторизован")
                    Button("Выйти", role: .destructive) {
                        oauthManager.logout()
                    }
                }
            } else {
                Section("Zoom аккаунт") {
                    Text("Вы не авторизованы")
                    Button("Войти в Zoom") {
                        Task { try? await oauthManager.startOAuthFlow() }
                    }
                }
            }
            Section("Настройки приложения") {
                LabeledContent("Public Client ID") {
                    TextField("Client ID", text: $clientID)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 240)
                }
            }
        }
        .formStyle(.grouped)
        .padding()
    }

    private var meetingTab: some View {
        Form {
            Section("Встреча") {
                LabeledContent("Название по умолчанию") {
                    TextField("Тема", text: $meetingTopic)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 200)
                }
            }
            Section("Настройки безопасности") {
                Toggle("Разрешить присоединение до хоста", isOn: $joinBeforeHost)
                Toggle("Включить зал ожидания", isOn: $waitingRoom)
                Toggle("Требовать пароль", isOn: $requirePassword)
            }
        }
        .formStyle(.grouped)
        .padding()
    }

    private var formatTab: some View {
        Form {
            Section("Шаблон вставки") {
                Text("Доступные переменные: {join_url}, {meeting_id}, {password}")
                    .font(.caption)
                    .foregroundColor(.secondary)
                TextField("Шаблон", text: $insertFormat)
                    .textFieldStyle(.roundedBorder)
            }
            Section("Предпросмотр") {
                Text(insertFormat
                    .replacingOccurrences(of: "{join_url}", with: "https://zoom.us/j/123456789")
                    .replacingOccurrences(of: "{meeting_id}", with: "123 456 789")
                    .replacingOccurrences(of: "{password}", with: "abc123")
                )
                .foregroundColor(.secondary)
                .font(.callout)
            }
        }
        .formStyle(.grouped)
        .padding()
    }

    private var aboutTab: some View {
        VStack(spacing: 16) {
            Image(systemName: "video.circle.fill")
                .font(.system(size: 48))
                .foregroundColor(.blue)
            Text("Zoom Quick Meeting")
                .font(.title2).bold()
            Text("Версия 1.0.0")
                .foregroundColor(.secondary)
            Link("GitHub", destination: URL(string: "https://github.com")!)
            Text("MIT License")
                .font(.caption)
                .foregroundColor(.secondary)
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
