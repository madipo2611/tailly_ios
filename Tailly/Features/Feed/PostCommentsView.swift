import SwiftUI

struct PostCommentsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.graphQLClient) private var api

    let currentUserId: Int
    let fullScreen: Bool
    let onPostUpdated: ((Post) -> Void)?
    let onPostDeleted: (() -> Void)?

    @State private var currentPost: Post
    @State private var comments: [Comment] = []
    @State private var text = ""
    @State private var showBlobmoji = false
    @State private var replyingTo: Comment?
    @State private var error: String?
    @State private var loading = true
    @State private var sending = false
    @State private var workingCommentID: Int?
    @State private var workingPostAction = false
    @FocusState private var inputFocused: Bool

    init(
        post: Post,
        currentUserId: Int,
        fullScreen: Bool = false,
        onPostUpdated: ((Post) -> Void)? = nil,
        onPostDeleted: (() -> Void)? = nil
    ) {
        self.currentUserId = currentUserId
        self.fullScreen = fullScreen
        self.onPostUpdated = onPostUpdated
        self.onPostDeleted = onPostDeleted
        _currentPost = State(initialValue: post)
    }

    var body: some View {
        TaillyScreen {
            VStack(spacing: 0) {
                header
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        postPreview
                        if let error {
                            TaillyErrorBanner(message: error)
                        }
                        if loading && comments.isEmpty {
                            TaillyLoader().frame(maxWidth: .infinity).padding(.vertical, 30)
                        } else if comments.isEmpty {
                            Text("Комментариев пока нет")
                                .font(.footnote)
                                .foregroundStyle(TaillyTheme.muted)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 24)
                        } else {
                            commentsList
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.bottom, 16)
                }
                .scrollDismissesKeyboard(.interactively)
                composer
            }
        }
        .task { await loadComments() }
    }

    private var header: some View {
        HStack {
            Text("Комментарии\(currentPost.commentsCount > 0 ? " · \(currentPost.commentsCount)" : "")")
                .font(.headline.weight(.bold))
            Spacer()
            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(TaillyTheme.muted)
                    .frame(width: 40, height: 40)
            }
            .accessibilityLabel("Закрыть")
        }
        .padding(.horizontal, 14)
        .padding(.top, 10)
        .padding(.bottom, 8)
    }

    private var postPreview: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                TaillyAvatar(url: currentPost.author.avatar, username: currentPost.author.username, size: 38)
                VStack(alignment: .leading, spacing: 2) {
                    Text(currentPost.author.username).fontWeight(.semibold)
                    Text(TaillyDateFormat.compact(currentPost.createdAt))
                        .font(.caption)
                        .foregroundStyle(TaillyTheme.muted)
                }
                Spacer()
                if currentPost.author.id == currentUserId {
                    Menu {
                        Button("Удалить", role: .destructive) {
                            Task { await deletePost() }
                        }
                    } label: {
                        Image(systemName: "ellipsis")
                            .foregroundStyle(TaillyTheme.muted)
                            .frame(width: 40, height: 40)
                    }
                    .disabled(workingPostAction)
                }
            }

            TaillyRemoteImage(url: currentPost.content)
                .frame(maxWidth: .infinity)
                .frame(height: fullScreen ? 260 : 220)
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))

            if !currentPost.title.isEmpty, currentPost.title.lowercased() != "новый пост" {
                BlobmojiText(text: currentPost.title)
                    .font(.subheadline.weight(.semibold))
            }

            HStack(spacing: 4) {
                Text("\(currentPost.likesCount)")
                    .font(.caption.weight(.semibold))
                Button {
                    Task { await toggleLike() }
                } label: {
                    Image(systemName: currentPost.isLiked ? "heart.fill" : "heart")
                        .foregroundStyle(currentPost.isLiked ? TaillyTheme.accent : .white)
                        .frame(width: 40, height: 40)
                }
                .disabled(workingPostAction)
                .accessibilityLabel(currentPost.isLiked ? "Убрать лайк" : "Нравится")
                Label("\(currentPost.commentsCount)", systemImage: "bubble.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(TaillyTheme.muted)
                Spacer()
            }
        }
    }

    private var commentsList: some View {
        LazyVStack(alignment: .leading, spacing: 14) {
            ForEach(rootComments, id: \.id) { comment in
                commentRow(comment, isReply: false)
                ForEach(replies(to: comment), id: \.id) { reply in
                    commentRow(reply, isReply: true)
                }
            }
        }
    }

    private var rootComments: [Comment] {
        let ids = Set(comments.map(\.id))
        return comments
            .filter { comment in
                guard let parent = comment.parentCommentId else { return true }
                return !ids.contains(parent)
            }
            .sorted { $0.createdAt < $1.createdAt }
    }

    private func replies(to comment: Comment) -> [Comment] {
        comments
            .filter { $0.parentCommentId == comment.id }
            .sorted { $0.createdAt < $1.createdAt }
    }

    private func commentRow(_ comment: Comment, isReply: Bool) -> some View {
        HStack(alignment: .top, spacing: 10) {
            if isReply { Spacer().frame(width: 26) }
            TaillyAvatar(
                url: comment.author.avatar,
                username: comment.author.username,
                size: isReply ? 28 : 34
            )
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(comment.author.username)
                        .font(.caption.weight(.bold))
                    Text(TaillyDateFormat.compact(comment.createdAt))
                        .font(.caption2)
                        .foregroundStyle(TaillyTheme.muted)
                    Spacer()
                    if comment.author.id == currentUserId {
                        Menu {
                            Button("Удалить", role: .destructive) {
                                Task { await deleteComment(comment) }
                            }
                        } label: {
                            Image(systemName: "ellipsis")
                                .font(.caption)
                                .foregroundStyle(TaillyTheme.muted)
                                .frame(width: 28, height: 28)
                        }
                        .disabled(workingCommentID == comment.id)
                    }
                }
                BlobmojiText(text: comment.content)
                    .font(.subheadline)
                    .fixedSize(horizontal: false, vertical: true)
                Button("Ответить") {
                    replyingTo = comment
                    inputFocused = true
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(TaillyTheme.accent)
            }
        }
    }

    private var composer: some View {
        VStack(spacing: 8) {
            if let replyingTo {
                HStack {
                    Text("Ответ для @\(replyingTo.author.username)")
                        .font(.caption)
                        .foregroundStyle(TaillyTheme.muted)
                    Spacer()
                    Button {
                        self.replyingTo = nil
                        inputFocused = false
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(TaillyTheme.muted)
                    }
                    .accessibilityLabel("Отменить ответ")
                }
            }

            if showBlobmoji {
                BlobmojiPickerInline(text: $text)
            }

            HStack(alignment: .bottom, spacing: 8) {
                BlobmojiPickerToggle(isExpanded: showBlobmoji) {
                    showBlobmoji.toggle()
                }
                TextField(
                    replyingTo == nil ? "Комментарий" : "Ответ",
                    text: $text,
                    axis: .vertical
                )
                .lineLimit(1...3)
                .textFieldStyle(.plain)
                .focused($inputFocused)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(TaillyTheme.input, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .stroke(TaillyTheme.border, lineWidth: 1)
                )

                Button {
                    Task { await send() }
                } label: {
                    if sending {
                        ProgressView().tint(.white).frame(width: 42, height: 42)
                    } else {
                        Image(systemName: "paperplane.fill")
                            .foregroundStyle(.white)
                            .frame(width: 42, height: 42)
                            .background(Circle().fill(TaillyTheme.accent))
                    }
                }
                .disabled(sending || text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .accessibilityLabel("Отправить комментарий")
            }
        }
        .padding(.horizontal, 14)
        .padding(.top, 8)
        .padding(.bottom, 8)
        .background(TaillyTheme.background.opacity(0.96))
    }

    private func loadComments() async {
        loading = true
        defer { loading = false }
        do {
            let loaded = try await api.comments(postId: currentPost.id)
            comments = loaded
            if currentPost.commentsCount != loaded.count {
                currentPost = currentPost.withCommentsCount(loaded.count)
                onPostUpdated?(currentPost)
            }
            error = nil
        } catch {
            self.error = TaillyValidation.friendlyMessage(for: error)
        }
    }

    private func toggleLike() async {
        guard !workingPostAction else { return }
        workingPostAction = true
        defer { workingPostAction = false }
        do {
            let state = currentPost.isLiked
                ? try await api.unlikePost(postId: currentPost.id)
                : try await api.likePost(postId: currentPost.id)
            currentPost = currentPost.withLike(state)
            onPostUpdated?(currentPost)
            error = nil
        } catch {
            self.error = TaillyValidation.friendlyMessage(for: error)
        }
    }

    private func send() async {
        let content = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !content.isEmpty, !sending else { return }
        sending = true
        defer { sending = false }
        do {
            let created = try await api.createComment(
                postId: currentPost.id,
                content: content,
                parentCommentId: replyingTo?.id
            )
            comments.append(created)
            text = ""
            replyingTo = nil
            inputFocused = false
            currentPost = currentPost.withCommentsCount(comments.count)
            onPostUpdated?(currentPost)
            error = nil
        } catch {
            self.error = TaillyValidation.friendlyMessage(for: error)
        }
    }

    private func deleteComment(_ comment: Comment) async {
        workingCommentID = comment.id
        defer { workingCommentID = nil }
        do {
            let deleted = try await api.deleteComment(id: comment.id)
            if deleted {
                let removedIDs = Set([comment.id] + comments.filter { $0.parentCommentId == comment.id }.map(\.id))
                comments.removeAll { removedIDs.contains($0.id) }
                currentPost = currentPost.withCommentsCount(comments.count)
                onPostUpdated?(currentPost)
                error = nil
            }
        } catch {
            self.error = TaillyValidation.friendlyMessage(for: error)
        }
    }

    private func deletePost() async {
        guard !workingPostAction else { return }
        workingPostAction = true
        defer { workingPostAction = false }
        do {
            let deleted = try await api.deletePost(id: currentPost.id)
            if deleted {
                onPostDeleted?()
                dismiss()
            }
        } catch {
            self.error = TaillyValidation.friendlyMessage(for: error)
        }
    }
}
