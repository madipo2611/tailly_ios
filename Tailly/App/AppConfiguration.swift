import Foundation

enum AppConfiguration {
    static let graphQLEndpoint = URL(string: "https://tailly.ru/query")!
    static let webSocketEndpoint = URL(string: "wss://tailly.ru/ws")!
    static let webSocketOrigin = "https://tailly.ru"
    static let webSocketSubprotocol = "graphql-transport-ws"
    static let uploadHost = "s3.regru.cloud"
    static let maxImageUploadBytes = 20 * 1_024 * 1_024
    static let maxVideoUploadBytes = 100 * 1_024 * 1_024
    static let maxAvatarUploadBytes = 10 * 1_024 * 1_024
    static let maxVideoDurationSeconds = 30
    static let pageSize = 20
}
