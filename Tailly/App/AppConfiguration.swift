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

    /// Short version plus build number, used as part of push-token sync
    /// deduplication so a new app build re-registers a known token once.
    static var appVersion: String {
        let version = Bundle.main.object(
            forInfoDictionaryKey: "CFBundleShortVersionString"
        ) as? String ?? "0"
        let build = Bundle.main.object(
            forInfoDictionaryKey: "CFBundleVersion"
        ) as? String ?? "0"
        return "\(version)(\(build))"
    }
}
