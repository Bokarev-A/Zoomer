import XCTest
@testable import ZoomQuickMeeting

@MainActor
final class ZoomAPIClientTests: XCTestCase {
    private var session: URLSession!
    private var client: ZoomAPIClient!

    override func setUp() async throws {
        session = MockURLProtocol.makeSession()
        client = ZoomAPIClient(session: session)

        // Кладём валидный (не истёкший) токен в Keychain, чтобы createMeeting мог получить его
        let token = makeValidToken()
        try KeychainManager.shared.saveToken(token)
    }

    override func tearDown() async throws {
        try? KeychainManager.shared.deleteToken()
        MockURLProtocol.requestHandler = nil
    }

    // MARK: - Успешное создание встречи

    func testCreateMeetingSuccess() async throws {
        MockURLProtocol.respond(statusCode: 201, json: meetingJSON())

        let meeting = try await client.createMeeting(topic: "Тест")
        XCTAssertEqual(meeting.id, 987654321)
        XCTAssertEqual(meeting.joinURL, "https://zoom.us/j/987654321?pwd=test")
        XCTAssertEqual(meeting.password, "secret")
    }

    // MARK: - 201 с кастомными параметрами

    func testCreateMeetingPassesParameters() async throws {
        var capturedRequest: URLRequest?
        MockURLProtocol.requestHandler = { request in
            capturedRequest = request
            let data = try JSONSerialization.data(withJSONObject: self.meetingJSON())
            let response = HTTPURLResponse(
                url: request.url!,
                statusCode: 201,
                httpVersion: nil,
                headerFields: nil
            )!
            return (response, data)
        }

        _ = try await client.createMeeting(topic: "Стендап", joinBeforeHost: false, waitingRoom: true)

        let body = try XCTUnwrap(capturedRequest?.httpBody)
        let decoded = try JSONDecoder().decode(CreateMeetingRequest.self, from: body)
        XCTAssertEqual(decoded.topic, "Стендап")
        XCTAssertFalse(decoded.settings.joinBeforeHost)
        XCTAssertTrue(decoded.settings.waitingRoom)
    }

    // MARK: - 429 Rate Limit

    func testCreateMeetingRateLimit() async throws {
        MockURLProtocol.respond(statusCode: 429, json: [:])

        do {
            _ = try await client.createMeeting()
            XCTFail("Должна быть ошибка rateLimited")
        } catch ZoomAPIError.rateLimited {
            // ожидаемо
        }
    }

    // MARK: - 5xx Server Error

    func testCreateMeetingServerError() async throws {
        MockURLProtocol.respond(statusCode: 503, json: [:])

        do {
            _ = try await client.createMeeting()
            XCTFail("Должна быть ошибка serverError")
        } catch ZoomAPIError.serverError(let code) {
            XCTAssertEqual(code, 503)
        }
    }

    // MARK: - 401 → retry с refresh → успех

    func testCreateMeetingRetryAfter401() async throws {
        var callCount = 0
        MockURLProtocol.requestHandler = { request in
            callCount += 1
            if callCount == 1 {
                // Первый вызов createMeeting → 401
                let r = HTTPURLResponse(url: request.url!, statusCode: 401, httpVersion: nil, headerFields: nil)!
                return (r, Data())
            } else if callCount == 2 {
                // Zoom token refresh → 200 с новым токеном
                let tokenData = try JSONSerialization.data(withJSONObject: self.tokenJSON())
                let r = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
                return (r, tokenData)
            } else {
                // Повторный createMeeting → 201
                let meetingData = try JSONSerialization.data(withJSONObject: self.meetingJSON())
                let r = HTTPURLResponse(url: request.url!, statusCode: 201, httpVersion: nil, headerFields: nil)!
                return (r, meetingData)
            }
        }

        // Кладём истёкший токен, чтобы OAuthManager попробовал refresh
        let expiredToken = makeExpiredToken()
        try KeychainManager.shared.saveToken(expiredToken)

        let meeting = try await client.createMeeting()
        XCTAssertEqual(meeting.id, 987654321)
        XCTAssertGreaterThanOrEqual(callCount, 2)
    }

    // MARK: - Декодирование невалидного JSON

    func testCreateMeetingDecodingError() async throws {
        let badData = Data("not json".utf8)
        MockURLProtocol.requestHandler = { request in
            let r = HTTPURLResponse(url: request.url!, statusCode: 201, httpVersion: nil, headerFields: nil)!
            return (r, badData)
        }

        do {
            _ = try await client.createMeeting()
            XCTFail("Должна быть ошибка decodingError")
        } catch ZoomAPIError.decodingError {
            // ожидаемо
        }
    }

    // MARK: - Helpers

    private func meetingJSON() -> [String: Any] {
        [
            "id": 987654321,
            "topic": "Тест",
            "join_url": "https://zoom.us/j/987654321?pwd=test",
            "password": "secret",
            "start_url": "https://zoom.us/s/987654321"
        ]
    }

    private func tokenJSON() -> [String: Any] {
        [
            "access_token": "new_access_token",
            "refresh_token": "new_refresh_token",
            "token_type": "bearer",
            "expires_in": 3600,
            "scope": "meeting:write:meeting"
        ]
    }

    private func makeValidToken() -> OAuthToken {
        OAuthToken(
            accessToken: "valid_access_token",
            refreshToken: "valid_refresh_token",
            tokenType: "bearer",
            expiresIn: 3600,
            scope: "meeting:write:meeting",
            createdAt: Date()
        )
    }

    private func makeExpiredToken() -> OAuthToken {
        OAuthToken(
            accessToken: "expired_access_token",
            refreshToken: "valid_refresh_token",
            tokenType: "bearer",
            expiresIn: 3600,
            scope: "meeting:write:meeting",
            createdAt: Date(timeIntervalSinceNow: -4000)
        )
    }
}
