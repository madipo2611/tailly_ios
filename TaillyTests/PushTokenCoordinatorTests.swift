import XCTest
@testable import Tailly

@MainActor
final class PushTokenCoordinatorTests: XCTestCase {
    func testTokenReceivedBeforeLoginRegistersAfterLogin() async throws {
        let session = SessionStore()
        defer { session.signOut() }
        let api = PushTokenAPIFake()
        let coordinator = makeCoordinator(api: api, session: session)
        await settle()

        coordinator.tokenDidChange("  AABBCC  ")
        await settle()
        XCTAssertTrue(api.calls.isEmpty)

        session.save(accessToken: "access", refreshToken: "refresh")
        await waitUntil { coordinator.serverState == .registered }

        XCTAssertEqual(api.registerCalls.count, 1)
        XCTAssertEqual(api.registerCalls.first?.token, "aabbcc")
        XCTAssertEqual(api.registerCalls.first?.environment, .sandbox)
    }

    func testTokenReceivedAfterSessionRestoreRegisters() async throws {
        let session = SessionStore()
        defer { session.signOut() }
        session.save(accessToken: "access", refreshToken: "refresh")

        let api = PushTokenAPIFake()
        let coordinator = makeCoordinator(api: api, session: session)
        await session.restore()
        await settle()

        coordinator.tokenDidChange("aabb")
        await waitUntil { coordinator.serverState == .registered }

        XCTAssertEqual(api.registerCalls.count, 1)
        XCTAssertEqual(api.registerCalls.first?.token, "aabb")
    }

    func testDuplicateTriggersRegisterOnceAndNewTokenRegistersAgain() async throws {
        let session = SessionStore()
        defer { session.signOut() }
        let api = PushTokenAPIFake()
        let coordinator = makeCoordinator(api: api, session: session)
        await settle()

        session.save(accessToken: "access", refreshToken: "refresh")
        coordinator.tokenDidChange("aabb")
        coordinator.tokenDidChange("aabb")
        coordinator.appDidBecomeActive()
        coordinator.retryNow()
        await waitUntil {
            coordinator.serverState == .registered && api.registerCalls.count == 1
        }
        await settle()
        XCTAssertEqual(api.registerCalls.count, 1)

        coordinator.tokenDidChange("ccdd")
        await waitUntil {
            coordinator.serverState == .registered && api.registerCalls.count == 2
        }
        XCTAssertEqual(api.registerCalls.map(\.token), ["aabb", "ccdd"])
    }

    func testForcedSignOutClearsStateWithoutUnregisterAndNextLoginRegistersAgain() async throws {
        let session = SessionStore()
        defer { session.signOut() }
        let api = PushTokenAPIFake()
        let coordinator = makeCoordinator(api: api, session: session)
        await settle()

        session.save(accessToken: "access", refreshToken: "refresh")
        coordinator.tokenDidChange("aabb")
        await waitUntil { coordinator.serverState == .registered }

        // A 401/failed refresh calls SessionStore.signOut directly.
        session.signOut()
        await waitUntil { coordinator.serverState == .idle }
        XCTAssertTrue(api.unregisterCalls.isEmpty)

        session.save(accessToken: "access-2", refreshToken: "refresh-2")
        await waitUntil { api.registerCalls.count == 2 }
        XCTAssertEqual(coordinator.serverState, .registered)
        XCTAssertTrue(api.unregisterCalls.isEmpty)
    }

    func testNetworkFailureKeepsTokenAndAllowsRetry() async throws {
        let session = SessionStore()
        defer { session.signOut() }
        let api = PushTokenAPIFake()
        let coordinator = makeCoordinator(api: api, session: session)
        await settle()

        session.save(accessToken: "access", refreshToken: "refresh")
        api.setRegisterError(URLError(.notConnectedToInternet))
        coordinator.tokenDidChange("aabb")
        await waitUntil {
            if case .failed = coordinator.serverState { return true }
            return false
        }
        XCTAssertEqual(api.registerCalls.count, 1)

        api.setRegisterError(nil)
        coordinator.retryNow()
        await waitUntil { coordinator.serverState == .registered }

        XCTAssertEqual(api.registerCalls.map(\.token), ["aabb", "aabb"])
    }

    func testInFlightRegisterIsDrainedBeforeLogoutUnregister() async throws {
        let session = SessionStore()
        defer { session.signOut() }
        let api = PushTokenAPIFake()
        let coordinator = makeCoordinator(
            api: api,
            session: session,
            logoutTimeout: 0.2
        )
        await settle()

        session.save(accessToken: "access", refreshToken: "refresh")
        api.setRegisterHandler {
            try await Task.sleep(nanoseconds: 5_000_000_000)
        }
        coordinator.tokenDidChange("aabb")
        await waitUntil { api.registerCalls.count == 1 }

        await coordinator.logOut()

        XCTAssertEqual(api.calls.map(\.kind), [.register, .unregister])
        XCTAssertFalse(session.isAuthenticated)
    }

