import SwiftUI
import UIKit
import AVFoundation

@main
struct TaillyApp: App {
    @StateObject private var session: SessionStore
    private let api: GraphQLClient

    init() {
        let session = SessionStore()
        _session = StateObject(wrappedValue: session)
        api = GraphQLClient(session: session)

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
                .environment(\.graphQLClient, api)
                .preferredColorScheme(.dark)
        }
    }
}
