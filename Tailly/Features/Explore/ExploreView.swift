import SwiftUI

struct ExploreView: View {
    @Environment(\.graphQLClient) private var api

    let currentUserId: Int

    @State private var items: [ExploreItem] = []
    @State private var loading = true
    @State private var error: String?
    @State private var selectedItem: ExploreItem?

    var body: some View {
        TaillyScreen {
            VStack(spacing: 0) {
                header
                content
            }
        }
        .task { await load() }
        .fullScreenCover(item: $selectedItem) { item in
            ExploreDetailView(
                item: item,
                currentUserId: currentUserId,
                onPostUpdated: updatePost,
                onClipUpdated: updateClip,
                onDeleted: { removeItem(item) }
            )
        }
    }

    private var header: some View {
        HStack {
            Text("Интересное")
                .font(.system(size: 28, weight: .bold))
            Spacer()
            Button {
                Task { await load() }
            } label: {
                if loading {
                    ProgressView().tint(TaillyTheme.accent)
                        .frame(width: 44, height: 44)
                } else {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 21, weight: .semibold))
                        .foregroundStyle(TaillyTheme.accent)
                        .frame(width: 44, height: 44)
                }
            }
            .disabled(loading)
            .accessibilityLabel("Обновить рекомендации")
        }
        .padding(.horizontal, 14)
        .padding(.top, 10)
        .padding(.bottom, 8)
    }

    @ViewBuilder
    private var content: some View {
        if loading && items.isEmpty {
            TaillyLoader().frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let error, items.isEmpty {
            VStack(spacing: 12) {
                Text("Не удалось загрузить рекомендации")
                    .font(.headline)
                TaillyErrorBanner(message: error)
                Button("Повторить") {
                    Task { await load() }
                }
                .buttonStyle(.taillySecondary)
            }
            .padding(24)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if items.isEmpty {
            TaillyEmptyState(
                title: "Пока нет рекомендаций",
                systemImage: "safari",
                description: "Загляните позже — рекомендации появятся здесь."
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollView {
                LazyVGrid(
                    columns: [
                        GridItem(.flexible(), spacing: 10),
                        GridItem(.flexible(), spacing: 10)
                    ],
                    spacing: 10
                ) {
                    ForEach(items) { item in
                        ExploreCard(
                            item: item,
                            onOpen: { open(item) },
                            onInterested: { record(item, type: "interested") },
                            onNotInterested: { Task { await notInterested(item) } }
                        )
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .padding(.bottom, 20)
            }
            .refreshable { await load() }
        }
    }

    private func load() async {
        loading = true
        defer { loading = false }
        do {
            items = try await api.explore(limit: 30, offset: 0, contentType: nil)
            error = nil
        } catch {
            self.error = TaillyValidation.friendlyMessage(for: error)
        }
    }

    private func open(_ item: ExploreItem) {
        record(item, type: "view")
        selectedItem = item
    }

    private func record(_ item: ExploreItem, type: String) {
        Task {
            try? await api.recordExploreInteraction(
                contentId: item.contentId,
                contentType: item.contentType,
                interactionType: type
            )
        }
    }

    private func notInterested(_ item: ExploreItem) async {
        try? await api.recordExploreInteraction(
            contentId: item.contentId,
            contentType: item.contentType,
            interactionType: "not_interested"
        )
        items.removeAll { $0.id == item.id }
    }

    private func updatePost(_ post: Post) {
        guard let index = items.firstIndex(where: {
            $0.contentType.lowercased() != "clip" && $0.contentId == post.id
        }) else { return }
        let old = items[index]
        items[index] = ExploreItem(
            contentType: old.contentType,
            contentId: old.contentId,
            relevanceScore: old.relevanceScore,
            title: post.title.isEmpty ? old.title : post.title,
            mediaUrl: old.mediaUrl,
            thumbnailUrl: old.thumbnailUrl,
            author: post.author,
            likesCount: post.likesCount,
            commentsCount: post.commentsCount,
            isLiked: post.isLiked,
            createdAt: old.createdAt
        )
    }

    private func updateClip(_ clip: Clip) {
        guard let index = items.firstIndex(where: {
            $0.contentType.lowercased() == "clip" && $0.contentId == clip.id
        }) else { return }
        let old = items[index]
        items[index] = ExploreItem(
            contentType: old.contentType,
            contentId: old.contentId,
            relevanceScore: old.relevanceScore,
            title: clip.title.isEmpty ? old.title : clip.title,
            mediaUrl: old.mediaUrl,
            thumbnailUrl: old.thumbnailUrl,
            author: clip.author,
            likesCount: clip.likesCount,
            commentsCount: clip.commentsCount,
            isLiked: clip.isLiked,
            createdAt: old.createdAt
        )
    }

    private func removeItem(_ item: ExploreItem) {
        items.removeAll { $0.id == item.id }
    }
}

private struct ExploreCard: View {
    let item: ExploreItem
    let onOpen: () -> Void
    let onInterested: () -> Void
    let onNotInterested: () -> Void

    private var isClip: Bool {
        item.contentType.lowercased() == "clip"
    }

    private var imageURL: String? {
        isClip ? (item.thumbnailUrl ?? item.mediaUrl) : item.mediaUrl
    }

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Button(action: onOpen) {
                ZStack(alignment: .bottomLeading) {
                    TaillyRemoteImage(url: imageURL)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    LinearGradient(
                        colors: [.clear, .black.opacity(0.8)],
                        startPoint: .center,
                        endPoint: .bottom
                    )
                    if isClip {
                        Image(systemName: "play.fill")
                            .font(.system(size: 18, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: 42, height: 42)
                            .background(Circle().fill(Color.black.opacity(0.45)))
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        Text(item.title)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                        if let author = item.author {
                            Text("@\(author.username)")
                                .font(.caption2)
                                .foregroundStyle(.white.opacity(0.8))
                                .lineLimit(1)
                        }
                        HStack(spacing: 10) {
                            Label("\(item.likesCount)", systemImage: "heart.fill")
                            Label("\(item.commentsCount)", systemImage: "bubble.right.fill")
                        }
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.white)
                    }
                    .padding(10)
                }
                .aspectRatio(1, contentMode: .fit)
                .background(TaillyTheme.card)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Открыть \(item.title)")

            Menu {
                Button("Интересно", action: onInterested)
                Button("Не интересно", role: .destructive, action: onNotInterested)
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 34, height: 34)
                    .background(Circle().fill(Color.black.opacity(0.42)))
            }
            .padding(8)
            .accessibilityLabel("Действия с рекомендацией")
        }
    }
}

private struct ExploreDetailView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.graphQLClient) private var api

    let item: ExploreItem
    let currentUserId: Int
    let onPostUpdated: (Post) -> Void
    let onClipUpdated: (Clip) -> Void
    let onDeleted: () -> Void

    @State private var post: Post?
    @State private var clip: Clip?
    @State private var error: String?

    var body: some View {
        Group {
            if let clip {
                ClipViewerSheet(
                    clip: clip,
                    currentUserId: currentUserId,
                    fullScreen: true,
                    onUpdated: onClipUpdated,
                    onDeleted: onDeleted
                )
            } else if let post {
                PostCommentsView(
                    post: post,
                    currentUserId: currentUserId,
                    fullScreen: true,
                    onPostUpdated: onPostUpdated,
                    onPostDeleted: onDeleted
                )
            } else if let error {
                TaillyScreen {
                    ZStack(alignment: .topTrailing) {
                        VStack(spacing: 12) {
                            TaillyErrorBanner(message: error)
                            Button("Закрыть") { dismiss() }
                                .buttonStyle(.taillySecondary)
                        }
                        .padding(24)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        Button {
                            dismiss()
                        } label: {
                            Image(systemName: "xmark")
                                .foregroundStyle(TaillyTheme.muted)
                                .frame(width: 44, height: 44)
                        }
                        .padding(8)
                        .accessibilityLabel("Закрыть")
                    }
                }
            } else {
                TaillyScreen {
                    ZStack(alignment: .topTrailing) {
                        TaillyLoader()
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                        Button {
                            dismiss()
                        } label: {
                            Image(systemName: "xmark")
                                .foregroundStyle(TaillyTheme.muted)
                                .frame(width: 44, height: 44)
                        }
                        .padding(8)
                        .accessibilityLabel("Закрыть")
                    }
                }
            }
        }
        .task { await load() }
    }

    private func load() async {
        do {
            if item.contentType.lowercased() == "clip" {
                clip = try await api.clip(id: item.contentId)
            } else {
                post = try await api.post(id: item.contentId)
            }
            error = nil
        } catch {
            self.error = TaillyValidation.friendlyMessage(for: error)
        }
    }
}
