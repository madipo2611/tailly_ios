import Combine
import SwiftUI

enum MainTab: String, CaseIterable, Identifiable, Hashable {
    case home
    case explore
    case clips
    case messages
    case profile

    var id: String { rawValue }

    var title: String {
        switch self {
        case .home: return "Лента"
        case .explore: return "Интересное"
        case .clips: return "Клипы"
        case .messages: return "Сообщения"
        case .profile: return "Профиль"
        }
    }

    var icon: String {
        switch self {
        case .home: return "house.fill"
        case .explore: return "safari.fill"
        case .clips: return "play.rectangle.fill"
        case .messages: return "bubble.left.and.bubble.right.fill"
        case .profile: return "person.fill"
        }
    }
}

enum ProfileMediaTab: String, CaseIterable, Identifiable, Equatable, Hashable {
    case posts
    case clips
    case collections

    var id: String { rawValue }

    var title: String {
        switch self {
        case .posts: return "ПУБЛИКАЦИИ"
        case .clips: return "КЛИПЫ"
        case .collections: return "КОЛЛЕКЦИИ"
        }
    }
}

enum CreateMode: String, CaseIterable, Identifiable, Equatable, Hashable {
    case post
    case clip
    case story

    var id: String { rawValue }

    var title: String {
        switch self {
        case .post: return "Пост"
        case .clip: return "Клип"
        case .story: return "История"
        }
    }
}

struct ChatRoute: Hashable {
    let chatId: Int
    let participant: User?
}

enum AppRoute: Hashable {
    case user(Int)
    case followers(Int)
    case following(Int)
    case notifications
    case settings
    case chat(ChatRoute)
}

final class AppRouter: ObservableObject {
    @Published var selectedTab: MainTab = .home
    @Published var path: [AppRoute] = []
    @Published var showCreate = false
    @Published var createInitialMode: CreateMode = .post
    @Published var profileTabRequest: ProfileMediaTab?
    @Published var contentRevision = 0

    func push(_ route: AppRoute) {
        path.append(route)
    }

    func openUser(_ userId: Int) {
        push(.user(userId))
    }

    func openNotifications() {
        push(.notifications)
    }

    func openSettings() {
        push(.settings)
    }

    func openChat(_ route: ChatRoute) {
        push(.chat(route))
    }

    func startCreate(_ mode: CreateMode) {
        createInitialMode = mode
        showCreate = true
    }

    func finishCreate(_ mode: CreateMode) {
        showCreate = false
        contentRevision += 1
        if mode == .clip {
            profileTabRequest = .clips
            selectedTab = .profile
        }
    }

    func reset() {
        path.removeAll()
        selectedTab = .home
        showCreate = false
        profileTabRequest = nil
    }
}
