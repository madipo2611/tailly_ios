import SwiftUI

struct ClipsView: View {
    @Environment(\.graphQLClient) private var api
    @EnvironmentObject private var router: AppRouter

    let currentUserId: Int

    @State private var clips: [Clip] = []
    @State private var currentClipID: Int?
    @State private var loadingInitial = true
    @State private var loadingMore = false
    @State private var reachedEnd = false
    @State private var pendingLikeIDs: Set<Int> = []
    @State private var likeGraceUntil: [Int: Date] = [:]
    @State private var error: String?
    @State private var commentsClip: Clip?
    @State private var workingClipID: Int?

    var body: some View {
        GeometryReader { geometry in
            let insets = geometry.safeAreaInsets
            content
                .frame(
                    width: max(0, geometry.size.width - insets.leading - insets.trailing),
                    height: max(0, geometry.size.height - insets.top - insets.bottom)
                )
                .overlay(alignment: .top) {
                    if let error {
                        TaillyErrorBanner(message: error)
                            .padding(.horizontal, 14)
                            .padding(.top, 8)
                    }
                }
                .padding(.top, insets.top)
                .padding(.bottom, insets.bottom)
                .padding(.leading, insets.leading)
                .padding(.trailing, insets.trailing)
        }
        .ignoresSafeArea()
        .background(Color.black)
        .task {
            await loadInitial()
            await poll()
        }
        .sheet(item: $commentsClip) { clip in
            ClipCommentsView(
                clipId: clip.id,
                currentUserId: currentUserId,
                initialCount: clip.commentsCount,
                onCountChanged: { count in
                    updateClipComments(clipID: clip.id, count: count)
                }
            )
            .presentationDetents([.fraction(0.68), .large])
            .presentationBackground(TaillyTheme.background)
        }
    }

    @ViewBuilder
    private var content: some View {
        if loadingInitial && clips.isEmpty {
            TaillyLoader()
        } else if clips.isEmpty {
            emptyState
        } else {
            clipPager
        }
    }

    @ViewBuilder
    private var emptyState: some View {
        if loadingInitial {
            TaillyLoader()
        } else if let error {
            VStack(spacing: 12) {
                TaillyErrorBanner(message: error)
                Button("Повторить") {
                    Task { await loadInitial() }
                }
                .buttonStyle(.taillySecondary)
            }
            .padding(24)
        } else {
            TaillyEmptyState(
                title: "Клипов пока нет",
                systemImage: "play.rectangle",
                description: "Здесь появятся короткие видео сообщества."
            )
            .padding(24)
        }
    }

    private var clipPager: some View {
        ScrollView(.vertical) {
            LazyVStack(spacing: 0) {
                ForEach(Array(clips.enumerated()), id: \.element.id) { index, clip in
                    ClipPage(
                        clip: clip,
                        currentUserId: currentUserId,
                        isActive: clip.id == currentClipID && commentsClip == nil,
                        isLikeWorking: pendingLikeIDs.contains(clip.id),
                        onLike: {
                            await toggleLike(clipID: clip.id)
                        },
                        onOpenComments: {
                            commentsClip = clip
                        },
                        onOpenUser: {
                            router.openUser(clip.author.id)
                        },
                        onDelete: {
                            Task { await deleteClip(clip) }
                        }
                    )
                    .containerRelativeFrame(.vertical)
                    .id(clip.id)
                    .onAppear {
                        if index >= clips.count - 3 {
                            Task { await loadMore() }
                        }
                    }
                }
            }
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.paging)
        .scrollPosition(id: $currentClipID)
        .scrollIndicators(.hidden)
        .background(Color.black)
    }

    private func loadInitial() async {
        loadingInitial = true
        defer { loadingInitial = false }
        do {
            let firstPage = try await api.clips(limit: AppConfiguration.pageSize, offset: 0)
            clips = firstPage
            currentClipID = clips.first?.id
            reachedEnd = firstPage.count < AppConfiguration.pageSize
            error = nil
        } catch {
            self.error = TaillyValidation.friendlyMessage(for: error)
        }
    }

