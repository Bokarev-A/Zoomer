import AppKit
import UserNotifications

/// Централизованная обработка ошибок по таблице из ТЗ.
/// Не блокирует поток — все ошибки идут через UNUserNotificationCenter.
@MainActor
final class ErrorHandler {
    static let shared = ErrorHandler()
    private init() {}

    /// Обрабатывает ошибку в фоновом контексте (Service, menu bar quick create).
    /// Никогда не показывает блокирующий NSAlert.
    func handle(_ error: Error, openSettingsIfNeeded: @escaping () -> Void) {
        switch error {

        // Нет интернета / нет сети
        case let urlError as URLError
            where urlError.code == .notConnectedToInternet
                || urlError.code == .networkConnectionLost
                || urlError.code == .timedOut:
            copyFallbackToClipboard()
            notify(
                title: L("Нет подключения к интернету"),
                body: L("Не удалось создать встречу — нет сети. Проверьте подключение и попробуйте снова.")
            )

        // Rate limit 429 — не пытаться повторить автоматически
        case ZoomAPIError.rateLimited:
            notify(
                title: L("Превышен лимит запросов"),
                body: L("Zoom API временно недоступен. Попробуйте через несколько секунд.")
            )

        // Ошибка сервера 5xx
        case ZoomAPIError.serverError:
            notify(
                title: L("Ошибка сервера Zoom"),
                body: L("Сервер Zoom вернул ошибку. Попробуйте позже.")
            )

        // Сессия истекла / нет токена → открыть Settings
        case OAuthError.sessionExpired,
             OAuthError.noTokenStored,
             ZoomAPIError.unauthorized,
             ZoomAPIError.sessionExpired,
             KeychainError.itemNotFound:
            notify(
                title: L("Требуется вход"),
                body: L("Сессия истекла. Откройте Zoom Quick Meeting для повторного входа.")
            )
            openSettingsIfNeeded()

        // Всё остальное
        default:
            notify(
                title: "Zoom Quick Meeting",
                body: error.localizedDescription
            )
        }
    }

    /// Копирует fallback-текст в буфер — пользователь может вставить вместо ссылки.
    private func copyFallbackToClipboard() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(
            L("⚠️ Не удалось создать Zoom-встречу"),
            forType: .string
        )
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

    // Shorthand — NSLocalizedString с пустым comment (comment нужен только для переводчиков).
    private func L(_ key: String) -> String {
        NSLocalizedString(key, comment: "")
    }
}
