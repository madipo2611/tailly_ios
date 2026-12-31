import Foundation
import SwiftUI

struct GraphQLError: LocalizedError {
    let message: String
    let isAuthenticationFailure: Bool

    init(message: String, isAuthenticationFailure: Bool = false) {
        self.message = message
        self.isAuthenticationFailure = isAuthenticationFailure
    }

    var errorDescription: String? { message }
}

struct GraphQLUpload {
    let data: Data
    let filename: String
    let mimeType: String
}

private struct GraphQLRequest: Encodable { let query: String; let variables: [String: JSONValue]? }
private struct GraphQLResponse<Result: Decodable>: Decodable { let data: Result?; let errors: [GraphQLErrorPayload]? }
private struct GraphQLErrorPayload: Decodable {
    let message: String
    let extensions: Extensions?
    struct Extensions: Decodable { let code: String? }
    var isUnauthenticated: Bool { extensions?.code?.uppercased() == "UNAUTHENTICATED" || message.uppercased().contains("UNAUTHENTICATED") }
}

private actor RefreshCoordinator {
    private var task: Task<Void, Error>?
    func refresh(_ operation: @escaping @Sendable () async throws -> Void) async throws {
        if let task { return try await task.value }
        let task = Task { try await operation() }
        self.task = task
        defer { self.task = nil }
        try await task.value
    }
}

final class GraphQLClient: @unchecked Sendable {
    let session: SessionStore
    let urlSession: URLSession
    let endpoint: URL
    private let refreshCoordinator = RefreshCoordinator()

    init(session: SessionStore, urlSession: URLSession = .shared, endpoint: URL = AppConfiguration.graphQLEndpoint) {
        self.session = session; self.urlSession = urlSession; self.endpoint = endpoint
    }

    func perform<Result: Decodable>(_ operation: String, variables: [String: JSONValue]? = nil) async throws -> Result {
        try await refreshAccessTokenIfNeeded()
        return try await perform(operation, variables: variables, upload: nil, retryingAfterRefresh: true)
    }

    /// Performs a public auth operation without attempting to refresh a session.
    /// This keeps an invalid-login error from being mistaken for an expired session.
    func performWithoutAuthRefresh<Result: Decodable>(_ operation: String, variables: [String: JSONValue]? = nil) async throws -> Result {
        try await perform(
            operation,
            variables: variables,
            upload: nil,
            retryingAfterRefresh: false,
            includeAuthorization: false
        )
    }

    /// Sends a request compliant with the GraphQL multipart request specification.
    /// `variableName` is a top-level variable such as `content` or `video`.
    func performUpload<Result: Decodable>(_ operation: String, variables: [String: JSONValue], upload: GraphQLUpload, variableName: String) async throws -> Result {
        try await refreshAccessTokenIfNeeded()
        var variables = variables
        variables[variableName] = .null
        return try await perform(operation, variables: variables, upload: (upload, variableName), retryingAfterRefresh: true)
    }

    /// Returns a fresh access token for transports that authenticate at handshake
    /// time, such as the GraphQL WebSocket connection.
    func accessTokenForWebSocket(forceRefresh: Bool = false) async throws -> String {
        if forceRefresh {
            try await refreshAccessToken(force: true, failingAccessToken: nil)
        } else {
            try await refreshAccessTokenIfNeeded()
        }
        guard let token = session.accessToken else {
            throw GraphQLError(message: "Сессия истекла", isAuthenticationFailure: true)
        }
        return token
    }

