import Combine
import Foundation
import Security

final class SessionStore: ObservableObject {
    @Published private(set) var isRestoring = true
    @Published private(set) var isAuthenticated = false

    private let accessKey = "ru.tailly.ios.access-token"
    private let refreshKey = "ru.tailly.ios.refresh-token"
    private let stateLock = NSLock()
    private var version = 0
    private var generation = 0

    var accessToken: String? { Keychain.value(for: accessKey) }
    var refreshToken: String? { Keychain.value(for: refreshKey) }

    /// Incremented on login, logout and every successful token rotation.
    /// In-flight refreshes compare this before writing tokens back.
    var sessionVersion: Int {
        stateLock.lock()
        defer { stateLock.unlock() }
        return version
    }

    /// Incremented only when a user logs in or out. Token rotation changes
    /// `sessionVersion` but keeps this generation, so concurrent requests can
    /// reuse a freshly rotated token without confusing it with a new session.
    var sessionGeneration: Int {
        stateLock.lock()
        defer { stateLock.unlock() }
        return generation
    }

    func restore() async {
        let authenticated = accessToken != nil
        publish {
            self.isAuthenticated = authenticated
            self.isRestoring = false
        }
    }

    @discardableResult
    func save(accessToken: String, refreshToken: String) -> Bool {
        stateLock.lock()
        let accessSaved = Keychain.save(accessToken, for: accessKey)
        let refreshSaved = accessSaved && Keychain.save(refreshToken, for: refreshKey)
        guard accessSaved, refreshSaved else {
            Keychain.remove(accessKey)
            Keychain.remove(refreshKey)
            stateLock.unlock()
            return false
        }
        version += 1
        generation += 1
        stateLock.unlock()
        publish { self.isAuthenticated = true }
        return true
    }

    @discardableResult
    func saveRefreshedTokens(
        accessToken: String,
        refreshToken: String,
        expectedVersion: Int
    ) -> Bool {
        stateLock.lock()
        guard version == expectedVersion,
              Keychain.value(for: refreshKey) != nil else {
            stateLock.unlock()
            return false
        }
        let accessSaved = Keychain.save(accessToken, for: accessKey)
        let refreshSaved = accessSaved && Keychain.save(refreshToken, for: refreshKey)
        guard accessSaved, refreshSaved else {
            Keychain.remove(accessKey)
            Keychain.remove(refreshKey)
            stateLock.unlock()
            return false
        }
        version += 1
        stateLock.unlock()
        publish { self.isAuthenticated = true }
        return true
    }

    func replaceAccessToken(_ token: String) {
        stateLock.lock()
        if Keychain.save(token, for: accessKey) {
            version += 1
        }
        stateLock.unlock()
    }

    func signOut() {
        stateLock.lock()
        version += 1
        generation += 1
        Keychain.remove(accessKey)
        Keychain.remove(refreshKey)
        stateLock.unlock()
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

    @discardableResult
    static func save(_ value: String, for key: String) -> Bool {
        let data = Data(value.utf8)
        let query: [CFString: Any] = [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: service,
            kSecAttrAccount: key
        ]
        let attributes: [CFString: Any] = [
            kSecValueData: data,
            kSecAttrAccessible: kSecAttrAccessibleWhenUnlockedThisDeviceOnly,
            kSecAttrSynchronizable: false
        ]
        let status = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
        if status == errSecSuccess {
            return true
        }
        guard status == errSecItemNotFound else {
            return false
        }

        var item = query
        for (key, value) in attributes {
            item[key] = value
        }
        return SecItemAdd(item as CFDictionary, nil) == errSecSuccess
    }

    static func value(for key: String) -> String? {
        if let value = read(key, service: service) {
            return value
        }
        // Migrate tokens created by the pre-1.8 scaffold, which did not use a service.
        if let legacy = read(key, service: nil) {
            if save(legacy, for: key) {
                deleteLegacy(key)
            }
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
