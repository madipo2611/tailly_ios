import Combine
import Foundation
import UIKit
import UserNotifications

/// Requests notification permission, registers for remote notifications,
/// stores the APNs token and routes notification taps. Uploading the token to
/// the backend is handled by `PushTokenCoordinator`.
final class PushNotificationManager: NSObject, ObservableObject {
    static let shared = PushNotificationManager()

    @Published private(set) var authorizationStatus: UNAuthorizationStatus = .notDetermined
    @Published private(set) var deviceToken: String?
    /// APNs token received in this process. A token restored from Keychain is
    /// not considered fresh until APNs confirms it again.
    @Published private(set) var freshDeviceToken: String?
    @Published private(set) var isRegistering = false
    @Published private(set) var lastRegistrationError: String?
    @Published private(set) var pendingRoute: AppRoute?

    private let tokenKey = "ru.tailly.ios.apns-token"

    override init() {
        deviceToken = Keychain.value(for: tokenKey)
        super.init()
    }

    var freshTokenPublisher: AnyPublisher<String?, Never> {
        $freshDeviceToken.eraseToAnyPublisher()
    }

    func refreshAuthorizationStatus(registerIfAuthorized: Bool = false) {
        UNUserNotificationCenter.current().getNotificationSettings { [weak self] settings in
            guard let self else { return }
            let status = settings.authorizationStatus
            self.publish {
                self.authorizationStatus = status
                if registerIfAuthorized,
                   Self.canRegisterForRemoteNotifications(status),
                   !self.isRegistering {
                    self.registerForRemoteNotifications()
                }
            }
        }
    }

    func requestAuthorization() {
        UNUserNotificationCenter.current().requestAuthorization(
            options: [.alert, .sound, .badge]
        ) { [weak self] granted, error in
            guard let self else { return }
            self.publish {
                if granted {
                    self.authorizationStatus = .authorized
                    self.lastRegistrationError = nil
                    self.registerForRemoteNotifications()
                } else {
                    if let error {
                        self.lastRegistrationError = error.localizedDescription
                    }
                    self.refreshAuthorizationStatus()
                }
            }
        }
    }

    func registerForRemoteNotifications() {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            guard Self.canRegisterForRemoteNotifications(self.authorizationStatus) else {
                self.lastRegistrationError = "Сначала разрешите уведомления."
                return
            }
            self.isRegistering = true
            self.lastRegistrationError = nil
            UIApplication.shared.registerForRemoteNotifications()

            DispatchQueue.main.asyncAfter(deadline: .now() + 10) { [weak self] in
                guard let self, self.isRegistering else { return }
                self.isRegistering = false
                self.lastRegistrationError = "APNs не ответил. Проверьте Push Notifications capability и подпись сборки."
            }
        }
    }

    func didRegister(deviceToken data: Data) {
        let token = data.map { String(format: "%02x", $0) }.joined()
        let saved = Keychain.save(token, for: tokenKey)
        publish {
            self.deviceToken = token
            self.freshDeviceToken = token
            self.isRegistering = false
            self.lastRegistrationError = saved
                ? nil
                : "Не удалось сохранить APNs-токен в Keychain."
        }
    }

    func didFailToRegister(_ error: Error) {
        let message = error.localizedDescription
        let friendly: String
        if message.contains("aps-environment") || message.lowercased().contains("entitlement") {
            friendly = "APNs недоступен: в сборке нет Push Notifications capability."
        } else if message.lowercased().contains("not supported") {
            friendly = "APNs недоступен в этой среде. Проверьте подпись и capability."
        } else {
            friendly = "Не удалось зарегистрировать APNs: \(message)"
        }
        publish {
            self.isRegistering = false
            self.lastRegistrationError = friendly
        }
    }

    func takePendingRoute() -> AppRoute? {
        let route = pendingRoute
        pendingRoute = nil
        return route
    }

    func clearPendingRoute() {
        pendingRoute = nil
    }

    private static func canRegisterForRemoteNotifications(_ status: UNAuthorizationStatus) -> Bool {
        status == .authorized || status == .provisional || status == .ephemeral
    }

    private func publish(_ update: @escaping () -> Void) {
        if Thread.isMainThread {
            update()
        } else {
            DispatchQueue.main.async(execute: update)
        }
    }
}

extension PushNotificationManager: UNUserNotificationCenterDelegate {
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .sound])
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        guard response.actionIdentifier == UNNotificationDefaultActionIdentifier else {
            completionHandler()
            return
        }
        let route = PushNotificationRouter.route(
            from: response.notification.request.content.userInfo
        )
        DispatchQueue.main.async { [weak self] in
            if let route {
                self?.pendingRoute = route
            }
            center.setBadgeCount(0, withCompletionHandler: nil)
            completionHandler()
        }
    }
}
