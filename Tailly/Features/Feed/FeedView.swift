import SwiftUI

struct FeedView: View {
    @Environment(\.graphQLClient) private var api
    @EnvironmentObject private var router: AppRouter
    @EnvironmentObject private var pushSync: PushTokenCoordinator

    let me: Me

    @State private var posts: [Post] = []
    @State private var stories: [StoryFeedItem] = []
    @State private var recommendedUsers: [User] = []
    @State private var loadingInitial = true
    @State private var loadingFirstPage = false
    @State private var loadingMore = false
    @State private var reachedEnd = false
    @State private var pendingLikeIDs: Set<Int> = []
    @State private var likeGraceUntil: [Int: Date] = [:]
    @State private var error: String?
    @State private var storyError: String?
    @State private var selectedStory: StoryViewerSelection?
    @State private var locallySeenStoryIDs: Set<Int> = []
    @State private var commentsPost: Post?

    var body: some View {
        Group {
            if loadingInitial && posts.isEmpty {
                TaillyScreen { TaillyLoader() }
            } else {
                TaillyScreen {
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 10) {
                            homeHeader
                            storyRail
                            if let storyError {
                                Text(storyError)
                                    .font(.caption2)
                                    .foregroundStyle(TaillyTheme.danger)
                                    .padding(.horizontal, 14)
                            }
                            if !recommendedUsers.isEmpty {
                                recommendations
                            }
                            if let error {
                                VStack(spacing: 8) {
                                    TaillyErrorBanner(message: error)
                                    if posts.isEmpty {
                                        Button("Повторить") {
                                            Task { await loadInitial() }
                                        }
                                        .buttonStyle(.taillySecondary)
                                    }
                                }
                                .padding(.horizontal, 14)
                            }
                            if posts.isEmpty && !loadingInitial && error == nil {
                                TaillyEmptyState(
                                    title: "Пока нет публикаций",
                                    systemImage: "photo.on.rectangle",
                                    description: "Посты людей, на которых вы подписаны, появятся здесь."
                                )
                                .padding(.horizontal, 14)
                            }
                            postList
                        }
                        .padding(.bottom, 24)
                    }
                    .scrollDismissesKeyboard(.interactively)
                }
            }
        }
        .task(id: router.contentRevision) {
            await loadInitial()
        }
        .task {
            await poll()
        }
        .fullScreenCover(item: $selectedStory, onDismiss: {
            Task { await refreshStories() }
        }) { selection in
            StoryViewer(
                selection: selection,
                currentUserId: me.id,
                onSeen: { storyID in
                    locallySeenStoryIDs.insert(storyID)
                }
            )
        }
        .sheet(item: $commentsPost) { post in
            PostCommentsView(
                post: post,
                currentUserId: me.id,
                onPostUpdated: { updated in
                    updatePost(updated)
                },
                onPostDeleted: {
                    removePost(id: post.id)
                    commentsPost = nil
                }
            )
            .presentationDetents([.fraction(0.9)])
            .presentationBackground(TaillyTheme.background)
        }
    }

    private var homeHeader: some View {
        HStack {
            Menu {
                Button("Профиль") {
                    router.selectedTab = .profile
                }
                Button("Настройки") {
                    router.openSettings()
                }
                Divider()
                Button("Выйти", role: .destructive) {
                    Task { await pushSync.logOut() }
                }
            } label: {
                Image(systemName: "line.3.horizontal")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(TaillyTheme.accent)
                    .frame(width: 44, height: 44)
            }
            .accessibilityLabel("Меню")

            Spacer()
            Text("Tailly")
                .font(.title2.weight(.bold))
                .foregroundStyle(TaillyTheme.accent)
            Spacer()
            Button {
                router.openNotifications()
            } label: {
                Image(systemName: "bell")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(TaillyTheme.accent)
                    .frame(width: 44, height: 44)
            }
            .accessibilityLabel("Уведомления")
        }
        .padding(.horizontal, 6)
        .padding(.top, 2)
    }

    private var storyRail: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(alignment: .top, spacing: 14) {
                Button {
                    router.startCreate(.story)
                } label: {
                    yourStoryBubble
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Добавить историю")

                ForEach(Array(stories.enumerated()), id: \.element.id) { index, item in
                    Button {
                        selectedStory = StoryViewerSelection(
                            groups: storyGroups,
                            initialGroupIndex: index
                        )
                    } label: {
                        VStack(spacing: 5) {
                            StoryRingAvatar(
                                url: item.author.avatar,
                                username: item.author.username,
                                size: 62,
                                isUnseen: storyUnseen(item)
                            )
                            Text(String(item.author.username.prefix(8)).uppercased())
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(TaillyTheme.accent)
                                .lineLimit(1)
                                .frame(width: 68)
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Истории \(item.author.username)")
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 4)
        }
    }

    private var yourStoryBubble: some View {
        VStack(spacing: 5) {
            ZStack {
                Circle()
                    .stroke(TaillyTheme.muted.opacity(0.32), lineWidth: 2)
                Circle()
                    .stroke(TaillyTheme.muted.opacity(0.18), lineWidth: 1)
                    .padding(4)
                TaillyAvatar(url: me.avatar, username: me.username, size: 52)
                Circle()
                    .fill(TaillyTheme.cyan)
                    .frame(width: 22, height: 22)
                    .overlay(
                        Image(systemName: "plus")
                            .font(.system(size: 11, weight: .black))
                            .foregroundStyle(TaillyTheme.background)
                    )
                    .offset(x: 20, y: 20)
            }
            .frame(width: 62, height: 62)
            Text("Ваша история")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(TaillyTheme.muted)
                .lineLimit(1)
                .frame(width: 72)
        }
    }

    private var storyGroups: [StoryViewerGroup] {
        stories.map { StoryViewerGroup(author: $0.author, stories: $0.stories) }
    }

    private func storyUnseen(_ item: StoryFeedItem) -> Bool {
        item.stories.contains { story in
            !story.viewerState.isSeen && !locallySeenStoryIDs.contains(story.id)
        }
    }

    private var recommendations: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Рекомендации для вас")
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(TaillyTheme.muted)
                .padding(.horizontal, 14)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(Array(recommendedUsers.enumerated()), id: \.element.id) { index, user in
                        recommendationCard(user: user, index: index)
                    }
                }
                .padding(.horizontal, 14)
            }
        }
    }

    private func recommendationCard(user: User, index: Int) -> some View {
        let subtitles = ["Активен сегодня", "Новый в Tailly", "Вам может понравиться"]
        return VStack(spacing: 10) {
            Button {
                router.openUser(user.id)
            } label: {
                VStack(spacing: 10) {
                    TaillyAvatar(url: user.avatar, username: user.username, size: 64)
                    Text(user.username.uppercased())
                        .font(.caption.weight(.bold))
                        .foregroundStyle(TaillyTheme.cyan)
                        .lineLimit(1)
                }
            }
            .buttonStyle(.plain)
            Text(subtitles[index % subtitles.count])
                .font(.caption2)
                .foregroundStyle(TaillyTheme.muted)
                .lineLimit(1)
            FollowButton(userId: user.id, currentUserId: me.id)
        }
        .padding(14)
        .frame(width: 156)
        .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(Color.white.opacity(0.08), lineWidth: 1)
        )
    }

    private var postList: some View {
        ForEach(Array(posts.enumerated()), id: \.element.id) { index, post in
            PostFeedCard(
                post: post,
                currentUserId: me.id,
                isLikeWorking: pendingLikeIDs.contains(post.id),
                onLike: {
                    await toggleLike(post)
                },
                onOpenComments: {
                    commentsPost = post
                },
                onOpenUser: {
                    router.openUser(post.author.id)
                },
                onDelete: {
                    Task { await deletePost(post) }
                }
            )
            .padding(.horizontal, 14)
            .onAppear {
                if index >= posts.count - 4 {
                    Task { await loadMore() }
                }
            }
        }
    }

    private func loadInitial() async {
        loadingInitial = true
        defer { loadingInitial = false }
        do {
            let firstPage = try await api.posts(limit: AppConfiguration.pageSize, offset: 0)
            posts = firstPage
            reachedEnd = firstPage.count < AppConfiguration.pageSize
            error = nil
        } catch {
            self.error = TaillyValidation.friendlyMessage(for: error)
        }
        do {
            let storyFeed = try await api.storyFeed(
                limit: AppConfiguration.pageSize,
                unseenOnly: false
            )
            stories = storyFeed.items
            storyError = nil
        } catch {
            storyError = TaillyValidation.friendlyMessage(for: error)
        }
        if recommendedUsers.isEmpty {
            recommendedUsers = (try? await api.users())?.filter { $0.id != me.id } ?? []
        }
    }

    private func refreshFirstPage() async {
        guard !loadingFirstPage else { return }
        loadingFirstPage = true
        defer { loadingFirstPage = false }
        do {
            let firstPage = try await api.posts(limit: AppConfiguration.pageSize, offset: 0)
            let now = Date()
            let firstPageIDs = Set(firstPage.map(\.id))
            let existingByID = Dictionary(
                posts.map { ($0.id, $0) },
                uniquingKeysWith: { first, _ in first }
            )
            let preservedFirstPage = firstPage.map { fresh -> Post in
                guard let existing = existingByID[fresh.id],
                      pendingLikeIDs.contains(fresh.id)
                        || (likeGraceUntil[fresh.id] ?? .distantPast) > now else {
                    return fresh
                }
                return fresh.withLike(
                    PostLikeState(
                        id: fresh.id,
                        likesCount: existing.likesCount,
                        isLiked: existing.isLiked
                    )
                )
            }
            let older = posts.filter { !firstPageIDs.contains($0.id) }
            posts = preservedFirstPage + older
            likeGraceUntil = likeGraceUntil.filter { $0.value > now }
            if firstPage.count < AppConfiguration.pageSize {
                reachedEnd = true
            }
            error = nil
        } catch {
            if posts.isEmpty {
                self.error = TaillyValidation.friendlyMessage(for: error)
            }
        }
        do {
            let storyFeed = try await api.storyFeed(
                limit: AppConfiguration.pageSize,
                unseenOnly: false
            )
            stories = storyFeed.items
            storyError = nil
        } catch {
            storyError = TaillyValidation.friendlyMessage(for: error)
        }
    }

    private func refreshStories() async {
        do {
            let storyFeed = try await api.storyFeed(
                limit: AppConfiguration.pageSize,
                unseenOnly: false
            )
            stories = storyFeed.items
            storyError = nil
        } catch {
            storyError = TaillyValidation.friendlyMessage(for: error)
        }
    }

    private func loadMore() async {
        guard !loadingMore, !reachedEnd, !posts.isEmpty else { return }
        loadingMore = true
        defer { loadingMore = false }
        do {
            let nextPage = try await api.posts(
                limit: AppConfiguration.pageSize,
                offset: posts.count
            )
            let existingIDs = Set(posts.map(\.id))
            posts.append(contentsOf: nextPage.filter { !existingIDs.contains($0.id) })
            reachedEnd = nextPage.count < AppConfiguration.pageSize
            error = nil
        } catch {
            self.error = TaillyValidation.friendlyMessage(for: error)
        }
    }

    private func poll() async {
        while !Task.isCancelled {
            try? await Task.sleep(nanoseconds: 30_000_000_000)
            guard !Task.isCancelled else { return }
            await refreshFirstPage()
        }
    }

    private func toggleLike(_ post: Post) async {
        guard let index = posts.firstIndex(where: { $0.id == post.id }) else { return }
        guard !pendingLikeIDs.contains(post.id) else { return }
        pendingLikeIDs.insert(post.id)
        defer {
            pendingLikeIDs.remove(post.id)
            likeGraceUntil[post.id] = Date().addingTimeInterval(10)
        }
        let previous = posts[index]
        posts[index] = previous.withLike(
            PostLikeState(
                id: previous.id,
                likesCount: max(0, previous.likesCount + (previous.isLiked ? -1 : 1)),
                isLiked: !previous.isLiked
            )
        )
        do {
            let state = previous.isLiked
                ? try await api.unlikePost(postId: previous.id)
                : try await api.likePost(postId: previous.id)
            if let currentIndex = posts.firstIndex(where: { $0.id == post.id }) {
                posts[currentIndex] = posts[currentIndex].withLike(state)
            }
            error = nil
        } catch {
            if let currentIndex = posts.firstIndex(where: { $0.id == post.id }) {
                posts[currentIndex] = previous
            }
            self.error = TaillyValidation.friendlyMessage(for: error)
        }
    }

    private func deletePost(_ post: Post) async {
        do {
            if try await api.deletePost(id: post.id) {
                removePost(id: post.id)
                error = nil
            }
        } catch {
            self.error = TaillyValidation.friendlyMessage(for: error)
        }
    }

    private func updatePost(_ post: Post) {
        guard let index = posts.firstIndex(where: { $0.id == post.id }) else { return }
        posts[index] = post
    }

    private func removePost(id: Int) {
        posts.removeAll { $0.id == id }
        if commentsPost?.id == id { commentsPost = nil }
    }
}

