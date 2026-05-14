import Foundation

enum ZoomAPIError: LocalizedError {
    case unauthorized
    case sessionExpired
    case rateLimited
    case serverError(Int)
    case decodingError
    case networkError(Error)

    var errorDescription: String? {
        switch self {
        case .unauthorized:
            return NSLocalizedString("Необходима повторная авторизация", comment: "")
        case .sessionExpired:
            return NSLocalizedString("Сессия истекла. Требуется повторный вход.", comment: "")
        case .rateLimited:
            return NSLocalizedString("Превышен лимит запросов Zoom API (429). Попробуйте позже.", comment: "")
        case .serverError(let code):
            return String(format: NSLocalizedString("Ошибка сервера Zoom (%d). Попробуйте позже.", comment: ""), code)
        case .decodingError:
            return NSLocalizedString("Не удалось обработать ответ Zoom API", comment: "")
        case .networkError(let err):
            return String(format: NSLocalizedString("Ошибка сети: %@", comment: ""), err.localizedDescription)
        }
    }
}

@MainActor
final class ZoomAPIClient {
    static let shared = ZoomAPIClient()

    private let baseURL = URL(string: "https://api.zoom.us/v2")!
    private let session: URLSession

    init(session: URLSession = .shared) {
        self.session = session
    }

    func createMeeting(
        topic: String = "Быстрая встреча",
        joinBeforeHost: Bool = true,
        waitingRoom: Bool = false
    ) async throws -> ZoomMeeting {
        do {
            return try await performCreateMeeting(
                topic: topic,
                joinBeforeHost: joinBeforeHost,
                waitingRoom: waitingRoom,
                forceRefresh: false
            )
        } catch ZoomAPIError.unauthorized {
            // Принудительный refresh + одна повторная попытка
            return try await performCreateMeeting(
                topic: topic,
                joinBeforeHost: joinBeforeHost,
                waitingRoom: waitingRoom,
                forceRefresh: true
            )
        }
    }

    func getUserProfile() async throws -> ZoomUserProfile {
        let accessToken = try await OAuthManager.shared.getValidToken()
        let url = baseURL.appendingPathComponent("users/me")
        var request = URLRequest(url: url)
        request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw ZoomAPIError.networkError(URLError(.badServerResponse))
        }
        switch http.statusCode {
        case 200:
            guard let profile = try? JSONDecoder().decode(ZoomUserProfile.self, from: data) else {
                throw ZoomAPIError.decodingError
            }
            return profile
        case 401: throw ZoomAPIError.unauthorized
        default: throw ZoomAPIError.serverError(http.statusCode)
        }
    }

    private func performCreateMeeting(
        topic: String,
        joinBeforeHost: Bool,
        waitingRoom: Bool,
        forceRefresh: Bool
    ) async throws -> ZoomMeeting {
        let accessToken = try await OAuthManager.shared.getValidToken(forceRefresh: forceRefresh)

        let url = baseURL.appendingPathComponent("users/me/meetings")
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")

        let body = CreateMeetingRequest(
            topic: topic,
            settings: .init(
                joinBeforeHost: joinBeforeHost,
                waitingRoom: waitingRoom,
                approvalType: 2
            )
        )
        request.httpBody = try JSONEncoder().encode(body)

        let (data, response) = try await session.data(for: request)

        guard let httpResponse = response as? HTTPURLResponse else {
            throw ZoomAPIError.networkError(URLError(.badServerResponse))
        }

        switch httpResponse.statusCode {
        case 200, 201:
            guard let meeting = try? JSONDecoder().decode(ZoomMeeting.self, from: data) else {
                throw ZoomAPIError.decodingError
            }
            return meeting
        case 401:
            throw ZoomAPIError.unauthorized
        case 429:
            throw ZoomAPIError.rateLimited
        default:
            throw ZoomAPIError.serverError(httpResponse.statusCode)
        }
    }
}
