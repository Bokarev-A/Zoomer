import Foundation
import CryptoKit
import AppKit

enum OAuthError: LocalizedError {
    case missingClientID
    case authorizationFailed(String)
    case tokenExchangeFailed(String)
    case refreshFailed(String)
    case sessionExpired
    case noTokenStored

    var errorDescription: String? {
        switch self {
        case .missingClientID:
            return NSLocalizedString("Public Client ID не настроен. Введите его в Настройках.", comment: "")
        case .authorizationFailed(let msg):
            return String(format: NSLocalizedString("Ошибка авторизации: %@", comment: ""), msg)
        case .tokenExchangeFailed(let msg):
            return String(format: NSLocalizedString("Ошибка получения токена: %@", comment: ""), msg)
        case .refreshFailed(let msg):
            return String(format: NSLocalizedString("Ошибка обновления токена: %@", comment: ""), msg)
        case .sessionExpired:
            return NSLocalizedString("Сессия истекла. Требуется повторная авторизация.", comment: "")
        case .noTokenStored:
            return NSLocalizedString("Токен не найден. Выполните вход.", comment: "")
        }
    }
}

@MainActor
final class OAuthManager: ObservableObject {
    static let shared = OAuthManager()

    @Published var isAuthenticated = false
    @Published var isLoading = false

    private let callbackServer = LocalCallbackServer()
    private let keychainManager = KeychainManager.shared
    private let redirectURI = "http://localhost:3000"
    private let tokenURL = URL(string: "https://zoom.us/oauth/token")!
    private let session: URLSession

    var clientID: String {
        UserDefaults.standard.string(forKey: "zoom_client_id") ?? "bqjf4_eHQbygxHABAHgwOQ"
    }

    init(session: URLSession = .shared) {
        self.session = session
        isAuthenticated = KeychainManager.shared.hasToken()
    }

    func startOAuthFlow() async throws {
        isLoading = true
        defer { isLoading = false }

        guard !clientID.isEmpty else {
            throw OAuthError.missingClientID
        }

        let codeVerifier = generateCodeVerifier()
        let codeChallenge = generateCodeChallenge(from: codeVerifier)

        var components = URLComponents(string: "https://zoom.us/oauth/authorize")!
        components.queryItems = [
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "client_id", value: clientID),
            URLQueryItem(name: "redirect_uri", value: redirectURI),
            URLQueryItem(name: "code_challenge", value: codeChallenge),
            URLQueryItem(name: "code_challenge_method", value: "S256"),
            // user:read:user нужен для GET /users/me (отображение email в настройках)
            URLQueryItem(name: "scope", value: "meeting:write:meeting user:read:user")
        ]

        guard let authURL = components.url else {
            throw OAuthError.authorizationFailed("Не удалось сформировать URL авторизации")
        }

        // Сначала стартуем сервер и ждём .ready — только потом открываем браузер.
        // Иначе Zoom может сделать редирект до того как порт 3000 занят.
        try await callbackServer.start()

        NSWorkspace.shared.open(authURL)

        let code = try await callbackServer.waitForAuthorizationCode()
        let token = try await exchangeCodeForToken(code: code, codeVerifier: codeVerifier)

        try keychainManager.saveToken(token)
        isAuthenticated = true
    }

    /// Возвращает действующий access_token, при необходимости обновляя его.
    /// При `forceRefresh: true` игнорирует время жизни и принудительно обновляет.
    func getValidToken(forceRefresh: Bool = false) async throws -> String {
        guard let token = try? keychainManager.loadToken() else {
            throw OAuthError.noTokenStored
        }

        guard token.isExpired || forceRefresh else {
            return token.accessToken
        }

        do {
            let refreshed = try await performRefresh(token.refreshToken)
            try keychainManager.saveToken(refreshed)
            return refreshed.accessToken
        } catch OAuthError.sessionExpired {
            logout()
            throw OAuthError.sessionExpired
        }
    }

    func logout() {
        try? keychainManager.deleteToken()
        isAuthenticated = false
    }

    // MARK: - Private networking

    private func exchangeCodeForToken(code: String, codeVerifier: String) async throws -> OAuthToken {
        var request = URLRequest(url: tokenURL)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")

        let params = [
            "grant_type=authorization_code",
            "code=\(code)",
            "redirect_uri=\(redirectURI)",
            "code_verifier=\(codeVerifier)",
            "client_id=\(clientID)"
        ].joined(separator: "&")

        request.httpBody = params.data(using: .utf8)

        let (data, response) = try await session.data(for: request)

        guard let httpResponse = response as? HTTPURLResponse, httpResponse.statusCode == 200 else {
            let body = String(data: data, encoding: .utf8) ?? "unknown error"
            throw OAuthError.tokenExchangeFailed(body)
        }

        return try decodeToken(from: data)
    }

    private func performRefresh(_ refreshToken: String) async throws -> OAuthToken {
        var request = URLRequest(url: tokenURL)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")

        let params = [
            "grant_type=refresh_token",
            "refresh_token=\(refreshToken)",
            "client_id=\(clientID)"
        ].joined(separator: "&")

        request.httpBody = params.data(using: .utf8)

        let (data, response) = try await session.data(for: request)

        guard let httpResponse = response as? HTTPURLResponse else {
            throw OAuthError.refreshFailed("Нет ответа от сервера")
        }

        // Zoom возвращает 400 или 401, когда refresh_token истёк
        if httpResponse.statusCode == 400 || httpResponse.statusCode == 401 {
            throw OAuthError.sessionExpired
        }

        guard httpResponse.statusCode == 200 else {
            let body = String(data: data, encoding: .utf8) ?? "unknown error"
            throw OAuthError.refreshFailed(body)
        }

        return try decodeToken(from: data)
    }

    private func decodeToken(from data: Data) throws -> OAuthToken {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        do {
            return try decoder.decode(OAuthToken.self, from: data)
        } catch {
            throw OAuthError.tokenExchangeFailed("Не удалось декодировать токен: \(error)")
        }
    }

    // MARK: - PKCE helpers

    private func generateCodeVerifier() -> String {
        var bytes = [UInt8](repeating: 0, count: 32)
        _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        return Data(bytes).base64URLEncoded()
    }

    private func generateCodeChallenge(from verifier: String) -> String {
        let data = Data(verifier.utf8)
        let hashed = SHA256.hash(data: data)
        return Data(hashed).base64URLEncoded()
    }
}

private extension Data {
    func base64URLEncoded() -> String {
        base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}
