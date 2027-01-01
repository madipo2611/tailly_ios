import SwiftUI

struct UserProfileView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.graphQLClient) private var api
    @EnvironmentObject private var router: AppRouter

    let userId: Int
    let currentUser: Me

    @State private var profile: UserProfile?
    @State private var posts: [Post] = []
    @State private var clips: [Clip] = []
    @State private var highlights: [Highlight] = []
    @State private var stories: [Story] = []
    @State private var followersOverride: Int?
    @State private var selectedTab: ProfileMediaTab = .posts
    @State private var loading = true
    @State private var error: String?
    @State private var storySelection: StoryViewerSelection?
    @State private var modal: UserProfileModal?
    @State private var openingChat = false
    @State private var highlightLoadingID: Int?

    var body: some View {
        Group {
            if let profile {
                content(profile)
            } else if let error {
                errorView(error)
            } else {
                TaillyScreen { TaillyLoader() }
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .navigationBarBackButtonHidden(true)
        .task(id: userId) { await load() }
        .fullScreenCover(item: $storySelection, onDismiss: {
            Task { await load() }
        }) { selection in
            StoryViewer(selection: selection, currentUserId: currentUser.id)
        }
        .sheet(item: $modal) { modal in
            switch modal {
            case .post(let post):
                PostCommentsView(
                    post: post,
                    currentUserId: currentUser.id,
                    onPostUpdated: { updatePost($0) },
                    onPostDeleted: {
                        removePost(id: post.id)
                        self.modal = nil
                    }
                )
                .presentationDetents([.fraction(0.9)])
                .presentationBackground(TaillyTheme.background)
            case .clip(let clip):
                ClipViewerSheet(
                    clip: clip,
                    currentUserId: currentUser.id,
                    onUpdated: { updateClip($0) },
                    onDeleted: {
                        removeClip(id: clip.id)
                        self.modal = nil
                    }
                )
                .presentationDetents([.large])
                .presentationBackground(TaillyTheme.background)
            }
        }
    }

    private func content(_ profile: UserProfile) -> some View {
        TaillyScreen {
            ScrollView {
                LazyVStack(spacing: 0, pinnedViews: [.sectionHeaders]) {
                    ProfileHeaderView(
                        username: profile.username,
                        avatar: profile.avatar,
                        postsCount: posts.count,
                        followersCount: followersOverride ?? profile.followersCount,
                        followingCount: profile.followingCount,
                        stories: stories,
                        isOwn: false,
                        showsSettings: false,
                        isPushed: true,
                        onBack: { dismiss() },
                        onOpenStories: { openStories() },
                        onOpenFollowers: { router.push(.followers(profile.id)) },
                        onOpenFollowing: { router.push(.following(profile.id)) },
                        onSettings: nil,
                        onLogout: nil
                    )

                    HStack(spacing: 10) {
                        FollowButton(
                            userId: profile.id,
                            currentUserId: currentUser.id,
                            height: 48,
                            onChanged: { following in
                                let base = followersOverride ?? profile.followersCount
                                followersOverride = max(0, base + (following ? 1 : -1))
                            }
                        )
                        Button {
                            Task { await openChat(profile) }
                        } label: {
                            if openingChat {
                                ProgressView().tint(.white)
                            } else {
                                Text("Написать")
                            }
                        }
                        .buttonStyle(.taillySecondary)
                        .disabled(openingChat)
                    }
                    .padding(.horizontal, 14)
                    .padding(.bottom, 10)

                    Section {
                        if let error {
                            TaillyErrorBanner(message: error)
                                .padding(.horizontal, 14)
                                .padding(.bottom, 10)
                        }

                        if loading && posts.isEmpty && clips.isEmpty && highlights.isEmpty {
                            TaillyLoader()
                                .padding(.top, 36)
                        } else {
                            mediaContent
                                .id(selectedTab)
                                .clipped()
                        }
                    } header: {
                        ProfileMediaTabs(selected: $selectedTab)
                            .background(TaillyTheme.background)
                            .zIndex(1)
                    }
                }
            }
            .refreshable { await load() }
        }
    }

    @ViewBuilder
    private var mediaContent: some View {
        switch selectedTab {
        case .posts:
            if posts.isEmpty {
                emptyMessage("Пока нет публикаций")
            } else {
                ProfilePostsGrid(posts: posts) { post in
                    modal = .post(post)
                }
            }
        case .clips:
            if clips.isEmpty {
                emptyMessage("Пока нет клипов")
            } else {
                ProfileClipsGrid(clips: clips) { clip in
                    modal = .clip(clip)
                }
            }
        case .collections:
            if highlights.isEmpty {
                emptyMessage("Подборок пока нет")
            } else {
                ProfileHighlightsGrid(
                    highlights: highlights,
                    isOwn: false,
                    onOpen: { highlight in
                        Task { await openHighlight(highlight) }
                    },
                    onCreate: nil,
                    onAdd: nil
                )
            }
        }
    }

    private func emptyMessage(_ text: String) -> some View {
        Text(text)
            .font(.footnote)
            .foregroundStyle(TaillyTheme.muted)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 36)
    }

    private func errorView(_ message: String) -> some View {
        TaillyScreen {
            VStack(spacing: 12) {
                HStack {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 20, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(width: 44, height: 44)
                    }
                    .accessibilityLabel("Назад")
                    Spacer()
                }
                Spacer()
                TaillyErrorBanner(message: message)
                Button("Повторить") { Task { await load() } }
                    .buttonStyle(.taillySecondary)
                Spacer()
            }
            .padding(.horizontal, 14)
        }
    }

    private func openStories() {
        guard let profile, !stories.isEmpty else { return }
        let user = User(id: profile.id, username: profile.username, avatar: profile.avatar)
        storySelection = StoryViewerSelection(
            groups: [StoryViewerGroup(author: user, stories: stories)],
            initialGroupIndex: 0,
            allowDelete: false
        )
    }

    private func openHighlight(_ highlight: Highlight) async {
        guard highlightLoadingID == nil else { return }
        highlightLoadingID = highlight.id
        defer { highlightLoadingID = nil }
        do {
            let page = try await api.highlightStories(highlightId: highlight.id, limit: 20)
            guard !page.stories.isEmpty else {
                error = "Не удалось открыть подборку"
                return
            }
            storySelection = StoryViewerSelection(
                groups: [StoryViewerGroup(author: highlight.owner, stories: page.stories)],
                initialGroupIndex: 0,
                allowDelete: false
            )
            error = nil
        } catch {
            self.error = "Не удалось открыть подборку"
        }
    }

    private func openChat(_ profile: UserProfile) async {
        guard !openingChat else { return }
        openingChat = true
        defer { openingChat = false }
        let other = User(id: profile.id, username: profile.username, avatar: profile.avatar)
        do {
            let chat = try await api.getOrCreateChat(
                currentUserId: currentUser.id,
                otherUser: other
            )
            router.openChat(
                ChatRoute(
                    chatId: chat.id,
                    participant: chat.participant ?? other
                )
            )
            error = nil
        } catch {
            self.error = TaillyValidation.friendlyMessage(for: error)
        }
    }

    private func load() async {
        if profile?.id != userId {
            profile = nil
            posts = []
            clips = []
            highlights = []
            stories = []
            selectedTab = .posts
            modal = nil
            storySelection = nil
        }
        loading = true
        followersOverride = nil
        error = nil
        defer { loading = false }

        do {
            profile = try await api.user(id: userId)
        } catch {
            self.error = TaillyValidation.friendlyMessage(for: error)
            return
        }

        // Each media tab is optional. A failure in one feed must not turn into
        // a profile-wide error (Android treats these failures as empty lists),
        // and pull-to-refresh retries every feed.
        do {
            posts = try await api.userPosts(userId: userId)
        } catch {}
        do {
            clips = try await api.userClips(userId: userId, limit: 30, offset: 0)
        } catch {}
        do {
            let page = try await api.highlights(profileUserId: userId, limit: 20)
            highlights = page.highlights
        } catch {}
        do {
            let page = try await api.userStories(userId: userId, limit: 20, scope: "ACTIVE")
            stories = page.stories
        } catch {}
    }

    private func updatePost(_ post: Post) {
        guard let index = posts.firstIndex(where: { $0.id == post.id }) else { return }
        posts[index] = post
    }

    private func removePost(id: Int) {
        posts.removeAll { $0.id == id }
    }

    private func updateClip(_ clip: Clip) {
        guard let index = clips.firstIndex(where: { $0.id == clip.id }) else { return }
        clips[index] = clip
    }

    private func removeClip(id: Int) {
        clips.removeAll { $0.id == id }
    }
}

private enum UserProfileModal: Identifiable {
    case post(Post)
    case clip(Clip)

    var id: String {
        switch self {
        case .post(let post): return "post-\(post.id)"
        case .clip(let clip): return "clip-\(clip.id)"
        }
    }
}
