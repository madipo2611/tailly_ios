import AVFoundation
import SwiftUI

struct StoryViewerGroup: Identifiable {
    let author: User
    let stories: [Story]
    var id: Int { author.id }
}

struct StoryViewerSelection: Identifiable {
    let id = UUID()
    let groups: [StoryViewerGroup]
    let initialGroupIndex: Int
    let allowDelete: Bool

    init(groups: [StoryViewerGroup], initialGroupIndex: Int, allowDelete: Bool = true) {
        self.groups = groups
        self.initialGroupIndex = initialGroupIndex
        self.allowDelete = allowDelete
    }
}

struct StoryViewer: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.graphQLClient) private var api

    let currentUserId: Int
    let allowDelete: Bool

    @State private var groups: [StoryViewerGroup]
    @State private var groupIndex: Int
    @State private var storyIndex = 0
    @State private var progress = 0.0
    @State private var openedAt = Date()
    @State private var activeMilliseconds = 0
    @State private var recordedSeen: Set<Int> = []
    @State private var isHolding = false
    @State private var isShowingViewers = false
    @State private var viewerTotals: [Int: Int] = [:]
    @State private var reactionOverrides: [Int: String?] = [:]
    @State private var replyText = ""
    @State private var replySent = false
    @State private var error: String?
    @State private var pressTask: Task<Void, Never>?
    @State private var pressStartedAt: Date?
    @State private var player = AVPlayer()
    @State private var isCurrentVideo = false
    @FocusState private var replyFocused: Bool

    init(
        selection: StoryViewerSelection,
        currentUserId: Int,
        onSeen: @escaping (Int) -> Void = { _ in },
        onDeleted: @escaping (Story) -> Void = { _ in }
    ) {
        self.currentUserId = currentUserId
        self.allowDelete = selection.allowDelete
        self.onSeen = onSeen
        self.onDeleted = onDeleted
        _groups = State(initialValue: selection.groups)
        _groupIndex = State(initialValue: max(0, min(selection.initialGroupIndex, max(0, selection.groups.count - 1))))
    }

    private let onSeen: (Int) -> Void
    private let onDeleted: (Story) -> Void

    private var currentGroup: StoryViewerGroup? {
        groups.indices.contains(groupIndex) ? groups[groupIndex] : nil
    }

    private var currentStory: Story? {
        guard let currentGroup, currentGroup.stories.indices.contains(storyIndex) else { return nil }
        return currentGroup.stories[storyIndex]
    }

    private var isOwnStory: Bool {
        currentStory?.author.id == currentUserId
    }

    private var shouldPause: Bool {
        isHolding || replyFocused || isShowingViewers
    }

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                Color.black.ignoresSafeArea()

                if let story = currentStory, let group = currentGroup {
                    media(for: story, size: proxy.size)
                    scrims
                    tapAndHoldLayer(width: proxy.size.width, height: proxy.size.height)
                    storyContent(story: story, group: group)
                } else {
                    ZStack(alignment: .topTrailing) {
                        ProgressView().tint(.white)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                        Button {
                            dismiss()
                        } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: 15, weight: .bold))
                                .foregroundStyle(.white)
                                .frame(width: 40, height: 40)
                                .background(Circle().fill(Color.black.opacity(0.35)))
                        }
                        .padding(12)
                        .accessibilityLabel("Закрыть")
                    }
                }
            }
        }
        .preferredColorScheme(.dark)
        .task(id: currentStory?.id) {
            await runCurrentStory()
        }
        .onDisappear {
            pressTask?.cancel()
            player.pause()
            recordSeen()
        }
        .sheet(isPresented: $isShowingViewers) {
            if let story = currentStory {
                StoryViewersSheet(storyId: story.id, initialTotal: viewerTotals[story.id])
            }
        }
    }

    @ViewBuilder
    private func media(for story: Story, size: CGSize) -> some View {
        let source = story.sourceUrl.isEmpty ? (story.previewUrl ?? "") : story.sourceUrl
        let preview = story.previewUrl?.isEmpty == false ? story.previewUrl : source

        ZStack {
            TaillyRemoteImage(url: preview)
                .frame(width: size.width, height: size.height)
                .clipped()

            if isCurrentVideo {
                PlayerSurface(player: player)
                    .frame(width: size.width, height: size.height)
                    .clipped()
            }
        }
        .ignoresSafeArea()
    }

    private var scrims: some View {
        VStack(spacing: 0) {
            LinearGradient(
                colors: [.black.opacity(0.6), .clear],
                startPoint: .top,
                endPoint: .bottom
            )
            .frame(height: 170)
            Spacer()
            LinearGradient(
                colors: [.clear, .black.opacity(0.72)],
                startPoint: .top,
                endPoint: .bottom
            )
            .frame(height: 260)
        }
        .ignoresSafeArea()
    }

    @ViewBuilder
    private func storyContent(story: Story, group: StoryViewerGroup) -> some View {
        VStack(spacing: 10) {
            VStack(spacing: 10) {
                storyProgressBars(for: group)
                storyHeader(story: story, group: group)
            }
            .padding(.horizontal, 12)
            .padding(.top, 8)

            if story.author.id == currentUserId,
               !story.moderationStatus.isEmpty,
               story.moderationStatus.uppercased() != "APPROVED" {
                ModerationBanner(
                    status: story.moderationStatus,
                    reason: story.moderationReason
                )
                .padding(.horizontal, 12)
            }

            Spacer()

            VStack(spacing: 10) {
                if !story.caption.isEmpty {
                    BlobmojiText(text: story.caption)
                        .font(.subheadline)
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 20)
                }

                if let error {
                    Text(error)
                        .font(.caption)
                        .foregroundStyle(TaillyTheme.danger)
                        .padding(.horizontal, 20)
                }

                if !isOwnStory {
                    reactionRow(for: story)
                }

                if !isOwnStory && story.allowReplies {
                    replyRow
                }

                if replySent {
                    Text("Ответ отправлен")
                        .font(.caption)
                        .foregroundStyle(TaillyTheme.success)
                }
            }
            .padding(.horizontal, 12)
            .padding(.bottom, 8)
        }
    }

    private func storyProgressBars(for group: StoryViewerGroup) -> some View {
        HStack(spacing: 4) {
            ForEach(group.stories.indices, id: \.self) { index in
                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.white.opacity(0.32))
                        Capsule()
                            .fill(Color.white)
                            .frame(width: proxy.size.width * progressFor(index))
                    }
                }
                .frame(height: 3)
            }
        }
    }

    private func storyHeader(story: Story, group: StoryViewerGroup) -> some View {
        HStack(spacing: 10) {
            TaillyAvatar(url: group.author.avatar, username: group.author.username, size: 34)
            VStack(alignment: .leading, spacing: 1) {
                Text(group.author.username)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                Text(TaillyDateFormat.compact(story.createdAt))
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.75))
            }
            Spacer()

            if isOwnStory {
                Button {
                    isShowingViewers = true
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "eye")
                        Text("\(viewerTotals[story.id] ?? story.viewsCount)")
                    }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 10)
                    .frame(height: 34)
                    .background(Capsule().fill(Color.black.opacity(0.35)))
                }
                .accessibilityLabel("Просмотры истории")
            }

            if isOwnStory && allowDelete {
                Button {
                    Task { await deleteCurrentStory() }
                } label: {
                    Image(systemName: "trash")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 34, height: 34)
                        .background(Circle().fill(Color.black.opacity(0.35)))
                }
                .accessibilityLabel("Удалить историю")
            }

            Button {
                close()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 34, height: 34)
                    .background(Circle().fill(Color.black.opacity(0.35)))
            }
            .accessibilityLabel("Закрыть")
        }
    }

    private func reactionRow(for story: Story) -> some View {
        let selected = reactionOverrides[story.id] ?? (story.viewerState.isReacted ? story.viewerState.reactionType : nil)
        return HStack(spacing: 8) {
            ForEach(StoryReaction.allCases, id: \.rawValue) { reaction in
                Button {
                    Task { await toggleReaction(reaction, story: story) }
                } label: {
                    Text(reaction.emoji)
                        .font(.title2)
                        .frame(width: 42, height: 42)
                        .background(
                            Circle().fill(
                                selected == reaction.rawValue ? TaillyTheme.accent.opacity(0.35) : Color.black.opacity(0.28)
                            )
                        )
                        .overlay(
                            Circle().stroke(
                                selected == reaction.rawValue ? TaillyTheme.accent : Color.white.opacity(0.18),
                                lineWidth: 1
                            )
                        )
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Реакция \(reaction.name)")
            }
        }
    }

    private var replyRow: some View {
        HStack(spacing: 8) {
            TextField("Ответить…", text: $replyText)
                .textFieldStyle(.plain)
                .foregroundStyle(.white)
                .focused($replyFocused)
                .submitLabel(.send)
                .onSubmit { Task { await sendReply() } }
                .padding(.horizontal, 14)
                .frame(height: 42)
                .background(Color.black.opacity(0.35), in: Capsule())
                .overlay(Capsule().stroke(Color.white.opacity(0.25), lineWidth: 1))
            Button {
                Task { await sendReply() }
            } label: {
                Image(systemName: "paperplane.fill")
                    .foregroundStyle(.white)
                    .frame(width: 42, height: 42)
                    .background(Circle().fill(TaillyTheme.accent))
            }
            .disabled(replyText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            .accessibilityLabel("Отправить ответ")
        }
    }

    private func tapAndHoldLayer(width: CGFloat, height: CGFloat) -> some View {
        Color.clear
            .contentShape(Rectangle())
            .frame(width: width, height: height)
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        guard pressStartedAt == nil else { return }
                        pressStartedAt = Date()
                        pressTask?.cancel()
                        pressTask = Task {
                            try? await Task.sleep(nanoseconds: 180_000_000)
                            guard !Task.isCancelled else { return }
                            await MainActor.run { isHolding = true }
                        }
                    }
                    .onEnded { value in
                        pressTask?.cancel()
                        let wasHolding = isHolding
                        let start = pressStartedAt ?? Date()
                        let duration = Date().timeIntervalSince(start)
                        isHolding = false
                        pressStartedAt = nil
                        guard !wasHolding else { return }
                        guard abs(value.translation.width) < 24, abs(value.translation.height) < 24 else { return }
                        if duration < 0.5 {
                            if value.location.x < width / 2 {
                                previousStory()
                            } else {
                                nextStory()
                            }
                        }
                    }
            )
            .accessibilityHidden(true)
    }

    private func progressFor(_ index: Int) -> Double {
        if index < storyIndex { return 1 }
        if index == storyIndex { return progress }
        return 0
    }

    private func runCurrentStory() async {
        guard let story = currentStory else { return }
        progress = 0
        activeMilliseconds = 0
        openedAt = Date()
        replyText = ""
        replySent = false
        error = nil
        isHolding = false
        replyFocused = false
        isShowingViewers = false

        let own = story.author.id == currentUserId
        if own {
            Task {
                if let page = try? await api.storyViewers(storyId: story.id) {
                    await MainActor.run {
                        viewerTotals[story.id] = page.totalCount
                    }
                }
            }
        }

        isCurrentVideo = story.mediaType.lowercased().hasPrefix("video")
        let duration: Double
        let playbackEnd: Double
        if isCurrentVideo, let url = URL(string: story.sourceUrl) {
            let asset = AVURLAsset(url: url)
            let loaded = try? await asset.load(.duration)
            let rawSeconds = loaded?.seconds ?? 8
            let seconds = rawSeconds.isFinite && rawSeconds > 0 ? rawSeconds : 8
            duration = min(30, max(4, seconds))
            playbackEnd = min(seconds, duration)
            player.replaceCurrentItem(with: AVPlayerItem(asset: asset))
            player.isMuted = false
            if !shouldPause { player.play() }
        } else {
            duration = 5
            playbackEnd = 5
            player.pause()
            player.replaceCurrentItem(with: nil)
        }

        var activeSeconds = 0.0
        while !Task.isCancelled {
            try? await Task.sleep(nanoseconds: 50_000_000)
            guard !Task.isCancelled else { return }

            if isCurrentVideo {
                if shouldPause {
                    if player.rate != 0 { player.pause() }
                } else {
                    if player.rate == 0 {
                        player.play()
                    }
                    let current = player.currentTime().seconds
                    if current.isFinite {
                        let clamped = max(0, current)
                        activeMilliseconds = Int(clamped * 1_000)
                        progress = min(1, clamped / duration)
                        if clamped >= playbackEnd - 0.1 {
                            nextStory()
                            return
                        }
                    }
                    if player.currentItem?.status == .failed {
                        nextStory()
                        return
                    }
                }
            } else if !shouldPause {
                activeSeconds += 0.05
                activeMilliseconds = Int(min(activeSeconds, duration) * 1_000)
                progress = min(1, activeSeconds / duration)
                if activeSeconds >= duration {
                    nextStory()
                    return
                }
            }
        }
    }

    private func nextStory() {
        recordSeen()
        guard let group = currentGroup else {
            dismiss()
            return
        }
        if storyIndex + 1 < group.stories.count {
            storyIndex += 1
        } else if groupIndex + 1 < groups.count {
            groupIndex += 1
            storyIndex = 0
        } else {
            dismiss()
        }
    }

    private func previousStory() {
        recordSeen()
        if storyIndex > 0 {
            storyIndex -= 1
        } else if groupIndex > 0 {
            groupIndex -= 1
            storyIndex = max(0, groups[groupIndex].stories.count - 1)
        }
    }

    private func recordSeen() {
        guard let story = currentStory, !recordedSeen.contains(story.id) else { return }
        recordedSeen.insert(story.id)
        onSeen(story.id)
        let event = (storyId: story.id, viewedAt: openedAt, viewDurationMs: activeMilliseconds)
        Task {
            _ = try? await api.markStoriesSeen(events: [event])
        }
    }

    private func toggleReaction(_ reaction: StoryReaction, story: Story) async {
        let current = reactionOverrides[story.id] ?? (story.viewerState.isReacted ? story.viewerState.reactionType : nil)
        let removing = current == reaction.rawValue
        reactionOverrides[story.id] = removing ? nil : reaction.rawValue
        do {
            if removing {
                _ = try await api.removeStoryReaction(storyId: story.id)
            } else {
                _ = try await api.reactToStory(storyId: story.id, reactionType: reaction.rawValue)
            }
        } catch {
            reactionOverrides[story.id] = current
            self.error = TaillyValidation.friendlyMessage(for: error)
        }
    }

    private func sendReply() async {
        guard let story = currentStory else { return }
        let text = replyText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        do {
            _ = try await api.sendStoryReply(storyId: story.id, text: text)
            replyText = ""
            replySent = true
            replyFocused = false
            error = nil
        } catch {
            self.error = TaillyValidation.friendlyMessage(for: error)
        }
    }

    private func deleteCurrentStory() async {
        guard let story = currentStory, isOwnStory, allowDelete else { return }
        do {
            _ = try await api.deleteStory(id: story.id)
            onDeleted(story)
            dismiss()
        } catch {
            self.error = TaillyValidation.friendlyMessage(for: error)
        }
    }

    private func close() {
        recordSeen()
        dismiss()
    }
}