    private func refreshFirstPage() async {
        do {
            let firstPage = try await api.clips(limit: AppConfiguration.pageSize, offset: 0)
            let now = Date()
            let firstPageIDs = Set(firstPage.map(\.id))
            let existingByID = Dictionary(
                clips.map { ($0.id, $0) },
                uniquingKeysWith: { first, _ in first }
            )
            let preservedFirstPage = firstPage.map { fresh -> Clip in
                guard let existing = existingByID[fresh.id],
                      pendingLikeIDs.contains(fresh.id)
                        || (likeGraceUntil[fresh.id] ?? .distantPast) > now else {
                    return fresh
                }
                return fresh.withLike(
                    ClipLikeState(
                        id: fresh.id,
                        likesCount: existing.likesCount,
                        isLiked: existing.isLiked
                    )
                )
            }
            let older = clips.filter { !firstPageIDs.contains($0.id) }
            clips = preservedFirstPage + older
            likeGraceUntil = likeGraceUntil.filter { $0.value > now }
            if currentClipID == nil || !clips.contains(where: { $0.id == currentClipID }) {
                currentClipID = clips.first?.id
            }
            if firstPage.count < AppConfiguration.pageSize {
                reachedEnd = true
            }
            error = nil
        } catch {
            if clips.isEmpty {
                self.error = TaillyValidation.friendlyMessage(for: error)
            }
        }
    }

