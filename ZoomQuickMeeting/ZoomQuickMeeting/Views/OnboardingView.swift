import SwiftUI

struct OnboardingView: View {
    @ObservedObject private var oauthManager = OAuthManager.shared
    @State private var errorMessage: String?
    @State private var showingError = false
    @State private var showingServiceInstructions = false

    var body: some View {
        VStack(spacing: 0) {
            if oauthManager.isAuthenticated {
                serviceSetupSection
            } else {
                loginSection
            }
        }
        .alert("Ошибка авторизации", isPresented: $showingError) {
            Button("OK") {}
        } message: {
            Text(errorMessage ?? "Неизвестная ошибка")
        }
    }

    // MARK: - Шаг 1: Вход в Zoom

    private var loginSection: some View {
        VStack(spacing: 24) {
            Image(systemName: "video.circle.fill")
                .font(.system(size: 72))
                .foregroundStyle(.blue)

            Text("Zoom Quick Meeting")
                .font(.largeTitle).bold()

            Text("Создавайте Zoom-встречи одним кликом прямо из любого текстового поля")
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
                .frame(maxWidth: 340)

            Divider()

            VStack(alignment: .leading, spacing: 10) {
                StepRow(number: "1", text: "Войдите в аккаунт Zoom")
                StepRow(number: "2", text: "Включите Службу в Настройках → Клавиатура")
                StepRow(number: "3", text: "Правый клик в текстовом поле → Создать Zoom-встречу")
            }

            Divider()

            if oauthManager.isLoading {
                ProgressView("Авторизация…")
                    .controlSize(.regular)
            } else {
                Button(action: startLogin) {
                    Label("Войти в Zoom", systemImage: "person.badge.key")
                        .frame(minWidth: 220)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .keyboardShortcut(.return)
            }
        }
        .padding(40)
        .frame(width: 480)
    }

    // MARK: - Шаг 2: Активация Service

    private var serviceSetupSection: some View {
        VStack(spacing: 24) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 56))
                .foregroundStyle(.green)

            Text("Авторизация успешна!")
                .font(.title2).bold()

            Divider()

            VStack(alignment: .leading, spacing: 16) {
                Text("Активируйте Службу в macOS:")
                    .font(.headline)

                InstructionStep(
                    number: "1",
                    title: "Откройте настройки Служб",
                    detail: "Системные настройки → Клавиатура → Сочетания клавиш → Службы"
                )
                InstructionStep(
                    number: "2",
                    title: "Включите «Создать Zoom-встречу»",
                    detail: "Раздел «Текст» → переключите тоггл"
                )
                InstructionStep(
                    number: "3",
                    title: "Опционально: задайте горячую клавишу",
                    detail: "Например ⌘⇧Z для быстрого вызова"
                )
                InstructionStep(
                    number: "4",
                    title: "Попробуйте!",
                    detail: "Правый клик в TextEdit, Mail, Notes → Создать Zoom-встречу"
                )
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Divider()

            HStack(spacing: 12) {
                Button("Открыть настройки Служб") {
                    NSWorkspace.shared.open(
                        URL(string: "x-apple.systempreferences:com.apple.preference.keyboard?Shortcuts")!
                    )
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)

                Button("Готово") {
                    NSApp.keyWindow?.close()
                }
                .controlSize(.large)
            }
        }
        .padding(40)
        .frame(width: 480)
    }

    private func startLogin() {
        Task {
            do {
                try await oauthManager.startOAuthFlow()
            } catch {
                errorMessage = error.localizedDescription
                showingError = true
            }
        }
    }
}

// MARK: - Вспомогательные View

private struct StepRow: View {
    let number: String
    let text: String

    var body: some View {
        Label {
            Text(text)
        } icon: {
            Text(number)
                .font(.caption.bold())
                .foregroundStyle(.white)
                .frame(width: 20, height: 20)
                .background(Color.blue, in: Circle())
        }
    }
}

private struct InstructionStep: View {
    let number: String
    let title: String
    let detail: String

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Text(number)
                .font(.caption.bold())
                .foregroundStyle(.white)
                .frame(width: 22, height: 22)
                .background(Color.accentColor, in: Circle())

            VStack(alignment: .leading, spacing: 2) {
                Text(title).fontWeight(.medium)
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }
}
