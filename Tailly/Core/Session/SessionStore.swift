import Combine
import Foundation
import Security

final class SessionStore: ObservableObject {
    @Published private(set) var isRestoring = true
    @Published private(set) var isAuthenticated = false

    private let accessKey = "ru.tailly.ios.access-token"
    private let refreshKey = "ru.tailly.ios.refresh-token"

    var accessToken: String? { Keychain.value(for: accessKey) }
    var refreshToken: String? { Keychain.value(for: refreshKey) }

    func restore() async {
        let authenticated = accessToken != nil
        publish {
            self.isAuthenticated = authenticated
            self.isRestoring = false
        }
    }

    func save(accessToken: String, refreshToken: String) {
        Keychain.save(accessToken, for: accessKey)
        Keychain.save(refreshToken, for: refreshKey)
        publish { self.isAuthenticated = true }
    }

    func replaceAccessToken(_ token: String) {
        Keychain.save(token, for: accessKey)
    }

    func signOut() {
        Keychain.remove(accessKey)
        Keychain.remove(refreshKey)
        URLCache.shared.removeAllCachedResponses()
        publish { self.isAuthenticated = false }
    }

    private func publish(_ update: @escaping () -> Void) {
        if Thread.isMainThread {
            update()
        } else {
            DispatchQueue.main.async(execute: update)
        }
    }
}

enum Keychain {
    private static let service = "ru.tailly.ios.session"

    static func save(_ value: String, for key: String) {
        let data = Data(value.utf8)
        let query: [CFString: Any] = [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: service,
            kSecAttrAccount: key
        ]
        let attributes: [CFString: Any] = [
            kSecValueData: data,
            kSecAttrAccessible: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
            kSecAttrSynchronizable: false
        ]
        let status = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
        guard status == errSecItemNotFound else { return }

        var item = query
        for (key, value) in attributes {
            item[key] = value
        }
        SecItemAdd(item as CFDictionary, nil)
    }

    static func value(for key: String) -> String? {
        if let value = read(key, service: service) {
            return value
        }
        // Migrate tokens created by the pre-1.8 scaffold, which did not use a service.
        if let legacy = read(key, service: nil) {
            save(legacy, for: key)
            deleteLegacy(key)
            return legacy
        }
        return nil
    }

    static func remove(_ key: String) {
        delete(key, service: service)
        deleteLegacy(key)
    }

    private static func read(_ key: String, service: String?) -> String? {
        var query: [CFString: Any] = [
            kSecClass: kSecClassGenericPassword,
            kSecAttrAccount: key,
            kSecReturnData: true,
            kSecMatchLimit: kSecMatchLimitOne,
            kSecAttrSynchronizable: false
        ]
        if let service {
            query[kSecAttrService] = service
        }
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        guard status == errSecSuccess, let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    private static func delete(_ key: String, service: String) {
        SecItemDelete([
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: service,
            kSecAttrAccount: key
        ] as CFDictionary)
    }

    private static func deleteLegacy(_ key: String) {
        SecItemDelete([
            kSecClass: kSecClassGenericPassword,
            kSecAttrAccount: key,
            kSecAttrSynchronizable: false
        ] as CFDictionary)
    }
}
