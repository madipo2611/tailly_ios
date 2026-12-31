import Foundation

enum TaillyValidation {
    static func usernameError(_ raw: String) -> String? {
        let value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let bytes = value.utf8.count
        if value.isEmpty { return "Введите имя пользователя." }
        if bytes < 3 || bytes > 30 {
            return "Имя пользователя должно содержать от 3 до 30 байт."
        }
        return nil
    }

    static func emailError(_ raw: String) -> String? {
        let value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if value.isEmpty { return "Введите email." }
        let pattern = #"^[A-Z0-9a-z._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}$"#
        if value.range(of: pattern, options: .regularExpression) == nil {
            return "Введите корректный email."
        }
        if value.utf8.count > 254 { return "Email слишком длинный." }
        return nil
    }

    static func passwordError(_ password: String) -> String? {
        if password.unicodeScalars.count < 8 {
            return "Пароль должен содержать не менее 8 символов."
        }
        if password.utf8.count > 72 {
            return "Пароль не должен превышать 72 байта."
        }
        return nil
    }

    static func friendlyMessage(for error: Error) -> String {
        let message = error.localizedDescription
        let lower = message.lowercased()

        if lower.contains("invalid email or password")
            || lower.contains("invalid credentials")
            || lower.contains("неверный email") {
            return "Неверный email или пароль."
        }
        if lower.contains("email") && lower.contains("confirm") {
            return "Подтвердите email по ссылке из письма, затем войдите."
        }
        if lower.contains("email") && (lower.contains("already") || lower.contains("exists") || lower.contains("занят")) {
            return "Этот email уже зарегистрирован."
        }
        if lower.contains("username") && (lower.contains("already") || lower.contains("exists") || lower.contains("taken")) {
            return "Имя пользователя уже занято."
        }
        if lower.contains("user is blocked") || lower.contains("заблокирован") {
            return "Аккаунт заблокирован."
        }
        if lower.contains("current password") || (lower.contains("old password") && lower.contains("invalid")) {
            return "Неверный текущий пароль."
        }
        if lower.contains("password") && lower.contains("least") {
            return "Пароль должен содержать не менее 8 символов."
        }
        return message
    }
}
