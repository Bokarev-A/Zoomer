import XCTest
@testable import ZoomQuickMeeting

final class KeychainManagerTests: XCTestCase {
    private let keychain = KeychainManager.shared

    override func tearDown() {
        super.tearDown()
        try? keychain.deleteToken()
    }

    func testSaveAndLoadToken() throws {
        let token = makeTestToken()
        try keychain.saveToken(token)
        let loaded = try keychain.loadToken()
        XCTAssertEqual(loaded.accessToken, token.accessToken)
        XCTAssertEqual(loaded.refreshToken, token.refreshToken)
    }

    func testDeleteToken() throws {
        let token = makeTestToken()
        try keychain.saveToken(token)
        try keychain.deleteToken()
        XCTAssertThrowsError(try keychain.loadToken())
    }

    func testHasToken() throws {
        XCTAssertFalse(keychain.hasToken())
        try keychain.saveToken(makeTestToken())
        XCTAssertTrue(keychain.hasToken())
    }

    func testTokenExpiryCheck() {
        let expiredToken = OAuthToken(
            accessToken: "test",
            refreshToken: "refresh",
            tokenType: "bearer",
            expiresIn: 1,
            scope: "meeting:write:meeting",
            createdAt: Date(timeIntervalSinceNow: -3700)
        )
        XCTAssertTrue(expiredToken.isExpired)

        let validToken = makeTestToken()
        XCTAssertFalse(validToken.isExpired)
    }

    private func makeTestToken() -> OAuthToken {
        OAuthToken(
            accessToken: "test_access_\(UUID().uuidString)",
            refreshToken: "test_refresh_\(UUID().uuidString)",
            tokenType: "bearer",
            expiresIn: 3600,
            scope: "meeting:write:meeting",
            createdAt: Date()
        )
    }
}
