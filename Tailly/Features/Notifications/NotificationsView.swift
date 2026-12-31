import SwiftUI

struct NotificationsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.graphQLClient) private var api

    @State private var follows: [SubscriptionNotification] = []
    @State private var likes: [LikeNotification] = []
    @State private var filter: NotificationFilter = .all
    @State private var loading = true
    @State private var error: String?
    @State private var readFollowIDs: Set<Int> = []
    @State private var readLikeIDs: Set<Int> = []
    @State private var workingID: String?

    var body: some View {
        TaillyScreen {
            VStack(spacing: 0) {
                header
                filterBar
                content
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .navigationBarBackButtonHidden(true)
        .task {
            await load()
            await poll()
        }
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
            Text("Уведомления")
                .font(.system(size: 28, weight: .bold))
            Spacer()
        }
        .padding(.horizontal, 6)
        .padding(.top, 4)
    }

    private var filterBar: some View {
        HStack(spacing: 8) {
            ForEach(NotificationFilter.allCases) { item in
                Button {
                    filter = item
                } label: {
                    Text(item.title)
                        .font(.caption.weight(filter == item ? .bold : .medium))
                        .foregroundStyle(filter == item ? .white : TaillyTheme.muted)
                        .padding(.horizontal, 14)
                        .frame(minHeight: 34)
                        .background(
                            filter == item
                                ? TaillyTheme.accent.opacity(0.24)
                                : Color.white.opacity(0.06),
                            in: Capsule()
                        )
                }
                .buttonStyle(.plain)
                .accessibilityValue(filter == item ? "Выбрано" : "")
            }
            Spacer()
        }
        .padding(.horizontal, 14)
        .padding(.top, 8)
        .padding(.bottom, 8)
    }

    @ViewBuilder
    private var content: some View {
        if loading && entries.isEmpty {
            TaillyLoader().frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let error, entries.isEmpty {
            VStack(spacing: 12) {
                TaillyErrorBanner(message: error)
                Button("Повторить") { Task { await load() } }
                    .buttonStyle(.taillySecondary)
            }
            .padding(24)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if entries.isEmpty {
            Text("Пока нет уведомлений")
                .font(.subheadline)
                .foregroundStyle(TaillyTheme.muted)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollView {
                LazyVStack(spacing: 8) {
                    if let error {
                        TaillyErrorBanner(message: error)
                    }
                    ForEach(entries) { entry in
                        notificationRow(entry)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.bottom, 20)
            }
            .refreshable { await load() }
        }
    }

    private var entries: [NotificationEntry] {
        var result: [NotificationEntry] = []
        if filter == .all || filter == .follows {
            result.append(contentsOf: follows.map { .follow($0) })
        }
        if filter == .all || filter == .likes {
            result.append(contentsOf: likes.map { .like($0) })
        }
        return result.sorted { $0.createdAt > $1.createdAt }
    }

    @ViewBuilder
    private func notificationRow(_ entry: NotificationEntry) -> some View {
        switch entry {
        case .follow(let notification):
            let isRead = notification.isRead || readFollowIDs.contains(notification.id)
            Button {
                Task { await markFollowRead(notification) }
            } label: {
                NotificationRow(
                    avatar: notification.followerAvatar,
                    username: notification.followerUsername,
                    title: "\(notification.followerUsername) подписался(ась) на вас",
                    subtitle: nil,
                    createdAt: notification.createdAt,
                    isRead: isRead,
                    badgeSystemImage: "person.fill",
                    badgeColor: TaillyTheme.accent
                )
            }
            .buttonStyle(.plain)
            .disabled(workingID == "follow-\(notification.id)")

        case .like(let notification):
            let isRead = notification.isRead || readLikeIDs.contains(notification.id)
            Button {
                Task { await markLikeRead(notification) }
            } label: {
                NotificationRow(
                    avatar: notification.liker.avatar,
                    username: notification.liker.username,
                    title: "\(notification.liker.username) лайкнул(а)",
                    subtitle: notification.post.title,
                    createdAt: notification.createdAt,
                    isRead: isRead,
                    badgeSystemImage: "heart.fill",
                    badgeColor: Color(hex: 0xFF5C8A)
                )
            }
            .buttonStyle(.plain)
            .disabled(workingID == "like-\(notification.id)")
        }
    }

    private func load() async {
        loading = true
        defer { loading = false }
        var firstError: String?
        do {
            let page = try await api.subscriptionNotifications(
                unreadOnly: false,
                limit: 50,
                offset: 0
            )
            follows = page.notifications
        } catch {
            firstError = TaillyValidation.friendlyMessage(for: error)
        }
        do {
            let page = try await api.likeNotifications(
                unreadOnly: false,
                limit: 50,
                offset: 0
            )
            likes = page.notifications
        } catch {
            firstError = firstError ?? TaillyValidation.friendlyMessage(for: error)
        }
        error = firstError
    }

    private func poll() async {
        while !Task.isCancelled {
            try? await Task.sleep(nanoseconds: 8_000_000_000)
            guard !Task.isCancelled else { return }
            var firstError: String?
            if let next = try? await api.subscriptionNotifications(
                unreadOnly: false,
                limit: 50,
                offset: 0
            ) {
                follows = next.notifications
            }
            if let next = try? await api.likeNotifications(
                unreadOnly: false,
                limit: 50,
                offset: 0
            ) {
                likes = next.notifications
            } else {
                firstError = "Не удалось обновить уведомления."
            }
            if follows.isEmpty && likes.isEmpty, let firstError {
                error = firstError
            }
        }
    }

    private func markFollowRead(_ notification: SubscriptionNotification) async {
        guard !notification.isRead, !readFollowIDs.contains(notification.id) else { return }
        workingID = "follow-\(notification.id)"
        defer { workingID = nil }
        do {
            let result = try await api.markNotificationAsRead(notificationId: notification.id)
            if result.success {
                readFollowIDs.insert(notification.id)
                error = nil
            } else if !result.message.isEmpty {
                error = result.message
            }
        } catch {
            self.error = TaillyValidation.friendlyMessage(for: error)
        }
    }

    private func markLikeRead(_ notification: LikeNotification) async {
        guard !notification.isRead, !readLikeIDs.contains(notification.id) else { return }
        workingID = "like-\(notification.id)"
        defer { workingID = nil }
        do {
            let result = try await api.markLikeNotificationAsRead(notificationId: notification.id)
            if result.success {
                readLikeIDs.insert(notification.id)
                error = nil
            } else if !result.message.isEmpty {
                error = result.message
            }
        } catch {
            self.error = TaillyValidation.friendlyMessage(for: error)
        }
    }
}

private enum NotificationFilter: String, CaseIterable, Identifiable, Equatable {
    case all
    case follows
    case likes

    var id: String { rawValue }

    var title: String {
        switch self {
        case .all: return "Все"
        case .follows: return "Подписки"
        case .likes: return "Лайки"
        }
    }
}

private enum NotificationEntry: Identifiable {
    case follow(SubscriptionNotification)
    case like(LikeNotification)

    var id: String {
        switch self {
        case .follow(let item): return "follow-\(item.id)"
        case .like(let item): return "like-\(item.id)"
        }
    }

    var createdAt: String {
        switch self {
        case .follow(let item): return item.createdAt
        case .like(let item): return item.createdAt
        }
    }
}

private struct NotificationRow: View {
    let avatar: String
    let username: String
    let title: String
    let subtitle: String?
    let createdAt: String
    let isRead: Bool
    let badgeSystemImage: String
    let badgeColor: Color

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            ZStack(alignment: .bottomTrailing) {
                TaillyAvatar(url: avatar, username: username, size: 46)
                Circle()
                    .fill(badgeColor)
                    .frame(width: 20, height: 20)
                    .overlay(
                        Image(systemName: badgeSystemImage)
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(.white)
                    )
                    .overlay(Circle().stroke(TaillyTheme.background, lineWidth: 2))
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.white)
                    .fixedSize(horizontal: false, vertical: true)
                if let subtitle, !subtitle.isEmpty {
                    BlobmojiText(text: subtitle)
                        .font(.footnote)
                        .foregroundStyle(TaillyTheme.muted)
                        .lineLimit(2)
                }
                Text(TaillyDateFormat.compact(createdAt))
                    .font(.caption2)
                    .foregroundStyle(TaillyTheme.muted)
            }
            Spacer(minLength: 6)
            if !isRead {
                Circle()
                    .fill(TaillyTheme.accent)
                    .frame(width: 8, height: 8)
                    .padding(.top, 6)
            }
        }
        .padding(12)
        .background(
            isRead ? Color.white.opacity(0.04) : TaillyTheme.accent.opacity(0.10),
            in: RoundedRectangle(cornerRadius: 18, style: .continuous)
        )
        .contentShape(Rectangle())
    }
}
