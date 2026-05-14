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
        case .unauthorized: return "Необходима повторная авторизация"
        case .sessionExpired: return "Сессия истекла. Требуется повторный вход."
        case .rateLimited: return "Превышен лимит запросов Zoom API (429). Попробуйте позже."
        case .serverError(let code): return "Ошибка сервера Zoom (\(code)). Попробуйте позже."
        case .decodingError: return "Не удалось обработать ответ Zoom API"
        case .networkError(let err): return "Ошибка сети: \(err.localizedDescription)"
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
