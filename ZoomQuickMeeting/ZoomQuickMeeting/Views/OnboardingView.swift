import SwiftUI

struct OnboardingView: View {
    @ObservedObject private var oauthManager = OAuthManager.shared
    @State private var errorMessage: String?
    @State private var showingError = false

    var body: some View {
        VStack(spacing: 24) {
            Image(systemName: "video.circle.fill")
                .font(.system(size: 72))
                .foregroundColor(.blue)

            Text("Zoom Quick Meeting")
                .font(.largeTitle)
                .fontWeight(.bold)

            Text("Создавайте Zoom-встречи одним кликом прямо из контекстного меню")
                .multilineTextAlignment(.center)
                .foregroundColor(.secondary)
                .frame(maxWidth: 320)

            Divider()

            VStack(alignment: .leading, spacing: 12) {
                Label("Войдите в аккаунт Zoom", systemImage: "1.circle.fill")
                Label("Включите службу в Настройках → Клавиатура → Службы", systemImage: "2.circle.fill")
                Label("Правый клик в любом текстовом поле → Создать Zoom-встречу", systemImage: "3.circle.fill")
            }
            .font(.callout)

            Divider()

            if oauthManager.isLoading {
                ProgressView("Авторизация...")
            } else {
                Button(action: startLogin) {
                    Label("Войти в Zoom", systemImage: "person.badge.key")
                        .frame(minWidth: 200)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
            }

            Button("Открыть настройки Служб") {
                NSWorkspace.shared.open(
                    URL(string: "x-apple.systempreferences:com.apple.preference.keyboard?Shortcuts")!
                )
            }
            .buttonStyle(.borderless)
            .font(.footnote)
        }
        .padding(40)
        .frame(width: 480)
        .alert("Ошибка авторизации", isPresented: $showingError) {
            Button("OK") {}
        } message: {
            Text(errorMessage ?? "Неизвестная ошибка")
        }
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
