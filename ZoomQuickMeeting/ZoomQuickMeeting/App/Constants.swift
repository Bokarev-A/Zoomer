import Foundation

enum AppConstants {
    /// Client ID зарегистрированного General App на marketplace.zoom.us.
    /// Пользователям не нужно создавать свой Zoom App — они авторизуются
    /// через это приложение как через любой OAuth-сервис.
    static let zoomClientID = "bqjf4_eHQbygxHABAHgwOQ"

    /// Переопределить Client ID через UserDefaults (для разработчиков/форков).
    /// Значение: UserDefaults.standard.string(forKey: "zoom_client_id_override")
    static let clientIDOverrideKey = "zoom_client_id_override"

    static var effectiveClientID: String {
        UserDefaults.standard.string(forKey: clientIDOverrideKey) ?? zoomClientID
    }
}
