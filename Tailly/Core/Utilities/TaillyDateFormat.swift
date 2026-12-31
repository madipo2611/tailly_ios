import Foundation

enum TaillyDateFormat {
    static func date(from raw: String) -> Date? {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = formatter.date(from: raw) { return date }
        formatter.formatOptions = [.withInternetDateTime]
        return formatter.date(from: raw)
    }

    static func relative(_ raw: String) -> String {
        guard let date = date(from: raw) else { return "" }
        let seconds = max(0, Int(Date().timeIntervalSince(date)))
        switch seconds {
        case ..<60:
            return "только что"
        case ..<3_600:
            return "\(seconds / 60) мин назад"
        case ..<86_400:
            return "\(seconds / 3_600) ч назад"
        case ..<604_800:
            return "\(seconds / 86_400) дн назад"
        default:
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "ru_RU")
            formatter.dateFormat = "dd.MM.yyyy"
            return formatter.string(from: date)
        }
    }

    static func compact(_ raw: String) -> String {
        guard let date = date(from: raw) else { return "" }
        let seconds = max(0, Int(Date().timeIntervalSince(date)))
        switch seconds {
        case ..<60:
            return "сейчас"
        case ..<3_600:
            return "\(seconds / 60) мин"
        case ..<86_400:
            return "\(seconds / 3_600) ч"
        case ..<604_800:
            return "\(seconds / 86_400) дн"
        default:
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "ru_RU")
            formatter.dateFormat = "dd.MM.yy"
            return formatter.string(from: date)
        }
    }
}
