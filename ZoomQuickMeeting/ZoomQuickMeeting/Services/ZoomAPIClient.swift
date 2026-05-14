import Foundation

enum ZoomAPIError: LocalizedError {
    case unauthorized
    case rateLimited
    case serverError(Int)
    case decodingError
    case networkError(Error)

    var errorDescription: String? {
        switch self {
        case .unauthorized: return "Необходима повторная авторизация"
        case .rateLimited: return "Превышен лимит запросов Zoom API (429)"
        case .serverError(let code): return "Ошибка сервера Zoom: \(code)"
        case .decodingError: return "Не удалось обработать ответ Zoom API"
        case .networkError(let err): return "Ошибка сети: \(err.localizedDescription)"
        }
    }
}

@MainActor
final class ZoomAPIClient {
    static let shared = ZoomAPIClient()
    private let baseURL = URL(string: "https://api.zoom.us/v2")!

    private init() {}

    func createMeeting(
        topic: String = "Быстрая встреча",
        joinBeforeHost: Bool = true,
        waitingRoom: Bool = false
    ) async throws -> ZoomMeeting {
        let accessToken = try await OAuthManager.shared.getValidToken()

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

        let (data, response) = try await URLSession.shared.data(for: request)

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
