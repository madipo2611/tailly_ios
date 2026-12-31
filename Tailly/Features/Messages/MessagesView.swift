import SwiftUI

struct MessagesView: View {
    @Environment(\.graphQLClient) private var api
    @EnvironmentObject private var router: AppRouter

    let currentUserId: Int

    @State private var chats: [Chat] = []
    @State private var searchText = ""
    @State private var loading = true
    @State private var error: String?

    var body: some View {
        TaillyScreen {
            VStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Сообщения")
                        .font(.system(size: 28, weight: .bold))
                    searchField
                }
                .padding(.horizontal, 14)
                .padding(.top, 10)
                .padding(.bottom, 8)

                content
            }
        }
        .task {
            await load()
            await poll()
        }
        .onChange(of: router.path.count) { _, count in
            if count == 0 {
                Task { await load() }
            }
        }
    }

    private var searchField: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Поиск собеседника")
                .font(.caption.weight(.semibold))
                .foregroundStyle(TaillyTheme.muted)
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(TaillyTheme.muted)
                TextField("", text: $searchText)
                    .textFieldStyle(.plain)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .foregroundStyle(.white)
                if !searchText.isEmpty {
                    Button {
                        searchText = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(TaillyTheme.muted)
                    }
                    .accessibilityLabel("Очистить поиск")
                }
            }
            .padding(.horizontal, 14)
            .frame(height: 48)
            .background(TaillyTheme.input, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(TaillyTheme.border, lineWidth: 1)
            )
        }
    }

    @ViewBuilder
    private var content: some View {
        if loading && chats.isEmpty {
            TaillyLoader().frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let error, chats.isEmpty {
            VStack(spacing: 12) {
                TaillyErrorBanner(message: error)
                Button("Повторить") { Task { await load() } }
                    .buttonStyle(.taillySecondary)
            }
            .padding(24)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if filteredChats.isEmpty {
            Text(searchText.isEmpty ? "Диалогов пока нет" : "Ничего не найдено")
                .font(.subheadline)
                .foregroundStyle(TaillyTheme.muted)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollView {
                LazyVStack(spacing: 10) {
                    if let error {
                        TaillyErrorBanner(message: error)
                            .padding(.bottom, 4)
                    }
                    ForEach(filteredChats) { chat in
                        Button {
                            router.openChat(
                                ChatRoute(chatId: chat.id, participant: chat.participant)
                            )
                        } label: {
                            ChatRow(chat: chat)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.bottom, 20)
            }
            .scrollDismissesKeyboard(.interactively)
        }
    }

    private var filteredChats: [Chat] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !query.isEmpty else { return chats }
        return chats.filter {
            ($0.participant?.username ?? "Пользователь").lowercased().contains(query)
        }
    }

    private func load() async {
        loading = true
        defer { loading = false }
        do {
            chats = try await api.chats(userId: currentUserId)
            error = nil
        } catch {
            self.error = TaillyValidation.friendlyMessage(for: error)
        }
    }

    private func poll() async {
        while !Task.isCancelled {
            try? await Task.sleep(nanoseconds: 6_000_000_000)
            guard !Task.isCancelled else { return }
            do {
                chats = try await api.chats(userId: currentUserId)
                error = nil
            } catch {
                if chats.isEmpty {
                    self.error = TaillyValidation.friendlyMessage(for: error)
                }
            }
        }
    }
}

private struct ChatRow: View {
    let chat: Chat

    var body: some View {
        let unread = chat.unreadCount > 0
        HStack(spacing: 12) {
            TaillyAvatar(
                url: chat.participant?.avatar,
                username: chat.participant?.username ?? "Пользователь",
                size: 54
            )
            VStack(alignment: .leading, spacing: 4) {
                Text(chat.participant?.username ?? "Пользователь")
                    .font(.subheadline.weight(unread ? .bold : .semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                BlobmojiText(text: chat.lastMessage?.content ?? "Нет сообщений")
                    .font(.footnote)
                    .foregroundStyle(unread ? Color.white.opacity(0.9) : TaillyTheme.muted)
                    .lineLimit(1)
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 6) {
                Text(chat.lastMessageAt.map(TaillyDateFormat.compact) ?? "")
                    .font(.caption2)
                    .foregroundStyle(unread ? TaillyTheme.accent : TaillyTheme.muted)
                if unread {
                    Text(chat.unreadCount > 99 ? "99+" : "\(chat.unreadCount)")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 7)
                        .frame(minHeight: 20)
                        .background(TaillyTheme.accent, in: Capsule())
                }
            }
        }
        .padding(14)
        .background(
            unread ? TaillyTheme.accent.opacity(0.12) : Color.white.opacity(0.05),
            in: RoundedRectangle(cornerRadius: 22, style: .continuous)
        )
        .contentShape(Rectangle())
    }
}
