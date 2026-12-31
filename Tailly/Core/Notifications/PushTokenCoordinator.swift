import Combine
import Foundation
import UIKit

protocol PushTokenAPI: Sendable {
    func registerPushToken(token: String, environment: PushEnvironment) async throws
    func unregisterPushToken(token: String, environment: PushEnvironment) async throws
}

/// Keeps the APNs token registered with the signed-in account.
///
/// Every network operation goes through one serialized loop. The coordinator
/// remembers only the token/environment/version that the server acknowledged
/// for the current session, so duplicate triggers are cheap and a new session
/// always registers the token again.
@MainActor
final class PushTokenCoordinator: ObservableObject {
    enum ServerState: Equatable {
        case idle
        case waitingForToken
        case syncing
        case registered
        case failed(String)
    }

    @Published private(set) var serverState: ServerState = .idle

    var canRetryServerSync: Bool {
        if case .failed = serverState { return true }
        return false
    }

    private struct SyncKey: Equatable {
        let sessionGeneration: Int
        let token: String
        let environment: PushEnvironment
        let appVersion: String
    }

    private let api: PushTokenAPI
    private let session: SessionStore
    private let environment: PushEnvironment
    private let appVersion: String
    private let logoutTimeout: TimeInterval

    private weak var push: PushNotificationManager?
    private var freshToken: String?
    private var lastSyncedKey: SyncKey?
    private var syncTask: Task<Void, Never>?
    private var needsSync = false
    private var isLoggingOut = false
    private var cancellables = Set<AnyCancellable>()

    init(
        api: PushTokenAPI,
        session: SessionStore,
        environment: PushEnvironment,
        appVersion: String,
        logoutTimeout: TimeInterval = 2
    ) {
        self.api = api
        self.session = session
        self.environment = environment
        self.appVersion = appVersion
        self.logoutTimeout = logoutTimeout
        observeSession()
    }

    /// Connects the manager that receives APNs callbacks and the shared
    /// authenticated GraphQL client. Safe to call once at app composition.
    func attach(to push: PushNotificationManager) {
        self.push = push

        push.freshTokenPublisher
            .compactMap { $0 }
            .sink { [weak self] token in
                Task { @MainActor [weak self] in
                    self?.tokenDidChange(token)
                }
            }
            .store(in: &cancellables)

        // Foreground is a retry opportunity as well as a reminder to sync a
        // token that arrived while the app was in the background. Permission
        // is not requested here; the manager only re-registers APNs if the
        // user has already granted it.
        NotificationCenter.default
            .publisher(for: UIApplication.didBecomeActiveNotification)
            .sink { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.appDidBecomeActive()
                }
            }
            .store(in: &cancellables)

        if let token = push.freshDeviceToken {
            tokenDidChange(token)
        }
    }

    /// Called after APNs returns a token (or by tests). Keeping the token here
    /// holds the intent when the user has not signed in yet.
    func tokenDidChange(_ token: String) {
        let normalized = token
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        guard !normalized.isEmpty else { return }
        freshToken = normalized
        scheduleSync()
    }

    /// Explicit retry from Settings. Normal triggers are deduplicated.
    func retryNow() {
        scheduleSync()
    }

    /// A foreground event retries a previously failed sync and uploads a token
    /// that is known but not yet acknowledged for this session.
    func appDidBecomeActive() {
        scheduleSync()
    }

    /// Unregisters this device's token before the caller clears the local
    /// session. The network cleanup is bounded; local logout always completes.
    /// The APNs token itself is a device/app value and remains in Keychain.
    func logOut() async {
        guard !isLoggingOut else { return }
        isLoggingOut = true
        needsSync = false

        let token = push?.deviceToken ?? freshToken

        // Let an in-flight register finish (or be cancelled) before removing
        // the row, so a late registration cannot win the race against logout.
        if let syncTask {
            syncTask.cancel()
            await runWithTimeout(seconds: logoutTimeout) {
                await syncTask.value
            }
        }

        if session.isAuthenticated, let token, !token.isEmpty {
            let api = self.api
            let environment = self.environment
            await runWithTimeout(seconds: logoutTimeout) {
                _ = try? await api.unregisterPushToken(
                    token: token,
                    environment: environment
                )
            }
        }

        resetLocalState()
        session.signOut()
        isLoggingOut = false
    }

    // MARK: - Session and sync loop

    private func observeSession() {
        session.$isAuthenticated
            .sink { [weak self] authenticated in
                Task { @MainActor [weak self] in
                    self?.handleSessionChange(authenticated: authenticated)
                }
            }
            .store(in: &cancellables)
    }

    private func handleSessionChange(authenticated: Bool) {
        if authenticated {
            isLoggingOut = false
            scheduleSync()
        } else {
            // Forced sign-out (401, failed refresh) only clears local state.
            // The backend owns cleanup for tokens it can no longer authenticate.
            resetLocalState()
            isLoggingOut = false
        }
    }

    private func scheduleSync() {
        guard !isLoggingOut else { return }
        guard session.isAuthenticated else {
            serverState = .idle
            return
        }
        guard freshToken != nil else {
            if serverState != .syncing {
                serverState = .waitingForToken
            }
            return
        }

        needsSync = true
        guard syncTask == nil else { return }
        syncTask = Task { [weak self] in
            guard let self else { return }
            await self.runSyncLoop()
        }
    }

    private func runSyncLoop() async {
        while needsSync {
            needsSync = false
            await performSync()
        }
        syncTask = nil
    }

    private func performSync() async {
        guard !isLoggingOut, session.isAuthenticated else { return }
        guard let token = freshToken else {
            serverState = .waitingForToken
            return
        }

        let generation = session.sessionGeneration
        let key = SyncKey(
            sessionGeneration: generation,
            token: token,
            environment: environment,
            appVersion: appVersion
        )
        if lastSyncedKey == key {
            serverState = .registered
            return
        }

        serverState = .syncing
        do {
            try await api.registerPushToken(token: token, environment: environment)
            guard !Task.isCancelled,
                  !isLoggingOut,
                  session.isAuthenticated,
                  session.sessionGeneration == generation else {
                return
            }
            lastSyncedKey = key
            serverState = .registered
        } catch is CancellationError {
            return
        } catch {
            guard !Task.isCancelled,
                  !isLoggingOut,
                  session.isAuthenticated,
                  session.sessionGeneration == generation else {
                return
            }
            if let error = error as? GraphQLError, error.isAuthenticationFailure {
                // GraphQLClient normally signs out in this case; the session
                // observer then clears the local state without calling the API.
                serverState = .idle
            } else {
                serverState = .failed(error.localizedDescription)
            }
        }
    }

    private func resetLocalState() {
        needsSync = false
        lastSyncedKey = nil
        serverState = .idle
    }

    /// Runs `operation` for at most `seconds`, then resumes the caller even if
    /// the operation is still hanging. Cancellation is best-effort.
    private func runWithTimeout(
        seconds: TimeInterval,
        operation: @escaping @Sendable () async -> Void
    ) async {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            let gate = CompletionGate(continuation)
            let work = Task {
                await operation()
                gate.finish()
            }
            DispatchQueue.global(qos: .userInitiated).asyncAfter(deadline: .now() + seconds) {
                work.cancel()
                gate.finish()
            }
        }
    }
}

private final class CompletionGate: @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<Void, Never>?

    init(_ continuation: CheckedContinuation<Void, Never>) {
        self.continuation = continuation
    }

    func finish() {
        lock.lock()
        let continuation = self.continuation
        self.continuation = nil
        lock.unlock()
        continuation?.resume()
    }
}