    private func perform<Result: Decodable>(_ operation: String, variables: [String: JSONValue]?, upload: (GraphQLUpload, String)?, retryingAfterRefresh: Bool, includeAuthorization: Bool = true) async throws -> Result {
        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        if includeAuthorization, let token = session.accessToken {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        if let upload {
            let boundary = "TaillyBoundary-\(UUID().uuidString)"
            request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
            request.httpBody = try multipartBody(operation: operation, variables: variables, upload: upload.0, variablePath: upload.1, boundary: boundary)
        } else {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try JSONEncoder().encode(GraphQLRequest(query: operation, variables: variables))
        }
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await urlSession.data(for: request)
        } catch {
            throw userFacingNetworkError(for: error)
        }
        guard let http = response as? HTTPURLResponse else { throw GraphQLError(message: "Некорректный ответ сервера") }
        if http.statusCode == 401, retryingAfterRefresh {
            try await refreshAccessToken(force: true, failingAccessToken: request.value(forHTTPHeaderField: "Authorization"))
            return try await perform(operation, variables: variables, upload: upload, retryingAfterRefresh: false)
        }
        if http.statusCode == 401, includeAuthorization {
            session.signOut()
            throw GraphQLError(
                message: "Сессия истекла. Войдите снова.",
                isAuthenticationFailure: true
            )
        }
        guard http.statusCode == 200 else { throw GraphQLError(message: serverErrorMessage(for: http.statusCode)) }
        let payload = try JSONDecoder().decode(GraphQLResponse<Result>.self, from: data)
        if let error = payload.errors?.first {
            if error.isUnauthenticated {
                if retryingAfterRefresh {
                    try await refreshAccessToken(force: true, failingAccessToken: request.value(forHTTPHeaderField: "Authorization"))
                    return try await perform(operation, variables: variables, upload: upload, retryingAfterRefresh: false)
                }
                if includeAuthorization {
                    session.signOut()
                    throw GraphQLError(
                        message: "Сессия истекла. Войдите снова.",
                        isAuthenticationFailure: true
                    )
                }
            }
            throw GraphQLError(message: error.message)
        }
        guard let result = payload.data else { throw GraphQLError(message: "GraphQL returned no data") }
        return result
    }

    private func refreshAccessTokenIfNeeded() async throws {
        guard let accessToken = session.accessToken, jwtExpiresSoon(accessToken) else { return }
        try await refreshAccessToken(force: false, failingAccessToken: nil)
    }

    private func refreshAccessToken(force: Bool, failingAccessToken: String?) async throws {
        guard session.refreshToken != nil else {
            throw GraphQLError(message: "Сессия истекла. Войдите снова.", isAuthenticationFailure: true)
        }
        let expectedGeneration = session.sessionGeneration
        do {
            try await refreshCoordinator.refresh { [weak self] in
                guard let self else { return }
                if self.session.sessionGeneration != expectedGeneration {
                    throw GraphQLError(
                        message: "Сессия изменилась. Повторите запрос.",
                        isAuthenticationFailure: false
                    )
                }
                if force, let failingAccessToken, self.session.accessToken.map({ "Bearer \($0)" }) != failingAccessToken { return }
                if !force, let token = self.session.accessToken, !self.jwtExpiresSoon(token) { return }
                guard let refreshToken = self.session.refreshToken else {
                    throw GraphQLError(
                        message: "Сессия истекла. Войдите снова.",
                        isAuthenticationFailure: true
                    )
                }
                let expectedVersion = self.session.sessionVersion
                try await self.requestTokenRefresh(
                    refreshToken: refreshToken,
                    expectedVersion: expectedVersion
                )
            }
        } catch let error as GraphQLError where error.isAuthenticationFailure {
            session.signOut()
            throw error
        }
    }

