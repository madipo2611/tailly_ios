import Foundation

/// The APNs environment is a property of the signed build, not of the token
/// contents. Production/TestFlight/App Store builds use APNs production while
/// development builds use APNs sandbox.
enum PushEnvironment: String, Equatable, Sendable {
    case sandbox
    case production

    /// Value of the GraphQL `PushEnvironment` enum.
    var graphQLValue: String {
        rawValue.uppercased()
    }

    static var current: PushEnvironment {
        resolve(
            configuredValue: Bundle.main.object(forInfoDictionaryKey: "APNSEnvironment") as? String,
            isDebugBuild: isDebugBuild
        )
    }

    /// Resolution is explicit and injectable so it can be covered by unit tests.
    /// Recognized values of the `APNS_ENVIRONMENT` build setting win over the
    /// compile-time fallback. Unknown or unexpanded values fall back to the
    /// Debug/Release configuration.
    static func resolve(configuredValue: String?, isDebugBuild: Bool) -> PushEnvironment {
        let normalized = configuredValue?
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        guard let normalized else {
            return isDebugBuild ? .sandbox : .production
        }
        switch normalized {
        case "development", "sandbox", "debug":
            return .sandbox
        case "production", "release":
            return .production
        default:
            return isDebugBuild ? .sandbox : .production
        }
    }

    private static var isDebugBuild: Bool {
        #if DEBUG
        return true
        #else
        return false
        #endif
    }
}
