import SwiftUI

struct OnboardingView: View {
    @ObservedObject private var oauth = OAuthManager.shared
    @State private var error: String?

    var body: some View {
        if oauth.isAuthenticated {
            ServiceSetupView()
        } else {
            LoginView(error: $error)
        }
    }
}

// MARK: - Шаг 1: Войти в Zoom

private struct LoginView: View {
    @ObservedObject private var oauth = OAuthManager.shared
    @Binding var error: String?

    var body: some View {
        VStack(spacing: 32) {
            Spacer()

            // Логотип
            ZStack {
                Circle()
                    .fill(.blue.opacity(0.12))
                    .frame(width: 96, height: 96)
                Image(systemName: "video.circle.fill")
                    .font(.system(size: 56))
                    .foregroundStyle(.blue)
            }

            // Заголовок
            VStack(spacing: 8) {
                Text("Zoomer")
                    .font(.title).bold()
                Text("Создавайте встречи мгновенно —\nправый клик в любом текстовом поле")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }

            // Кнопка входа
            if oauth.isLoading {
                VStack(spacing: 8) {
                    ProgressView()
                    Text("Открываем Zoom для авторизации…")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .frame(height: 44)
            } else {
                Button(action: signIn) {
                    HStack(spacing: 8) {
                        Image(systemName: "arrow.right.circle.fill")
                        Text("Войти через Zoom")
                            .fontWeight(.semibold)
                    }
                    .frame(minWidth: 220)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .keyboardShortcut(.return)
            }

            // Ошибка
            if let error {
                Text(error)
                    .font(.caption)
                    .foregroundStyle(.red)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 320)
            }

            Spacer()

            Text("Приложение не передаёт ваши данные третьим лицам.\nТокены хранятся только в Keychain на этом Mac.")
                .font(.caption2)
                .foregroundStyle(.tertiary)
                .multilineTextAlignment(.center)
        }
        .padding(40)
        .frame(width: 420)
    }

    private func signIn() {
        error = nil
        Task {
            do {
                try await oauth.startOAuthFlow()
            } catch {
                self.error = error.localizedDescription
            }
        }
    }
}

// MARK: - Шаг 2: Активировать Service

struct ServiceSetupView: View {
    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 56))
                    .foregroundStyle(.green)
                    .padding(.top, 24)

                VStack(spacing: 6) {
                    Text("Вы вошли в Zoom!")
                        .font(.title2).bold()
                    Text("Осталось включить одну системную настройку")
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }

                Divider().frame(maxWidth: 340)

                VStack(alignment: .leading, spacing: 14) {
                    ServiceStep(
                        number: "1",
                        title: "Откройте Системные настройки",
                        detail: "Нажмите кнопку ниже → в левом меню откроется «Клавиатура»"
                    )
                    ServiceStep(
                        number: "2",
                        title: "Выберите «Службы» в сайдбаре",
                        detail: "Прокрутите левый список до пункта «Службы» и нажмите его"
                    )
                    ServiceStep(
                        number: "3",
                        title: "Включите «Создать Zoom-встречу»",
                        detail: "Раздел «Текст» → включите тоггл"
                    )
                    ServiceStep(
                        number: "4",
                        title: "Готово!",
                        detail: "Правый клик в TextEdit, Mail, Notes → Службы"
                    )
                }
                .frame(maxWidth: 340, alignment: .leading)

                Divider().frame(maxWidth: 340)

                HStack(spacing: 12) {
                    Button("Открыть Системные настройки") {
                        // Пробуем открыть прямо на вкладке Службы, иначе на Клавиатуре
                        let urls = [
                            "x-apple.systempreferences:com.apple.preference.keyboard?Services",
                            "x-apple.systempreferences:com.apple.preference.keyboard"
                        ]
                        for urlString in urls {
                            if let url = URL(string: urlString),
                               NSWorkspace.shared.open(url) { break }
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)

                    Button("Готово") {
                        NSApp.keyWindow?.close()
                    }
                    .controlSize(.large)
                }

                .padding(.bottom, 24)
            }
            .padding(.horizontal, 32)
            .frame(maxWidth: .infinity)
        }
    }
}

// MARK: - Вспомогательный компонент

private struct ServiceStep: View {
    let number: String
    let title: String
    let detail: String

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Text(number)
                .font(.caption.bold())
                .foregroundStyle(.white)
                .frame(width: 22, height: 22)
                .background(.blue, in: Circle())

            VStack(alignment: .leading, spacing: 3) {
                Text(title).fontWeight(.medium)
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }
}