private struct StoryViewersSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.graphQLClient) private var api

    let storyId: Int
    let initialTotal: Int?

    @State private var viewers: [StoryView] = []
    @State private var total: Int?
    @State private var error: String?
    @State private var loading = true

    var body: some View {
        NavigationStack {
            TaillyScreen {
                Group {
                    if loading {
                        TaillyLoader()
                    } else if let error, viewers.isEmpty {
                        TaillyEmptyState(
                            title: "Не удалось загрузить просмотры",
                            systemImage: "eye.slash",
                            description: error
                        )
                    } else if viewers.isEmpty {
                        TaillyEmptyState(
                            title: "Просмотров пока нет",
                            systemImage: "eye",
                            description: "Здесь появятся пользователи, которые открыли историю."
                        )
                    } else {
                        ScrollView {
                            LazyVStack(spacing: 10) {
                                ForEach(viewers, id: \.viewer.id) { view in
                                    HStack(spacing: 12) {
                                        TaillyAvatar(
                                            url: view.viewer.avatar,
                                            username: view.viewer.username,
                                            size: 40
                                        )
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(view.viewer.username).fontWeight(.semibold)
                                            Text(TaillyDateFormat.compact(view.viewedAt))
                                                .font(.caption)
                                                .foregroundStyle(TaillyTheme.muted)
                                        }
                                        Spacer()
                                    }
                                    .padding(12)
                                    .background(TaillyTheme.card, in: RoundedRectangle(cornerRadius: 16))
                                }
                            }
                            .padding(14)
                        }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Готово") { dismiss() }
                        .foregroundStyle(TaillyTheme.accent)
                }
            }
        }
        .task { await load() }
        .presentationDetents([.medium, .large])
        .presentationBackground(TaillyTheme.background)
    }

    private func load() async {
        loading = true
        defer { loading = false }
        if let initialTotal {
            total = initialTotal
        }
        do {
            let page = try await api.storyViewers(storyId: storyId)
            viewers = page.viewers
            total = page.totalCount
            error = nil
        } catch {
            self.error = TaillyValidation.friendlyMessage(for: error)
        }
    }

    private var title: String {
        if let total {
            return "Просмотры · \(total)"
        }
        return "Просмотры"
    }
}

private enum StoryReaction: String, CaseIterable {
    case like = "LIKE"
    case love = "LOVE"
    case fire = "FIRE"
    case laugh = "LAUGH"
    case wow = "WOW"
    case sad = "SAD"

    var emoji: String {
        switch self {
        case .like: return "👍"
        case .love: return "❤️"
        case .fire: return "🔥"
        case .laugh: return "😂"
        case .wow: return "😮"
        case .sad: return "😢"
        }
    }

    var name: String {
        switch self {
        case .like: return "нравится"
        case .love: return "любовь"
        case .fire: return "огонь"
        case .laugh: return "смех"
        case .wow: return "удивление"
        case .sad: return "грусть"
        }
    }
}
