import SwiftUI

struct ChatView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.graphQLClient) private var api

    let route: ChatRoute
    let currentUserId: Int

    @State private var messages: [Message] = []
    @State private var draft = ""
    @State private var showBlobmoji = false
    @State private var peer: User?
    @State private var loadingHistory = true
    @State private var sending = false
    @State private var historyError: String?
    @State private var sendError: String?
    @State private var streamStatus = ""
    @FocusState private var composerFocused: Bool

    init(route: ChatRoute, currentUserId: Int) {
        self.route = route
        self.currentUserId = currentUserId
        _peer = State(initialValue: route.participant)
    }

    var body: some View {
        TaillyScreen {
            VStack(spacing: 0) {
                header
                messageArea
                composer
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .navigationBarBackButtonHidden(true)
        .task(id: route.chatId) {
            async let stream: Void = startStream()
            await loadHistory()
            await stream
        }
        .onDisappear {
            composerFocused = false
        }
    }

    private var header: some View {
        HStack(spacing: 10) {
            Button {
                dismiss()
            } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 44, height: 44)
            }
            .accessibilityLabel("Назад")

            TaillyAvatar(
                url: peer?.avatar,
                username: peer?.username ?? "Пользователь",
                size: 40
            )
            Text(peer?.username ?? "Чат")
                .font(.title3.weight(.bold))
                .lineLimit(1)
            Spacer()
        }
        .padding(.horizontal, 8)
        .padding(.top, 4)
        .padding(.bottom, 8)
    }

    private var messageArea: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 4) {
                    if let historyError {
                        TaillyErrorBanner(message: historyError)
                            .padding(.horizontal, 12)
                            .padding(.bottom, 8)
                    }
                    if loadingHistory && messages.isEmpty {
                        TaillyLoader()
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 40)
                    } else if messages.isEmpty {
                        Text("Начните диалог")
                            .font(.footnote)
                            .foregroundStyle(TaillyTheme.muted)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 40)
                    }
                    ForEach(messages) { message in
                        MessageBubble(
                            message: message,
                            isOwn: message.senderId == currentUserId
                        )
                        .id(message.id)
                    }
                }
                .padding(.vertical, 6)
            }
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: messages.count) { _, _ in
                scrollToBottom(proxy)
            }
            .onChange(of: messages.last?.id) { _, _ in
                scrollToBottom(proxy)
            }
        }
    }

    private var composer: some View {
        VStack(spacing: 6) {
            if let sendError {
                Text(sendError)
                    .font(.caption)
                    .foregroundStyle(TaillyTheme.danger)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            if !streamStatus.isEmpty {
                Text(streamStatus)
                    .font(.caption2)
                    .foregroundStyle(TaillyTheme.muted)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            if showBlobmoji {
                BlobmojiPickerInline(text: $draft)
            }
            HStack(alignment: .bottom, spacing: 8) {
                BlobmojiPickerToggle(isExpanded: showBlobmoji) {
                    showBlobmoji.toggle()
                }
                TextField("Сообщение", text: $draft, axis: .vertical)
                    .lineLimit(1...5)
                    .textFieldStyle(.plain)
                    .focused($composerFocused)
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
                .disabled(sending || draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .accessibilityLabel("Отправить сообщение")
            }
        }
        .padding(.horizontal, 12)
        .padding(.top, 8)
        .padding(.bottom, 8)
        .background(TaillyTheme.background.opacity(0.96))
    }

    private func loadHistory() async {
        loadingHistory = true
        defer { loadingHistory = false }
        if peer == nil {
            if let existing = try? await api.chats(userId: currentUserId),
               let chat = existing.first(where: { $0.id == route.chatId }) {
                peer = chat.participant
            }
        }
        do {
            let loaded = try await api.chatMessages(chatId: route.chatId, limit: 100, offset: 0)
            for message in loaded {
                upsert(message)
            }
            messages.sort { $0.createdAt < $1.createdAt }
            historyError = nil
        } catch {
            historyError = TaillyValidation.friendlyMessage(for: error)
        }
    }

    private func startStream() async {
        await TaillyMessageStream.listen(
            api: api,
            userId: currentUserId,
            onMessage: { message in
                guard message.chatId == route.chatId else { return }
                streamStatus = ""
                upsert(message)
                if message.senderId != currentUserId {
                    Task {
                        try? await api.markMessageDelivered(message.id)
                        try? await api.markMessageRead(message.id)
                    }
                }
            },
            onError: { status in
                streamStatus = status
            }
        )
    }

    private func upsert(_ message: Message) {
        if let index = messages.firstIndex(where: { $0.id == message.id }) {
            messages[index] = message
        } else {
            messages.append(message)
        }
    }

    private func send() async {
        let content = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !content.isEmpty, !sending else { return }
        sending = true
        defer { sending = false }
        do {
            let sent = try await api.sendMessage(chatId: route.chatId, content: content)
            upsert(sent)
            messages.sort { $0.createdAt < $1.createdAt }
            draft = ""
            sendError = nil
            composerFocused = false
        } catch {
            sendError = TaillyValidation.friendlyMessage(for: error)
        }
    }

    private func scrollToBottom(_ proxy: ScrollViewProxy) {
        guard let lastID = messages.last?.id else { return }
        DispatchQueue.main.async {
            withAnimation(.easeOut(duration: 0.18)) {
                proxy.scrollTo(lastID, anchor: .bottom)
            }
        }
    }
}

private struct MessageBubble: View {
    let message: Message
    let isOwn: Bool

    var body: some View {
        HStack {
            if isOwn { Spacer(minLength: 54) }
            VStack(alignment: isOwn ? .trailing : .leading, spacing: 4) {
                BlobmojiText(text: message.content)
                    .font(.body)
                    .foregroundStyle(.white)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 3) {
                    Text(TaillyDateFormat.compact(message.createdAt))
                        .font(.caption2)
                        .foregroundStyle(.white.opacity(0.7))
                    if isOwn {
                        Text(statusMark)
                            .font(.caption2)
                            .foregroundStyle(.white.opacity(0.8))
                    }
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(
                bubbleShape.fill(isOwn ? TaillyTheme.accent : TaillyTheme.cardSoft)
            )
            if !isOwn { Spacer(minLength: 54) }
        }
        .padding(.horizontal, 12)
    }

    private var bubbleShape: UnevenRoundedRectangle {
        UnevenRoundedRectangle(
            topLeadingRadius: 18,
            bottomLeadingRadius: isOwn ? 18 : 4,
            bottomTrailingRadius: isOwn ? 4 : 18,
            topTrailingRadius: 18,
            style: .continuous
        )
    }

    private var statusMark: String {
        switch message.status.uppercased() {
        case "READ": return "✓✓"
        case "DELIVERED": return "✓"
        default: return ""
        }
    }
}
