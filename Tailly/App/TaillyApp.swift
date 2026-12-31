import SwiftUI
import UIKit
import AVFoundation

@main
@MainActor
struct TaillyApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var session: SessionStore
    @StateObject private var pushSync: PushTokenCoordinator
    private let api: GraphQLClient

    init() {
        let session = SessionStore()
        _session = StateObject(wrappedValue: session)
        let api = GraphQLClient(session: session)
        self.api = api

        let pushSync = PushTokenCoordinator(
            api: api,
            session: session,
            environment: .current,
            appVersion: AppConfiguration.appVersion
        )
        _pushSync = StateObject(wrappedValue: pushSync)
        pushSync.attach(to: PushNotificationManager.shared)

        URLCache.shared = URLCache(
            memoryCapacity: 64 * 1_024 * 1_024,
            diskCapacity: 256 * 1_024 * 1_024,
            diskPath: nil
        )
        UITabBar.appearance().isHidden = true
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .default)
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(session)
                .environmentObject(PushNotificationManager.shared)
                .environmentObject(pushSync)
                .environment(\.graphQLClient, api)
                .preferredColorScheme(.dark)
        }
    }
}