    func testLogoutUnregistersBeforeSignOutAndKeepsAPNsTokenInKeychain() async throws {
        let session = SessionStore()
        defer { session.signOut() }
        let api = PushTokenAPIFake()
        let push = PushNotificationManager()
        defer { Keychain.remove("ru.tailly.ios.apns-token") }
        let coordinator = makeCoordinator(api: api, session: session)
        coordinator.attach(to: push)
        await settle()

        session.save(accessToken: "access", refreshToken: "refresh")
        push.didRegister(deviceToken: Data([0xAA, 0xBB]))
        await waitUntil { coordinator.serverState == .registered }

        api.setUnregisterHandler {
            try await Task.sleep(nanoseconds: 300_000_000)
        }
        let logout = Task { await coordinator.logOut() }
        await waitUntil { api.unregisterCalls.count == 1 }

        // The unregister request must run while the local JWT still exists.
        XCTAssertTrue(session.isAuthenticated)

        await logout.value
        XCTAssertFalse(session.isAuthenticated)
        XCTAssertEqual(api.unregisterCalls.count, 1)
        XCTAssertEqual(push.deviceToken, "aabb")
        XCTAssertEqual(Keychain.value(for: "ru.tailly.ios.apns-token"), "aabb")
    }

    func testLogoutFinishesWhenUnregisterTimesOut() async throws {
        let session = SessionStore()
        defer { session.signOut() }
        let api = PushTokenAPIFake()
        let coordinator = makeCoordinator(
            api: api,
            session: session,
            logoutTimeout: 0.05
        )
        await settle()

        session.save(accessToken: "access", refreshToken: "refresh")
        coordinator.tokenDidChange("aabb")
        await waitUntil { coordinator.serverState == .registered }

        api.setUnregisterHandler {
            try await Task.sleep(nanoseconds: 5_000_000_000)
        }
        let started = Date()
        await coordinator.logOut()

        XCTAssertLessThan(Date().timeIntervalSince(started), 1)
        XCTAssertFalse(session.isAuthenticated)
        XCTAssertEqual(api.unregisterCalls.count, 1)
    }

    func testLogoutFinishesWhenUnregisterFails() async throws {
        let session = SessionStore()
        defer { session.signOut() }
        let api = PushTokenAPIFake()
        let coordinator = makeCoordinator(api: api, session: session)
        await settle()

        session.save(accessToken: "access", refreshToken: "refresh")
        coordinator.tokenDidChange("aabb")
        await waitUntil { coordinator.serverState == .registered }
        api.setUnregisterError(URLError(.timedOut))

        await coordinator.logOut()

        XCTAssertFalse(session.isAuthenticated)
        XCTAssertEqual(api.unregisterCalls.count, 1)
    }

    private func makeCoordinator(
        api: PushTokenAPIFake,
        session: SessionStore,
        environment: PushEnvironment = .sandbox,
        appVersion: String = "1.8.0(12)",
        logoutTimeout: TimeInterval = 2
    ) -> PushTokenCoordinator {
        PushTokenCoordinator(
            api: api,
            session: session,
            environment: environment,
            appVersion: appVersion,
            logoutTimeout: logoutTimeout
        )
    }

    private func settle() async {
        try? await Task.sleep(nanoseconds: 20_000_000)
    }

    private func waitUntil(
        timeout: TimeInterval = 2,
        file: StaticString = #filePath,
        line: UInt = #line,
        _ condition: @escaping () -> Bool
    ) async {
        let deadline = Date().addingTimeInterval(timeout)
        while !condition() && Date() < deadline {
            try? await Task.sleep(nanoseconds: 10_000_000)
        }
        XCTAssertTrue(condition(), "Condition not met before timeout", file: file, line: line)
    }
}

private final class PushTokenAPIFake: PushTokenAPI, @unchecked Sendable {
    enum Kind: Equatable {
        case register
        case unregister
    }

    struct Call: Equatable {
        let kind: Kind
        let token: String
        let environment: PushEnvironment
    }

    private let lock = NSLock()
    private var storedCalls: [Call] = []
    private var registerHandler: (@Sendable () async throws -> Void)?
    private var unregisterHandler: (@Sendable () async throws -> Void)?
    private var registerError: Error?
    private var unregisterError: Error?

    var calls: [Call] {
        locked { storedCalls }
    }

    var registerCalls: [Call] {
        calls.filter { $0.kind == .register }
    }

    var unregisterCalls: [Call] {
        calls.filter { $0.kind == .unregister }
    }

    func setRegisterHandler(_ handler: (@Sendable () async throws -> Void)?) {
        locked { registerHandler = handler }
    }

    func setUnregisterHandler(_ handler: (@Sendable () async throws -> Void)?) {
        locked { unregisterHandler = handler }
    }

    func setRegisterError(_ error: Error?) {
        locked { registerError = error }
    }

    func setUnregisterError(_ error: Error?) {
        locked { unregisterError = error }
    }

    func registerPushToken(token: String, environment: PushEnvironment) async throws {
        locked {
            storedCalls.append(Call(kind: .register, token: token, environment: environment))
        }
        let handler = locked { registerHandler }
        let error = locked { registerError }
        if let handler {
            try await handler()
        }
        if let error {
            throw error
        }
    }

    func unregisterPushToken(token: String, environment: PushEnvironment) async throws {
        locked {
            storedCalls.append(Call(kind: .unregister, token: token, environment: environment))
        }
        let handler = locked { unregisterHandler }
        let error = locked { unregisterError }
        if let handler {
            try await handler()
        }
        if let error {
            throw error
        }
    }

    private func locked<T>(_ body: () -> T) -> T {
        lock.lock()
        defer { lock.unlock() }
        return body()
    }
}