    private func loadMore() async {
        guard !loadingMore, !reachedEnd, !clips.isEmpty else { return }
        loadingMore = true
        defer { loadingMore = false }
        do {
            let nextPage = try await api.clips(
                limit: AppConfiguration.pageSize,
                offset: clips.count
            )
            let existing = Set(clips.map(\.id))
            clips.append(contentsOf: nextPage.filter { !existing.contains($0.id) })
            reachedEnd = nextPage.count < AppConfiguration.pageSize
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

    private func toggleLike(clipID: Int) async {
        guard let index = clips.firstIndex(where: { $0.id == clipID }) else { return }
        guard !pendingLikeIDs.contains(clipID) else { return }
        pendingLikeIDs.insert(clipID)
        defer {
            pendingLikeIDs.remove(clipID)
            likeGraceUntil[clipID] = Date().addingTimeInterval(10)
        }
        let previous = clips[index]
        clips[index] = previous.withLike(
            ClipLikeState(
                id: previous.id,
                likesCount: max(0, previous.likesCount + (previous.isLiked ? -1 : 1)),
                isLiked: !previous.isLiked
            )
        )
        do {
            let state = previous.isLiked
                ? try await api.unlikeClip(clipId: previous.id)
                : try await api.likeClip(clipId: previous.id)
            if let currentIndex = clips.firstIndex(where: { $0.id == clipID }) {
                clips[currentIndex] = clips[currentIndex].withLike(state)
            }
            error = nil
        } catch {
            if let currentIndex = clips.firstIndex(where: { $0.id == clipID }) {
                clips[currentIndex] = previous
            }
            self.error = TaillyValidation.friendlyMessage(for: error)
        }
    }

    private func updateClipComments(clipID: Int, count: Int) {
        guard let index = clips.firstIndex(where: { $0.id == clipID }) else { return }
        clips[index] = clips[index].withCommentsCount(count)
    }

    private func deleteClip(_ clip: Clip) async {
        workingClipID = clip.id
        defer { workingClipID = nil }
        do {
            if try await api.deleteClip(id: clip.id) {
                clips.removeAll { $0.id == clip.id }
                if currentClipID == clip.id {
                    currentClipID = clips.first?.id
                }
                error = nil
            }
        } catch {
            self.error = TaillyValidation.friendlyMessage(for: error)
        }
    }
}

private struct ClipPage: View {
    let clip: Clip
    let currentUserId: Int
    let isActive: Bool
    let isLikeWorking: Bool
    let onLike: () async -> Void
    let onOpenComments: () -> Void
    let onOpenUser: () -> Void
    let onDelete: () -> Void

    @StateObject private var player = LoopingVideoPlayer()
    @State private var isDeleting = false

    var body: some View {
        ZStack {
            Color.black
            TaillyRemoteImage(url: clip.thumbnailUrl)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipped()
            PlayerSurface(player: player.player)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipped()

            Color.clear
                .contentShape(Rectangle())
                .onTapGesture { player.toggle() }

            VStack(spacing: 0) {
                HStack {
                    Spacer()
                    if clip.author.id == currentUserId {
                        Menu {
                            Button("Удалить", role: .destructive, action: onDelete)
                        } label: {
                            Image(systemName: "ellipsis")
                                .font(.system(size: 18, weight: .bold))
                                .foregroundStyle(.white)
                                .frame(width: 44, height: 44)
                                .background(Circle().fill(Color.black.opacity(0.35)))
                        }
                        .disabled(isDeleting)
                        .accessibilityLabel("Действия с клипом")
                    }
                }
                .padding(.horizontal, 12)
                .padding(.top, 8)
                Spacer()
                HStack(alignment: .bottom, spacing: 12) {
                    VStack(alignment: .leading, spacing: 8) {
                        if !clip.title.isEmpty, clip.title.lowercased() != "clip" {
                            Text(clip.title)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.white)
                                .lineLimit(2)
                        }
                        Button(action: onOpenUser) {
                            HStack(spacing: 8) {
                                TaillyAvatar(
                                    url: clip.author.avatar,
                                    username: clip.author.username,
                                    size: 38
                                )
                                Text("@\(clip.author.username)")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(.white)
                                    .lineLimit(1)
                            }
                        }
                        .buttonStyle(.plain)
                        if !player.isPlaying {
                            HStack(spacing: 6) {
                                Image(systemName: "pause.fill")
                                Text("Пауза")
                            }
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.white.opacity(0.9))
                        }
                    }
                    Spacer()
                    VStack(spacing: 12) {
                        Button {
                            Task { await onLike() }
                        } label: {
                            VStack(spacing: 4) {
                                Image(systemName: clip.isLiked ? "heart.fill" : "heart")
                                    .font(.system(size: 22, weight: .semibold))
                                    .foregroundStyle(clip.isLiked ? TaillyTheme.accent : .white)
                                    .frame(width: 48, height: 48)
                                    .background(Circle().fill(Color.white.opacity(0.2)))
                                Text("\(clip.likesCount)")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.white)
                            }
                        }
                        .buttonStyle(.plain)
                        .disabled(isLikeWorking)
                        .accessibilityLabel(clip.isLiked ? "Убрать лайк" : "Нравится")

                        Button(action: onOpenComments) {
                            VStack(spacing: 4) {
                                Image(systemName: "bubble.right")
                                    .font(.system(size: 21, weight: .semibold))
                                    .foregroundStyle(.white)
                                    .frame(width: 48, height: 48)
                                    .background(Circle().fill(Color.white.opacity(0.2)))
                                Text("\(clip.commentsCount)")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.white)
                            }
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Комментарии")
                    }
                }
                .padding(.horizontal, 12)
                .padding(.bottom, 16)
            }
        }
        .onAppear {
            configurePlayer()
            if isActive { player.play() }
        }
        .onDisappear {
            player.pause()
        }
        .onChange(of: isActive) { _, active in
            if active {
                configurePlayer()
                player.play()
            } else {
                player.pause()
            }
        }
    }

    private func configurePlayer() {
        guard let url = URL(string: clip.videoUrl), !clip.videoUrl.isEmpty else { return }
        player.setMuted(false)
        player.load(url: url)
    }
}
