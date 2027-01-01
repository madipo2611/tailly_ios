import SwiftUI

struct ProfileView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.graphQLClient) private var api
    @EnvironmentObject private var router: AppRouter
    @EnvironmentObject private var pushSync: PushTokenCoordinator

    @Binding var me: Me
    let isPushed: Bool

    @State private var posts: [Post] = []
    @State private var clips: [Clip] = []
    @State private var highlights: [Highlight] = []
    @State private var stories: [Story] = []
    @State private var selectedTab: ProfileMediaTab = .posts
    @State private var loading = true
    @State private var error: String?
    @State private var storySelection: StoryViewerSelection?
    @State private var modal: ProfileModal?
    @State private var highlightLoadingID: Int?

    var body: some View {
        TaillyScreen {
            ScrollView {
                LazyVStack(spacing: 0, pinnedViews: [.sectionHeaders]) {
                    ProfileHeaderView(
                        username: me.username,
                        avatar: me.avatar,
                        postsCount: posts.count,
                        followersCount: me.followersCount,
                        followingCount: me.followingCount,
                        stories: stories,
                        isOwn: true,
                        showsSettings: !isPushed,
                        isPushed: isPushed,
                        onBack: { dismiss() },
                        onOpenStories: { openStories() },
                        onOpenFollowers: { router.push(.followers(me.id)) },
                        onOpenFollowing: { router.push(.following(me.id)) },
                        onSettings: { router.openSettings() },
                        onLogout: {
                            Task { await pushSync.logOut() }
                        }
                    )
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
        .toolbar(.hidden, for: .navigationBar)
        .navigationBarBackButtonHidden(true)
        .task(id: router.contentRevision) {
            await load()
        }
        .task {
            handleRequestedTab()
        }
        .onChange(of: router.profileTabRequest) { _, _ in
            handleRequestedTab()
        }
        .fullScreenCover(item: $storySelection, onDismiss: {
            Task { await load() }
        }) { selection in
            StoryViewer(selection: selection, currentUserId: me.id)
        }
        .sheet(item: $modal) { modal in
            switch modal {
            case .post(let post):
                PostCommentsView(
                    post: post,
                    currentUserId: me.id,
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
                    currentUserId: me.id,
                    onUpdated: { updateClip($0) },
                    onDeleted: {
                        removeClip(id: clip.id)
                        self.modal = nil
                    }
                )
                .presentationDetents([.large])
                .presentationBackground(TaillyTheme.background)
            case .highlight(let context):
                HighlightEditor(highlight: context.highlight) { saved in
                    applyHighlight(saved)
                    self.modal = nil
                }
                .presentationDetents([.large])
                .presentationBackground(TaillyTheme.background)
            }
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
            ProfileHighlightsGrid(
                highlights: highlights,
                isOwn: true,
                onOpen: { highlight in
                    Task { await openHighlight(highlight) }
                },
                onCreate: {
                    modal = .highlight(HighlightEditorContext(highlight: nil))
                },
                onAdd: { highlight in
                    modal = .highlight(HighlightEditorContext(highlight: highlight))
                }
            )
        }
    }

    private func emptyMessage(_ text: String) -> some View {
        Text(text)
            .font(.footnote)
            .foregroundStyle(TaillyTheme.muted)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 36)
    }

    private func openStories() {
        guard !stories.isEmpty else { return }
        let user = User(id: me.id, username: me.username, avatar: me.avatar)
        storySelection = StoryViewerSelection(
            groups: [StoryViewerGroup(author: user, stories: stories)],
            initialGroupIndex: 0,
            allowDelete: true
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

    private func applyHighlight(_ saved: Highlight) {
        if let index = highlights.firstIndex(where: { $0.id == saved.id }) {
            highlights[index] = saved
        } else {
            highlights.insert(saved, at: 0)
        }
    }

    private func handleRequestedTab() {
        guard let request = router.profileTabRequest else { return }
        selectedTab = request
        router.profileTabRequest = nil
    }

    private func load() async {
        loading = true
        defer { loading = false }
        var firstError: String?

        do {
            posts = try await api.userPosts(userId: me.id)
        } catch {
            firstError = TaillyValidation.friendlyMessage(for: error)
        }
        do {
            clips = try await api.userClips(userId: me.id, limit: 30, offset: 0)
        } catch {
            firstError = firstError ?? TaillyValidation.friendlyMessage(for: error)
        }
        do {
            let page = try await api.highlights(profileUserId: me.id, limit: 20)
            highlights = page.highlights
        } catch {
            firstError = firstError ?? TaillyValidation.friendlyMessage(for: error)
        }
        do {
            let page = try await api.userStories(userId: me.id, limit: 20, scope: "ACTIVE")
            stories = page.stories
        } catch {
            firstError = firstError ?? TaillyValidation.friendlyMessage(for: error)
        }
        error = firstError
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

private enum ProfileModal: Identifiable {
    case post(Post)
    case clip(Clip)
    case highlight(HighlightEditorContext)

    var id: String {
        switch self {
        case .post(let post): return "post-\(post.id)"
        case .clip(let clip): return "clip-\(clip.id)"
        case .highlight(let context): return "highlight-\(context.id.uuidString)"
        }
    }
}