    private func requestTokenRefresh(refreshToken: String, expectedVersion: Int) async throws {
        struct RefreshResponse: Decodable { let refreshTokens: Tokens }
        struct Tokens: Decodable { let accessToken: String; let refreshToken: String }
        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"; request.setValue("application/json", forHTTPHeaderField: "Content-Type"); request.setValue("true", forHTTPHeaderField: "bypass-auth")
        request.httpBody = try JSONEncoder().encode(GraphQLRequest(query: GraphQLOperations.refreshTokens, variables: ["refreshToken": .string(refreshToken)]))
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await urlSession.data(for: request)
        } catch {
            throw userFacingNetworkError(for: error)
        }
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
            let statusCode = (response as? HTTPURLResponse)?.statusCode ?? 0
            throw GraphQLError(
                message: "Не удалось обновить сессию. Войдите снова.",
                isAuthenticationFailure: statusCode == 401 || statusCode == 403
            )
        }
        let payload = try JSONDecoder().decode(GraphQLResponse<RefreshResponse>.self, from: data)
        if payload.errors?.first != nil {
            throw GraphQLError(
                message: "Сессия истекла. Войдите снова.",
                isAuthenticationFailure: true
            )
        }
        guard let tokens = payload.data?.refreshTokens else {
            throw GraphQLError(message: "Сессия истекла. Войдите снова.", isAuthenticationFailure: true)
        }
        guard session.saveRefreshedTokens(
            accessToken: tokens.accessToken,
            refreshToken: tokens.refreshToken,
            expectedVersion: expectedVersion
        ) else {
            if session.sessionVersion != expectedVersion {
                throw GraphQLError(
                    message: "Сессия изменилась. Повторите запрос.",
                    isAuthenticationFailure: false
                )
            }
            session.signOut()
            throw GraphQLError(
                message: "Не удалось сохранить сессию. Войдите снова.",
                isAuthenticationFailure: true
            )
        }
    }

    private func multipartBody(operation: String, variables: [String: JSONValue]?, upload: GraphQLUpload, variablePath: String, boundary: String) throws -> Data {
        let operations = try JSONEncoder().encode(GraphQLRequest(query: operation, variables: variables))
        let map = try JSONEncoder().encode(["0": ["variables.\(variablePath)"]])
        var body = Data()
        func append(_ value: String) { body.append(Data(value.utf8)) }
        func field(_ name: String, _ value: Data) { append("--\(boundary)\r\nContent-Disposition: form-data; name=\"\(name)\"\r\nContent-Type: application/json\r\n\r\n"); body.append(value); append("\r\n") }
        field("operations", operations); field("map", map)
        append("--\(boundary)\r\nContent-Disposition: form-data; name=\"0\"; filename=\"\(upload.filename)\"\r\nContent-Type: \(upload.mimeType)\r\n\r\n")
        body.append(upload.data); append("\r\n--\(boundary)--\r\n")
        return body
    }

    private func jwtExpiresSoon(_ token: String, leeway: TimeInterval = 60) -> Bool {
        guard let part = token.split(separator: ".").dropFirst().first,
              let data = Data(base64Encoded: String(part).replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/").padding(toLength: ((part.count + 3) / 4) * 4, withPad: "=", startingAt: 0)),
              let payload = try? JSONSerialization.jsonObject(with: data) as? [String: Any], let expiration = payload["exp"] as? TimeInterval else { return true }
        return Date().timeIntervalSince1970 + leeway >= expiration
    }

    private func userFacingNetworkError(for error: Error) -> GraphQLError {
        guard let urlError = error as? URLError else { return GraphQLError(message: "Не удалось выполнить запрос. Повторите попытку.") }
        switch urlError.code {
        case .notConnectedToInternet, .networkConnectionLost, .dataNotAllowed, .internationalRoamingOff:
            return GraphQLError(message: "Нет подключения к интернету. Проверьте сеть и повторите попытку.")
        case .timedOut:
            return GraphQLError(message: "Сервер не ответил вовремя. Повторите попытку.")
        case .cannotConnectToHost, .cannotFindHost, .dnsLookupFailed:
            return GraphQLError(message: "Сервер временно недоступен. Повторите попытку позже.")
        default:
            return GraphQLError(message: "Не удалось выполнить запрос. Повторите попытку.")
        }
    }

    private func serverErrorMessage(for statusCode: Int) -> String {
        switch statusCode {
        case 500...599: return "Сервер временно недоступен. Повторите попытку позже."
        default: return "Не удалось выполнить запрос. Повторите попытку."
        }
    }
}

private struct GraphQLClientKey: EnvironmentKey { static let defaultValue = GraphQLClient(session: SessionStore()) }
extension EnvironmentValues { var graphQLClient: GraphQLClient { get { self[GraphQLClientKey.self] } set { self[GraphQLClientKey.self] = newValue } } }
