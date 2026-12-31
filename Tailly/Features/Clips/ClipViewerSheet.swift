import SwiftUI

struct ClipViewerSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.graphQLClient) private var api

    let currentUserId: Int
    let fullScreen: Bool
    let onUpdated: ((Clip) -> Void)?
    let onDeleted: (() -> Void)?

    @State private var currentClip: Clip
    @State private var error: String?
    @State private var workingLike = false
    @State private var workingDelete = false
    @State private var showComments = false
    @State private var resumeAfterComments = false
    @StateObject private var player = LoopingVideoPlayer()

    init(
        clip: Clip,
        currentUserId: Int,
        fullScreen: Bool = false,
        onUpdated: ((Clip) -> Void)? = nil,
        onDeleted: (() -> Void)? = nil
    ) {
        self.currentUserId = currentUserId
        self.fullScreen = fullScreen
        self.onUpdated = onUpdated
        self.onDeleted = onDeleted
        _currentClip = State(initialValue: clip)
    }

    var body: some View {
        TaillyScreen {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    topBar
                    video
                    actions
                    if !currentClip.title.isEmpty, currentClip.title.lowercased() != "clip" {
                        Text(currentClip.title)
                            .font(.subheadline.weight(.semibold))
                    }
                    ModerationBanner(
                        status: currentClip.moderationStatus,
                        reason: currentClip.moderationReason
                    )
                    if let error {
                        TaillyErrorBanner(message: error)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.top, 8)
                .padding(.bottom, 20)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .task(id: currentClip.videoUrl) {
            player.setMuted(false)
            if let url = URL(string: currentClip.videoUrl), !currentClip.videoUrl.isEmpty {
                player.load(url: url)
                player.play()
                error = nil
            } else {
                error = "Не удалось открыть видео."
            }
        }
        .onDisappear {
            player.pause()
        }
        .sheet(isPresented: $showComments, onDismiss: {
            if resumeAfterComments {
                resumeAfterComments = false
                player.play()
            }
        }) {
            ClipCommentsView(
                clipId: currentClip.id,
                currentUserId: currentUserId,
                initialCount: currentClip.commentsCount,
                onCountChanged: { count in
                    currentClip = currentClip.withCommentsCount(count)
                    onUpdated?(currentClip)
                }
            )
            .presentationDetents([.fraction(0.68), .large])
            .presentationBackground(TaillyTheme.background)
        }
    }

    private var topBar: some View {
        HStack(spacing: 10) {
            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(TaillyTheme.muted)
                    .frame(width: 40, height: 40)
            }
            .accessibilityLabel("Закрыть")

            TaillyAvatar(
                url: currentClip.author.avatar,
                username: currentClip.author.username,
                size: 40
            )
            VStack(alignment: .leading, spacing: 2) {
                Text(currentClip.author.username).fontWeight(.semibold)
                Text(TaillyDateFormat.compact(currentClip.createdAt))
                    .font(.caption)
                    .foregroundStyle(TaillyTheme.muted)
            }
            Spacer()

            if currentClip.author.id == currentUserId {
                Menu {
                    Button("Удалить", role: .destructive) {
                        Task { await deleteClip() }
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .foregroundStyle(TaillyTheme.muted)
                        .frame(width: 40, height: 40)
                }
                .disabled(workingDelete)
                .accessibilityLabel("Действия с клипом")
            }
        }
    }

    private var video: some View {
        ZStack {
            TaillyRemoteImage(url: currentClip.thumbnailUrl)
                .frame(maxWidth: .infinity)
                .frame(height: 520)
                .clipped()
            PlayerSurface(player: player.player)
                .frame(maxWidth: .infinity)
                .frame(height: 520)
                .clipped()
            if !player.isPlaying {
                Image(systemName: "play.fill")
                    .font(.system(size: 44, weight: .bold))
                    .foregroundStyle(.white.opacity(0.9))
                    .frame(width: 76, height: 76)
                    .background(Circle().fill(Color.black.opacity(0.35)))
            }
        }
        .background(Color.black)
        .clipShape(RoundedRectangle(cornerRadius: fullScreen ? 0 : 18, style: .continuous))
        .contentShape(Rectangle())
        .onTapGesture { player.toggle() }
        .accessibilityLabel(player.isPlaying ? "Пауза" : "Воспроизвести клип")
    }

    private var actions: some View {
        HStack(spacing: 6) {
            Text("\(currentClip.likesCount)")
                .font(.caption.weight(.semibold))
            Button {
                Task { await toggleLike() }
            } label: {
                Image(systemName: currentClip.isLiked ? "heart.fill" : "heart")
                    .foregroundStyle(currentClip.isLiked ? TaillyTheme.accent : .white)
                    .frame(width: 42, height: 42)
            }
            .disabled(workingLike)
            .accessibilityLabel(currentClip.isLiked ? "Убрать лайк" : "Нравится")

            Button {
                player.toggle()
            } label: {
                Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                    .frame(width: 42, height: 42)
            }
            .accessibilityLabel(player.isPlaying ? "Пауза" : "Воспроизвести")

            Button {
                resumeAfterComments = player.isPlaying
                player.pause()
                showComments = true
            } label: {
                Label("Комментарии", systemImage: "bubble.right")
            }
            .buttonStyle(.taillyPill)
            .accessibilityLabel("Комментарии")
            Spacer()
        }
    }

    private func toggleLike() async {
        guard !workingLike else { return }
        workingLike = true
        defer { workingLike = false }
        let previous = currentClip
        currentClip = currentClip.withLike(
            ClipLikeState(
                id: currentClip.id,
                likesCount: max(0, currentClip.likesCount + (currentClip.isLiked ? -1 : 1)),
                isLiked: !currentClip.isLiked
            )
        )
        do {
            let state = previous.isLiked
                ? try await api.unlikeClip(clipId: previous.id)
                : try await api.likeClip(clipId: previous.id)
            currentClip = currentClip.withLike(state)
            onUpdated?(currentClip)
            error = nil
        } catch {
            currentClip = previous
            self.error = TaillyValidation.friendlyMessage(for: error)
        }
    }

    private func deleteClip() async {
        guard !workingDelete else { return }
        workingDelete = true
        defer { workingDelete = false }
        do {
            if try await api.deleteClip(id: currentClip.id) {
                player.pause()
                onDeleted?()
                dismiss()
            }
        } catch {
            self.error = TaillyValidation.friendlyMessage(for: error)
        }
    }
}
