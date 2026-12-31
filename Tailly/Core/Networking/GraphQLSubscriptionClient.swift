import Foundation

/// Long-lived GraphQL subscription used by the chat screen.
///
/// The gateway (gqlgen) supports both legacy `graphql-ws` and the modern
/// `graphql-transport-ws` protocol. The web client already uses the modern
/// protocol, so the native client follows it and authenticates with a Bearer
/// header. The token is never placed in the URL.
enum TaillyMessageStream {
    static func listen(
        api: GraphQLClient,
        userId: Int,
        onMessage: @escaping @MainActor (Message) -> Void,
        onError: @escaping @MainActor (String) -> Void
    ) async {
        var attempt = 0
        var forceRefresh = false
        while !Task.isCancelled {
            do {
                try await connect(
                    api: api,
                    userId: userId,
                    forceRefresh: forceRefresh,
                    onMessage: onMessage
                )
                forceRefresh = true
                attempt = 0
            } catch is CancellationError {
                return
            } catch {
                guard !Task.isCancelled else { return }
                guard api.session.refreshToken != nil else { return }
                forceRefresh = true
                await onError("Соединение для сообщений переподключается…")
                attempt = min(attempt + 1, 5)
                let delay = min(30, pow(2, Double(attempt)))
                let jitter = Double.random(in: 0...0.75)
                try? await Task.sleep(nanoseconds: UInt64((delay + jitter) * 1_000_000_000))
            }
        }
    }

    private static func connect(
        api: GraphQLClient,
        userId: Int,
        forceRefresh: Bool,
        onMessage: @escaping @MainActor (Message) -> Void
    ) async throws {
        let token = try await api.accessTokenForWebSocket(forceRefresh: forceRefresh)
        let url = AppConfiguration.webSocketEndpoint

        var request = URLRequest(url: url)
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue(AppConfiguration.webSocketOrigin, forHTTPHeaderField: "Origin")
        request.setValue(AppConfiguration.webSocketSubprotocol, forHTTPHeaderField: "Sec-WebSocket-Protocol")

        let socket = URLSession.shared.webSocketTask(with: request)
        socket.resume()

        try await withTaskCancellationHandler {
            defer { socket.cancel(with: .goingAway, reason: nil) }
            try await send(connectionInit, on: socket)

            while !Task.isCancelled {
                let raw = try await socket.receive()
                let data: Data
                switch raw {
                case .string(let text):
                    data = Data(text.utf8)
                case .data(let payload):
                    data = payload
                @unknown default:
                    continue
                }

                let incoming = try JSONDecoder().decode(IncomingMessage.self, from: data)
                switch incoming.type {
                case "connection_ack":
                    try await send(
                        subscribeMessage(userId: userId),
                        on: socket
                    )
                case "next":
                    if let message = incoming.nextPayload?.data?.messageStream {
                        await onMessage(message)
                    }
                case "ping":
                    try await send(pong, on: socket)
                case "pong", "ka":
                    continue
                case "error":
                    let message = incoming.errorPayload?.first?.message
                        ?? incoming.nextPayload?.errors?.first?.message
                        ?? "Ошибка WebSocket-подписки"
                    throw MessageStreamError.server(message)
                case "complete":
                    throw MessageStreamError.completed
                case "connection_error":
                    throw MessageStreamError.server("Не удалось авторизовать WebSocket-соединение")
                default:
                    continue
                }
            }
        } onCancel: {
            socket.cancel(with: .goingAway, reason: nil)
        }
    }

    private static func send(_ text: String, on socket: URLSessionWebSocketTask) async throws {
        try await socket.send(.string(text))
    }

    private static let connectionInit = #"{"type":"connection_init"}"#
    private static let pong = #"{"type":"pong"}"#

    private static func subscribeMessage(userId: Int) throws -> String {
        struct Payload: Encodable {
            let query: String
            let variables: [String: Int]
        }
        struct Message: Encodable {
            let id: String
            let type: String
            let payload: Payload
        }
        let message = Message(
            id: "messages",
            type: "subscribe",
            payload: Payload(
                query: GraphQLOperations.messageStream,
                variables: ["userId": userId]
            )
        )
        let data = try JSONEncoder().encode(message)
        guard let string = String(data: data, encoding: .utf8) else {
            throw MessageStreamError.encoding
        }
        return string
    }

    private struct IncomingMessage: Decodable {
        let type: String
        let nextPayload: NextPayload?
        let errorPayload: [WireError]?

        private enum CodingKeys: String, CodingKey {
            case type
            case payload
        }

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            type = try container.decode(String.self, forKey: .type)
            nextPayload = try? container.decode(NextPayload.self, forKey: .payload)
            errorPayload = try? container.decode([WireError].self, forKey: .payload)
        }

        struct NextPayload: Decodable {
            let data: DataPayload?
            let errors: [WireError]?
        }

        struct DataPayload: Decodable {
            let messageStream: Message?
        }

        struct WireError: Decodable {
            let message: String
            let extensions: Extensions?

            struct Extensions: Decodable {
                let code: String?
            }
        }
    }

    private enum MessageStreamError: Error {
        case invalidURL
        case encoding
        case completed
        case server(String)
    }
}
