import Foundation

/// Maps the custom keys of an APNs payload to an app route.
/// The payload contract is documented in docs/APNS.md.
enum PushNotificationRouter {
    static func route(from userInfo: [AnyHashable: Any]) -> AppRoute? {
        guard let rawType = userInfo["type"] as? String else { return nil }
        switch rawType.lowercased() {
        case "message":
            guard let chatID = integerValue(userInfo["chatId"]) else { return nil }
            return .chat(ChatRoute(chatId: chatID, participant: nil))
        case "follow", "like", "reaction", "story_reaction", "reply", "notification":
            return .notifications
        default:
            return nil
        }
    }

    private static func integerValue(_ value: Any?) -> Int? {
        if let value = value as? Int {
            return value
        }
        if let value = value as? NSNumber {
            return value.intValue
        }
        if let value = value as? String {
            return Int(value)
        }
        return nil
    }
}
