import SwiftUI

struct ProfileHeaderView: View {
    let username: String
    let avatar: String
    let postsCount: Int
    let followersCount: Int
    let followingCount: Int
    let stories: [Story]
    let isOwn: Bool
    let showsSettings: Bool
    let isPushed: Bool
    let onBack: (() -> Void)?
    let onOpenStories: (() -> Void)?
    let onOpenFollowers: () -> Void
    let onOpenFollowing: () -> Void
    let onSettings: (() -> Void)?
    let onLogout: (() -> Void)?

    var body: some View {
        VStack(spacing: 0) {
            ZStack(alignment: .top) {
                TaillyTheme.profileBannerGradient
                HStack {
                    if isPushed, let onBack {
                        Button(action: onBack) {
                            Image(systemName: "chevron.left")
                                .font(.system(size: 20, weight: .semibold))
                                .foregroundStyle(.white)
                                .frame(width: 44, height: 44)
                        }
                        .accessibilityLabel("Назад")
                    } else {
                        Color.clear.frame(width: 44, height: 44)
                    }
                    Spacer()
                    if isOwn, showsSettings || onLogout != nil {
                        Menu {
                            if showsSettings, let onSettings {
                                Button("Настройки") { onSettings() }
                            }
                            if let onLogout {
                                Button("Выйти", role: .destructive) { onLogout() }
                            }
                        } label: {
                            Image(systemName: "ellipsis")
                                .font(.system(size: 20, weight: .semibold))
                                .foregroundStyle(.white)
                                .frame(width: 44, height: 44)
                        }
                        .accessibilityLabel("Меню профиля")
                    } else {
                        Color.clear.frame(width: 44, height: 44)
                    }
                }
                .padding(.horizontal, 8)
                .padding(.top, 4)
            }
            .frame(height: 180)

            VStack(spacing: 8) {
                Group {
                    if stories.isEmpty {
                        TaillyAvatar(url: avatar, username: username, size: 104)
                    } else {
                        StoryRingAvatar(
                            url: avatar,
                            username: username,
                            size: 104,
                            isUnseen: stories.contains { !$0.viewerState.isSeen },
                            ringWidth: 4
                        )
                    }
                }
                .contentShape(Circle())
                .onTapGesture {
                    if !stories.isEmpty {
                        onOpenStories?()
                    }
                }
                .accessibilityLabel(stories.isEmpty ? "Аватар" : "Открыть истории")
                .offset(y: -52)
                .padding(.bottom, -52)

                Text(username.uppercased())
                    .font(.title2.weight(.bold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                Text("ПРОФИЛЬ")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(TaillyTheme.muted)

                NebulaPanel {
                    HStack(spacing: 0) {
                        ProfileStat(
                            value: postsCount,
                            label: "публикаций"
                        )
                        .frame(maxWidth: .infinity)

                        Rectangle()
                            .fill(TaillyTheme.border)
                            .frame(width: 1, height: 38)

                        Button(action: onOpenFollowers) {
                            ProfileStat(
                                value: followersCount,
                                label: "подписчиков"
                            )
                            .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Подписчики: \(followersCount)")

                        Rectangle()
                            .fill(TaillyTheme.border)
                            .frame(width: 1, height: 38)

                        Button(action: onOpenFollowing) {
                            ProfileStat(
                                value: followingCount,
                                label: "подписок"
                            )
                            .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Подписки: \(followingCount)")
                    }
                }
                .padding(.top, 8)
            }
            .padding(.horizontal, 14)
            .padding(.bottom, 8)
        }
    }
}

private struct ProfileStat: View {
    let value: Int
    let label: String

    var body: some View {
        VStack(spacing: 4) {
            Text("\(value)")
                .font(.title3.weight(.bold))
                .foregroundStyle(.white)
            Text(label)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(TaillyTheme.muted)
        }
        .padding(.vertical, 4)
    }
}

struct ProfileMediaTabs: View {
    @Binding var selected: ProfileMediaTab

    var body: some View {
        HStack(spacing: 8) {
            ForEach(ProfileMediaTab.allCases) { tab in
                Button {
                    selected = tab
                } label: {
                    Text(tab.title)
                        .font(.system(
                            size: 12,
                            weight: selected == tab ? .bold : .medium
                        ))
                        .foregroundStyle(selected == tab ? TaillyTheme.accent : TaillyTheme.muted)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .contentShape(Rectangle())
                        .background(
                            selected == tab
                                ? TaillyTheme.accent.opacity(0.14)
                                : Color.clear,
                            in: RoundedRectangle(cornerRadius: 14, style: .continuous)
                        )
                }
                .frame(maxWidth: .infinity, minHeight: 44)
                .contentShape(Rectangle())
                .buttonStyle(.plain)
                .accessibilityValue(selected == tab ? "Выбрано" : "")
                .accessibilityAddTraits(selected == tab ? [.isSelected] : [])
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity)
    }
}

struct ProfilePostsGrid: View {
    let posts: [Post]
    let onOpen: (Post) -> Void

    var body: some View {
        LazyVGrid(
            columns: Array(repeating: GridItem(.flexible(), spacing: 2), count: 3),
            spacing: 2
        ) {
            ForEach(posts) { post in
                Button {
                    onOpen(post)
                } label: {
                    SquareImage(url: post.content)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Открыть публикацию")
            }
        }
    }
}

struct ProfileClipsGrid: View {
    let clips: [Clip]
    let onOpen: (Clip) -> Void

    var body: some View {
        LazyVGrid(
            columns: Array(repeating: GridItem(.flexible(), spacing: 2), count: 3),
            spacing: 2
        ) {
            ForEach(clips) { clip in
                Button {
                    onOpen(clip)
                } label: {
                    ZStack {
                        SquareImage(url: clip.thumbnailUrl ?? clip.videoUrl)
                        VStack {
                            HStack {
                                Spacer()
                                HStack(spacing: 3) {
                                    Image(systemName: "play.fill")
                                    Text("Клип")
                                }
                                .font(.system(size: 9, weight: .bold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 6)
                                .frame(height: 22)
                                .background(Color.black.opacity(0.62), in: Capsule())
                                .padding(6)
                            }
                            Spacer()
                            HStack {
                                Label("\(clip.likesCount)", systemImage: "heart.fill")
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 7)
                                    .frame(height: 22)
                                    .background(Color.black.opacity(0.58), in: Capsule())
                                    .padding(6)
                                Spacer()
                            }
                        }
                    }
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Открыть клип")
            }
        }
    }
}

struct ProfileHighlightsGrid: View {
    let highlights: [Highlight]
    let isOwn: Bool
    let onOpen: (Highlight) -> Void
    let onCreate: (() -> Void)?
    let onAdd: ((Highlight) -> Void)?

    var body: some View {
        LazyVGrid(
            columns: Array(repeating: GridItem(.flexible(), spacing: 2), count: 3),
            spacing: 2
        ) {
            if isOwn, let onCreate {
                Button(action: onCreate) {
                    VStack(spacing: 6) {
                        Image(systemName: "plus")
                            .font(.system(size: 22, weight: .semibold))
                            .foregroundStyle(TaillyTheme.accent)
                        Text("Создать")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(TaillyTheme.accent)
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: 130)
                    .background(TaillyTheme.card)
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .stroke(TaillyTheme.accent.opacity(0.55), lineWidth: 1)
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Создать подборку")
            }

            ForEach(highlights) { highlight in
                ZStack(alignment: .topTrailing) {
                    Button {
                        onOpen(highlight)
                    } label: {
                        ZStack(alignment: .bottomLeading) {
                            TaillyRemoteImage(url: highlight.coverUrl)
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                                .clipped()
                            LinearGradient(
                                colors: [.clear, .black.opacity(0.8)],
                                startPoint: .center,
                                endPoint: .bottom
                            )
                            Text(highlight.title)
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.white)
                                .lineLimit(2)
                                .padding(8)
                        }
                        .frame(height: 130)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Открыть подборку \(highlight.title)")

                    if isOwn, let onAdd {
                        Button {
                            onAdd(highlight)
                        } label: {
                            Image(systemName: "plus")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundStyle(.white)
                                .frame(width: 28, height: 28)
                                .background(Circle().fill(Color.black.opacity(0.58)))
                        }
                        .padding(6)
                        .accessibilityLabel("Добавить истории в подборку")
                    }
                }
                .frame(height: 130)
                .background(TaillyTheme.card)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            }
        }
    }
}
