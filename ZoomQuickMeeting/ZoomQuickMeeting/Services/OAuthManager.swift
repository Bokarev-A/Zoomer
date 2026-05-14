import Foundation
import CryptoKit
import AppKit

enum OAuthError: LocalizedError {
    case missingClientID
    case authorizationFailed(String)
    case tokenExchangeFailed(String)
    case refreshFailed(String)
    case noTokenStored

    var errorDescription: String? {
        switch self {
        case .missingClientID: return "Public Client ID не настроен. Введите его в Настройках."
        case .authorizationFailed(let msg): return "Ошибка авторизации: \(msg)"
        case .tokenExchangeFailed(let msg): return "Ошибка получения токена: \(msg)"
        case .refreshFailed(let msg): return "Ошибка обновления токена: \(msg)"
        case .noTokenStored: return "Токен не найден. Выполните вход."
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

    private var clientID: String {
        UserDefaults.standard.string(forKey: "zoom_client_id") ?? "bqjf4_eHQbygxHABAHgwOQ"
    }

    private init() {
        isAuthenticated = keychainManager.hasToken()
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
            URLQueryItem(name: "code_challenge_method", value: "S256")
        ]

        guard let authURL = components.url else {
            throw OAuthError.authorizationFailed("Не удалось сформировать URL авторизации")
        }

        NSWorkspace.shared.open(authURL)

        let code = try await callbackServer.waitForAuthorizationCode()
        let token = try await exchangeCodeForToken(code: code, codeVerifier: codeVerifier)

        try keychainManager.saveToken(token)
        isAuthenticated = true
    }

    func getValidToken() async throws -> String {
        let token = try keychainManager.loadToken()

        if token.isExpired {
            let refreshed = try await refreshToken(token.refreshToken)
            try keychainManager.saveToken(refreshed)
            return refreshed.accessToken
        }

        return token.accessToken
    }

    func logout() {
        try? keychainManager.deleteToken()
        isAuthenticated = false
    }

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

        let (data, response) = try await URLSession.shared.data(for: request)

        guard let httpResponse = response as? HTTPURLResponse, httpResponse.statusCode == 200 else {
            let body = String(data: data, encoding: .utf8) ?? "unknown error"
            throw OAuthError.tokenExchangeFailed(body)
        }

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(OAuthToken.self, from: data)
    }

    private func refreshToken(_ refreshToken: String) async throws -> OAuthToken {
        var request = URLRequest(url: tokenURL)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")

        let params = [
            "grant_type=refresh_token",
            "refresh_token=\(refreshToken)",
            "client_id=\(clientID)"
        ].joined(separator: "&")

        request.httpBody = params.data(using: .utf8)

        let (data, response) = try await URLSession.shared.data(for: request)

        guard let httpResponse = response as? HTTPURLResponse, httpResponse.statusCode == 200 else {
            let body = String(data: data, encoding: .utf8) ?? "unknown error"
            throw OAuthError.refreshFailed(body)
        }

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(OAuthToken.self, from: data)
    }

    // PKCE helpers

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
