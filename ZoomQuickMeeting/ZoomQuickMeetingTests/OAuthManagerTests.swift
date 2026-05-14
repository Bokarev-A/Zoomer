import XCTest
@testable import ZoomQuickMeeting

@MainActor
final class OAuthManagerTests: XCTestCase {
    private var session: URLSession!
    private var manager: OAuthManager!

    override func setUp() async throws {
        session = MockURLProtocol.makeSession()
        manager = OAuthManager(session: session)
        try? KeychainManager.shared.deleteToken()
    }

    override func tearDown() async throws {
        try? KeychainManager.shared.deleteToken()
        MockURLProtocol.requestHandler = nil
    }

    // MARK: - getValidToken: токен не истёк → возвращает без запроса

    func testGetValidTokenNoRefreshNeeded() async throws {
        var requestMade = false
        MockURLProtocol.requestHandler = { _ in
            requestMade = true
            throw URLError(.notConnectedToInternet)
        }

        let token = makeToken(expiresIn: 3600, createdAt: Date())
        try KeychainManager.shared.saveToken(token)

        let result = try await manager.getValidToken()
        XCTAssertEqual(result, token.accessToken)
        XCTAssertFalse(requestMade, "Не должно быть сетевого запроса для свежего токена")
    }

    // MARK: - getValidToken: токен истёк → успешный refresh

    func testGetValidTokenRefreshOnExpiry() async throws {
        MockURLProtocol.respond(statusCode: 200, json: tokenJSON(accessToken: "refreshed_token"))

        let expiredToken = makeToken(expiresIn: 3600, createdAt: Date(timeIntervalSinceNow: -4000))
        try KeychainManager.shared.saveToken(expiredToken)

        let result = try await manager.getValidToken()
        XCTAssertEqual(result, "refreshed_token")

        // Новый токен должен быть сохранён в Keychain
        let saved = try KeychainManager.shared.loadToken()
        XCTAssertEqual(saved.accessToken, "refreshed_token")
    }

    // MARK: - getValidToken: refresh_token истёк (400) → sessionExpired + logout

    func testGetValidTokenSessionExpiredOn400() async throws {
        MockURLProtocol.respond(statusCode: 400, json: ["error": "invalid_grant"])

        let expiredToken = makeToken(expiresIn: 3600, createdAt: Date(timeIntervalSinceNow: -4000))
        try KeychainManager.shared.saveToken(expiredToken)

        do {
            _ = try await manager.getValidToken()
            XCTFail("Должна быть ошибка sessionExpired")
        } catch OAuthError.sessionExpired {
            XCTAssertFalse(manager.isAuthenticated, "После sessionExpired пользователь должен быть разлогинен")
            XCTAssertFalse(KeychainManager.shared.hasToken(), "Токен должен быть удалён")
        }
    }

    // MARK: - getValidToken: refresh_token истёк (401) → sessionExpired

    func testGetValidTokenSessionExpiredOn401() async throws {
        MockURLProtocol.respond(statusCode: 401, json: ["error": "invalid_token"])

        let expiredToken = makeToken(expiresIn: 3600, createdAt: Date(timeIntervalSinceNow: -4000))
        try KeychainManager.shared.saveToken(expiredToken)

        do {
            _ = try await manager.getValidToken()
            XCTFail("Должна быть ошибка sessionExpired")
        } catch OAuthError.sessionExpired {
            // ожидаемо
        }
    }

    // MARK: - getValidToken: нет токена → noTokenStored

    func testGetValidTokenNoTokenStored() async throws {
        do {
            _ = try await manager.getValidToken()
            XCTFail("Должна быть ошибка noTokenStored")
        } catch OAuthError.noTokenStored {
            // ожидаемо
        }
    }

    // MARK: - forceRefresh: принудительный refresh для свежего токена

    func testGetValidTokenForceRefresh() async throws {
        MockURLProtocol.respond(statusCode: 200, json: tokenJSON(accessToken: "force_refreshed"))

        let validToken = makeToken(expiresIn: 3600, createdAt: Date())
        try KeychainManager.shared.saveToken(validToken)

        let result = try await manager.getValidToken(forceRefresh: true)
        XCTAssertEqual(result, "force_refreshed")
    }

    // MARK: - logout

    func testLogout() throws {
        try KeychainManager.shared.saveToken(makeToken(expiresIn: 3600, createdAt: Date()))
        manager.logout()

        XCTAssertFalse(manager.isAuthenticated)
        XCTAssertFalse(KeychainManager.shared.hasToken())
    }

    // MARK: - Helpers

    private func tokenJSON(accessToken: String = "new_access") -> [String: Any] {
        [
            "access_token": accessToken,
            "refresh_token": "new_refresh_token",
            "token_type": "bearer",
            "expires_in": 3600,
            "scope": "meeting:write:meeting"
        ]
    }

    private func makeToken(expiresIn: Int, createdAt: Date) -> OAuthToken {
        OAuthToken(
            accessToken: "test_access_\(UUID().uuidString)",
            refreshToken: "test_refresh_\(UUID().uuidString)",
            tokenType: "bearer",
            expiresIn: expiresIn,
            scope: "meeting:write:meeting",
            createdAt: createdAt
        )
    }
}
