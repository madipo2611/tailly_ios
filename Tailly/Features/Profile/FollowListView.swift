import SwiftUI

enum FollowListMode: Equatable {
    case followers
    case following

    var title: String {
        switch self {
        case .followers: return "Подписчики"
        case .following: return "Подписки"
        }
    }
}

struct FollowListView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.graphQLClient) private var api

    let userId: Int
    let mode: FollowListMode

    @State private var users: [FollowUser] = []
    @State private var loading = true
    @State private var error: String?

    var body: some View {
        TaillyScreen {
            VStack(spacing: 0) {
                header
                content
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .navigationBarBackButtonHidden(true)
        .task { await load() }
    }

    private var header: some View {
        HStack(spacing: 8) {
            Button {
                dismiss()
            } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 44, height: 44)
            }
            .accessibilityLabel("Назад")
            Text(mode.title)
                .font(.system(size: 26, weight: .bold))
            Spacer()
        }
        .padding(.horizontal, 6)
        .padding(.top, 4)
        .padding(.bottom, 8)
    }

    @ViewBuilder
    private var content: some View {
        if loading && users.isEmpty {
            TaillyLoader().frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let error, users.isEmpty {
            VStack(spacing: 12) {
                TaillyErrorBanner(message: error)
                Button("Повторить") { Task { await load() } }
                    .buttonStyle(.taillySecondary)
            }
            .padding(24)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if users.isEmpty {
            Text(mode == .followers ? "Пока нет подписчиков" : "Пока нет подписок")
                .font(.subheadline)
                .foregroundStyle(TaillyTheme.muted)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollView {
                LazyVStack(spacing: 8) {
                    if let error {
                        TaillyErrorBanner(message: error)
                    }
                    ForEach(users) { user in
                        NavigationLink(value: AppRoute.user(user.userId)) {
                            HStack(spacing: 12) {
                                TaillyAvatar(
                                    url: user.avatar,
                                    username: user.username,
                                    size: 40
                                )
                                Text(user.username)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(.white)
                                    .lineLimit(1)
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.caption)
                                    .foregroundStyle(TaillyTheme.muted)
                            }
                            .padding(12)
                            .background(
                                Color.white.opacity(0.04),
                                in: RoundedRectangle(cornerRadius: 16, style: .continuous)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.bottom, 20)
            }
        }
    }

    private func load() async {
        loading = true
        defer { loading = false }
        do {
            switch mode {
            case .followers:
                let page = try await api.followers(userId: userId)
                users = page.followers
            case .following:
                let page = try await api.following(userId: userId)
                users = page.following
            }
            error = nil
        } catch {
            self.error = TaillyValidation.friendlyMessage(for: error)
        }
    }
}
