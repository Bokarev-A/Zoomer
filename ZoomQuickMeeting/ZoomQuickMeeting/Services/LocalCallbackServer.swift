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

final class LocalCallbackServer {
    private let port: UInt16 = 3000
    private var listener: NWListener?
    private var continuation: CheckedContinuation<String, Error>?

    func waitForAuthorizationCode() async throws -> String {
        try await withCheckedThrowingContinuation { continuation in
            self.continuation = continuation
            do {
                try startServer()
            } catch {
                continuation.resume(throwing: error)
            }
        }
    }

    private func startServer() throws {
        let params = NWParameters.tcp
        params.requiredLocalEndpoint = NWEndpoint.hostPort(
            host: NWEndpoint.Host("127.0.0.1"),
            port: NWEndpoint.Port(rawValue: port)!
        )

        listener = try NWListener(using: params)
        listener?.newConnectionHandler = { [weak self] connection in
            self?.handleConnection(connection)
        }
        listener?.start(queue: .global(qos: .userInitiated))
    }

    private func handleConnection(_ connection: NWConnection) {
        connection.start(queue: .global(qos: .userInitiated))
        connection.receive(minimumIncompleteLength: 1, maximumLength: 4096) { [weak self] data, _, _, error in
            guard let self else { return }

            if let data, let request = String(data: data, encoding: .utf8) {
                if let code = self.extractCode(from: request) {
                    self.sendSuccessResponse(to: connection)
                    connection.cancel()
                    self.stopServer()
                    self.continuation?.resume(returning: code)
                    self.continuation = nil
                } else {
                    connection.cancel()
                    self.stopServer()
                    self.continuation?.resume(throwing: LocalCallbackServerError.invalidCallback)
                    self.continuation = nil
                }
            } else if let error {
                connection.cancel()
                self.stopServer()
                self.continuation?.resume(throwing: error)
                self.continuation = nil
            }
        }
    }

    private func extractCode(from httpRequest: String) -> String? {
        // HTTP GET line format: "GET /?code=XXX HTTP/1.1"
        guard let firstLine = httpRequest.components(separatedBy: "\r\n").first else { return nil }
        let parts = firstLine.components(separatedBy: " ")
        guard parts.count >= 2 else { return nil }

        let path = parts[1]
        guard let urlComponents = URLComponents(string: "http://localhost" + path),
              let codeItem = urlComponents.queryItems?.first(where: { $0.name == "code" }),
              let code = codeItem.value else { return nil }

        return code
    }

    private func sendSuccessResponse(to connection: NWConnection) {
        let html = """
        <!DOCTYPE html>
        <html>
        <head><meta charset="utf-8"><title>Zoom Quick Meeting</title></head>
        <body style="font-family:-apple-system;text-align:center;padding:60px">
        <h1>✅ Авторизация успешна</h1>
        <p>Вернитесь в приложение Zoom Quick Meeting.</p>
        <script>window.close();</script>
        </body>
        </html>
        """
        let response = """
        HTTP/1.1 200 OK\r\n\
        Content-Type: text/html; charset=utf-8\r\n\
        Content-Length: \(html.utf8.count)\r\n\
        Connection: close\r\n\
        \r\n\
        \(html)
        """
        let responseData = Data(response.utf8)
        connection.send(content: responseData, completion: .idempotent)
    }

    func stopServer() {
        listener?.cancel()
        listener = nil
    }
}
