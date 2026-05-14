import Foundation
import Network

enum LocalCallbackServerError: LocalizedError {
    case serverStartFailed
    case timeout
    case invalidCallback

    var errorDescription: String? {
        switch self {
        case .serverStartFailed: return "Failed to start local OAuth callback server"
        case .timeout: return "OAuth callback timed out"
        case .invalidCallback: return "Invalid OAuth callback received"
        }
    }
}

final class LocalCallbackServer: @unchecked Sendable {
    private let port: UInt16 = 3000
    private var listener: NWListener?
    // Защита от гонок: continuation устанавливается до приёма соединений,
    // но resume может прийти с очереди NWListener
    private let lock = NSLock()
    private var codeContinuation: CheckedContinuation<String, Error>?

    /// Стартует сервер и ждёт пока порт реально занят (состояние .ready).
    /// Вызывать ДО открытия браузера.
    func start() async throws {
        try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Void, Error>) in
            do {
                let params = NWParameters.tcp
                params.requiredLocalEndpoint = NWEndpoint.hostPort(
                    host: NWEndpoint.Host("127.0.0.1"),
                    port: NWEndpoint.Port(rawValue: port)!
                )

                listener = try NWListener(using: params)
                listener?.newConnectionHandler = { [weak self] connection in
                    self?.handleConnection(connection)
                }

                // Ждём .ready — только после этого порт реально принимает соединения.
                // ВАЖНО: обнуляем handler сразу после первого resume, иначе
                // последующий .cancelled (при stopServer) вызовет двойной resume → краш.
                listener?.stateUpdateHandler = { [weak self] state in
                    switch state {
                    case .ready:
                        self?.listener?.stateUpdateHandler = nil
                        cont.resume()
                    case .failed(let error):
                        self?.listener?.stateUpdateHandler = nil
                        cont.resume(throwing: error)
                    case .cancelled:
                        // Достигается только если cancelled до .ready
                        self?.listener?.stateUpdateHandler = nil
                        cont.resume(throwing: LocalCallbackServerError.serverStartFailed)
                    default:
                        break
                    }
                }

                listener?.start(queue: .global(qos: .userInitiated))
            } catch {
                cont.resume(throwing: error)
            }
        }
    }

    /// Ждёт входящего GET-запроса с ?code=XXX и возвращает код.
    /// Вызывать ПОСЛЕ start() и ПОСЛЕ открытия браузера.
    func waitForAuthorizationCode() async throws -> String {
        try await withCheckedThrowingContinuation { continuation in
            lock.withLock { self.codeContinuation = continuation }
        }
    }

    func stopServer() {
        listener?.cancel()
        listener = nil
    }

    // MARK: - Private

    private func handleConnection(_ connection: NWConnection) {
        connection.start(queue: .global(qos: .userInitiated))
        connection.receive(minimumIncompleteLength: 1, maximumLength: 4096) { [weak self] data, _, _, error in
            guard let self else { return }

            if let data, let request = String(data: data, encoding: .utf8) {
                if let code = self.extractCode(from: request) {
                    // Ждём завершения отправки (contentProcessed) прежде чем закрыть соединение.
                    // Без этого браузер получает ERR_CONNECTION_REFUSED вместо страницы успеха.
                    self.sendSuccessResponse(to: connection) { [weak self] in
                        connection.cancel()
                        self?.stopServer()
                        self?.resumeContinuation(with: .success(code))
                    }
                } else {
                    connection.cancel()
                    self.stopServer()
                    self.resumeContinuation(with: .failure(LocalCallbackServerError.invalidCallback))
                }
            } else if let error {
                connection.cancel()
                self.stopServer()
                self.resumeContinuation(with: .failure(error))
            }
        }
    }

    private func resumeContinuation(with result: Result<String, Error>) {
        lock.withLock {
            guard let cont = codeContinuation else { return }
            codeContinuation = nil
            switch result {
            case .success(let code): cont.resume(returning: code)
            case .failure(let error): cont.resume(throwing: error)
            }
        }
    }

    private func extractCode(from httpRequest: String) -> String? {
        guard let firstLine = httpRequest.components(separatedBy: "\r\n").first else { return nil }
        let parts = firstLine.components(separatedBy: " ")
        guard parts.count >= 2,
              let urlComponents = URLComponents(string: "http://localhost" + parts[1]),
              let code = urlComponents.queryItems?.first(where: { $0.name == "code" })?.value
        else { return nil }
        return code
    }

    private func sendSuccessResponse(to connection: NWConnection, completion: @escaping () -> Void) {
        let html = """
        <!DOCTYPE html>
        <html>
        <head><meta charset="utf-8"><title>Zoom Quick Meeting</title></head>
        <body style="font-family:-apple-system;text-align:center;padding:60px;background:#1a1a1a;color:#fff">
        <h1 style="font-size:48px">✅</h1>
        <h2>Авторизация успешна</h2>
        <p style="color:#aaa">Вернитесь в приложение Zoom Quick Meeting.<br>Это окно можно закрыть.</p>
        <script>setTimeout(()=>window.close(),2000)</script>
        </body>
        </html>
        """
        let response = "HTTP/1.1 200 OK\r\nContent-Type: text/html; charset=utf-8\r\nContent-Length: \(html.utf8.count)\r\nConnection: close\r\n\r\n\(html)"
        // contentProcessed: вызываем completion только после того как данные реально отправлены
        connection.send(
            content: Data(response.utf8),
            contentContext: .finalMessage,
            isComplete: true,
            completion: .contentProcessed { _ in completion() }
        )
    }
}
