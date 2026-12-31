import SwiftUI

struct ClipCommentsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.graphQLClient) private var api

    let clipId: Int
    let currentUserId: Int
    let initialCount: Int?
    let onCountChanged: ((Int) -> Void)?

    @State private var comments: [ClipComment] = []
    @State private var text = ""
    @State private var showBlobmoji = false
    @State private var replyingTo: ClipComment?
    @State private var totalCount: Int
    @State private var error: String?
    @State private var loading = true
    @State private var sending = false
    @State private var workingCommentID: Int?
    @FocusState private var inputFocused: Bool

    init(
        clipId: Int,
        currentUserId: Int,
        initialCount: Int? = nil,
        onCountChanged: ((Int) -> Void)? = nil
    ) {
        self.clipId = clipId
        self.currentUserId = currentUserId
        self.initialCount = initialCount
        self.onCountChanged = onCountChanged
        _totalCount = State(initialValue: initialCount ?? 0)
    }

    var body: some View {
        TaillyScreen {
            VStack(spacing: 0) {
                HStack {
                    Text("Комментарии\(totalCount > 0 ? " · \(totalCount)" : "")")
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

                ScrollView {
                    if let error {
                        TaillyErrorBanner(message: error)
                            .padding(.horizontal, 14)
                            .padding(.bottom, 8)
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
                        LazyVStack(alignment: .leading, spacing: 14) {
                            ForEach(rootComments, id: \.id) { comment in
                                commentRow(comment, isReply: false)
                                ForEach(replies(to: comment), id: \.id) { reply in
                                    commentRow(reply, isReply: true)
                                }
                            }
                        }
                        .padding(.horizontal, 14)
                        .padding(.bottom, 16)
                    }
                }
                .scrollDismissesKeyboard(.interactively)
                composer
            }
        }
        .task { await load() }
    }

    private var rootComments: [ClipComment] {
        let ids = Set(comments.map(\.id))
        return comments
            .filter { comment in
                guard let parent = comment.parentCommentId else { return true }
                return !ids.contains(parent)
            }
            .sorted { $0.createdAt < $1.createdAt }
    }

    private func replies(to comment: ClipComment) -> [ClipComment] {
        comments
            .filter { $0.parentCommentId == comment.id }
            .sorted { $0.createdAt < $1.createdAt }
    }

    private func commentRow(_ comment: ClipComment, isReply: Bool) -> some View {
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
                                Task { await delete(comment) }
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

    private func load() async {
        loading = true
        defer { loading = false }
        do {
            let loaded = try await api.clipComments(clipId: clipId)
            comments = loaded
            let previous = totalCount
            if initialCount == nil {
                totalCount = loaded.count
            } else {
                totalCount = max(totalCount, loaded.count)
            }
            if totalCount != previous {
                onCountChanged?(totalCount)
            }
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
            let created = try await api.createClipComment(
                clipId: clipId,
                content: content,
                parentCommentId: replyingTo?.id
            )
            comments.append(created)
            text = ""
            replyingTo = nil
            inputFocused = false
            totalCount += 1
            onCountChanged?(totalCount)
            error = nil
        } catch {
            self.error = TaillyValidation.friendlyMessage(for: error)
        }
    }

    private func delete(_ comment: ClipComment) async {
        workingCommentID = comment.id
        defer { workingCommentID = nil }
        do {
            if try await api.deleteClipComment(commentId: comment.id) {
                let removedIDs = Set([comment.id] + comments.filter { $0.parentCommentId == comment.id }.map(\.id))
                comments.removeAll { removedIDs.contains($0.id) }
                totalCount = max(0, totalCount - removedIDs.count)
                onCountChanged?(totalCount)
                error = nil
            }
        } catch {
            self.error = TaillyValidation.friendlyMessage(for: error)
        }
    }
}