private struct PostFeedCard: View {
    let post: Post
    let currentUserId: Int
    let isLikeWorking: Bool
    let onLike: () async -> Void
    let onOpenComments: () -> Void
    let onOpenUser: () -> Void
    let onDelete: () -> Void

    var body: some View {
        NebulaPanel {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 10) {
                    TaillyAvatar(url: post.author.avatar, username: post.author.username, size: 42)
                    Button(action: onOpenUser) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(post.author.username)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.white)
                            Text(TaillyDateFormat.relative(post.createdAt))
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(TaillyTheme.muted)
                        }
                    }
                    .buttonStyle(.plain)
                    Spacer()
                    if post.author.id == currentUserId {
                        Menu {
                            Button("Удалить", role: .destructive, action: onDelete)
                        } label: {
                            Image(systemName: "ellipsis")
                                .foregroundStyle(TaillyTheme.muted)
                                .frame(width: 40, height: 40)
                        }
                        .accessibilityLabel("Действия с постом")
                    }
                }

                TaillyRemoteImage(url: post.content)
                    .frame(maxWidth: .infinity)
                    .frame(height: 360)
                    .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))

                HStack(spacing: 2) {
                    Text("\(post.likesCount)")
                        .font(.caption.weight(.semibold))
                    Button {
                        Task { await onLike() }
                    } label: {
                        Image(systemName: post.isLiked ? "heart.fill" : "heart")
                            .foregroundStyle(post.isLiked ? TaillyTheme.accent : .white)
                            .frame(width: 42, height: 42)
                    }
                    .disabled(isLikeWorking)
                    .accessibilityLabel(post.isLiked ? "Убрать лайк" : "Нравится")

                    Button(action: onOpenComments) {
                        Image(systemName: "bubble.right")
                            .foregroundStyle(.white)
                            .frame(width: 42, height: 42)
                    }
                    .accessibilityLabel("Комментарии")
                    Spacer()
                }

                if !post.title.isEmpty, post.title.lowercased() != "новый пост" {
                    BlobmojiText(text: "\(post.author.username)  \(post.title)")
                        .font(.subheadline)
                        .foregroundStyle(.white)
                }

                if post.commentsCount > 0 {
                    Button(action: onOpenComments) {
                        Text("Посмотреть все комментарии (\(post.commentsCount))")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(TaillyTheme.muted)
                    }
                    .buttonStyle(.plain)
                }

                Text(TaillyDateFormat.relative(post.createdAt))
                    .font(.system(size: 11))
                    .foregroundStyle(TaillyTheme.muted.opacity(0.75))
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: TaillyTheme.cornerRadius, style: .continuous))
    }
}
