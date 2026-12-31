import SwiftUI
import UIKit

struct NebulaPanel<Content: View>: View {
    private let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        content
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                TaillyTheme.panelGradient,
                in: RoundedRectangle(cornerRadius: TaillyTheme.cornerRadius, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: TaillyTheme.cornerRadius, style: .continuous)
                    .stroke(TaillyTheme.accent.opacity(0.35), lineWidth: 1)
            )
            .shadow(color: TaillyTheme.accent.opacity(0.12), radius: 18, x: 0, y: 10)
    }
}

struct NeonField: View {
    let label: String
    @Binding var text: String
    var isSecure = false
    var keyboardType: UIKeyboardType = .default
    var contentType: UITextContentType? = nil
    var capitalization: TextInputAutocapitalization = .sentences
    var submitLabel: SubmitLabel = .done
    var onSubmit: (() -> Void)? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label)
                .font(.caption.weight(.semibold))
                .foregroundStyle(TaillyTheme.muted)
            Group {
                if isSecure {
                    SecureField("", text: $text)
                } else {
                    TextField("", text: $text)
                }
            }
            .textFieldStyle(.plain)
            .textInputAutocapitalization(capitalization)
            .keyboardType(keyboardType)
            .textContentType(contentType)
            .submitLabel(submitLabel)
            .autocorrectionDisabled()
            .onSubmit { onSubmit?() }
            .foregroundStyle(.white)
            .padding(.horizontal, 14)
            .frame(minHeight: 52)
            .background(
                TaillyTheme.input,
                in: RoundedRectangle(cornerRadius: 16, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(TaillyTheme.border, lineWidth: 1)
            )
        }
    }
}

struct TaillyPrimaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 16, weight: .semibold))
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, minHeight: 52)
            .padding(.horizontal, 18)
            .background(
                LinearGradient(
                    colors: isEnabled
                        ? [TaillyTheme.accent, TaillyTheme.accentSoft]
                        : [
                            TaillyTheme.accent.opacity(0.45),
                            TaillyTheme.accentSoft.opacity(0.45)
                        ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ),
                in: RoundedRectangle(cornerRadius: 16, style: .continuous)
            )
            .opacity(configuration.isPressed ? 0.82 : 1)
            .scaleEffect(configuration.isPressed ? 0.99 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

struct TaillySecondaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, minHeight: 48)
            .padding(.horizontal, 16)
            .background(
                TaillyTheme.card,
                in: RoundedRectangle(cornerRadius: 16, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(TaillyTheme.accent.opacity(0.45), lineWidth: 1)
            )
            .opacity(isEnabled ? (configuration.isPressed ? 0.8 : 1) : 0.45)
    }
}

struct TaillyPillButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.caption.weight(.bold))
            .foregroundStyle(.white)
            .padding(.horizontal, 14)
            .frame(minHeight: 34)
            .background(
                TaillyTheme.accent.opacity(0.18),
                in: Capsule()
            )
            .overlay(
                Capsule().stroke(TaillyTheme.accent.opacity(0.55), lineWidth: 1)
            )
            .opacity(isEnabled ? (configuration.isPressed ? 0.75 : 1) : 0.45)
    }
}

extension ButtonStyle where Self == TaillyPrimaryButtonStyle {
    static var taillyPrimary: TaillyPrimaryButtonStyle { .init() }
}

extension ButtonStyle where Self == TaillySecondaryButtonStyle {
    static var taillySecondary: TaillySecondaryButtonStyle { .init() }
}

extension ButtonStyle where Self == TaillyPillButtonStyle {
    static var taillyPill: TaillyPillButtonStyle { .init() }
}

struct TaillyAvatar: View {
    let url: String?
    let username: String
    var size: CGFloat = 40

    var body: some View {
        Group {
            if let url, !url.isEmpty, let imageURL = URL(string: url) {
                AsyncImage(url: imageURL, transaction: Transaction(animation: .easeInOut(duration: 0.18))) { phase in
                    switch phase {
                    case .success(let image):
                        image.resizable().scaledToFill()
                    default:
                        placeholder
                    }
                }
            } else {
                placeholder
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .overlay(Circle().stroke(TaillyTheme.accent.opacity(0.6), lineWidth: 1))
        .accessibilityLabel(Text("Аватар \(username)"))
    }

    private var placeholder: some View {
        Circle()
            .fill(TaillyTheme.card)
            .overlay(
                Text(String(username.prefix(1)).uppercased())
                    .font(.system(size: max(12, size * 0.38), weight: .bold))
                    .foregroundStyle(TaillyTheme.accent)
            )
    }
}

struct StoryRingAvatar: View {
    let url: String?
    let username: String
    let size: CGFloat
    let isUnseen: Bool
    var ringWidth: CGFloat = 3

    var body: some View {
        ZStack {
            if isUnseen {
                Circle()
                    .stroke(
                        LinearGradient(
                            colors: [TaillyTheme.accent, TaillyTheme.cyan],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: ringWidth
                    )
            } else {
                Circle()
                    .stroke(Color.white.opacity(0.22), lineWidth: ringWidth)
            }
            TaillyAvatar(
                url: url,
                username: username,
                size: max(1, size - (ringWidth * 2) - 4)
            )
        }
        .frame(width: size, height: size)
    }
}

struct TaillyRemoteImage: View {
    let url: String?
    var contentMode: ContentMode = .fill

    var body: some View {
        if let url, !url.isEmpty, let imageURL = URL(string: url) {
            AsyncImage(url: imageURL, transaction: Transaction(animation: .easeInOut(duration: 0.18))) { phase in
                switch phase {
                case .success(let image):
                    image.resizable().aspectRatio(contentMode: contentMode)
                case .failure:
                    placeholder
                case .empty:
                    placeholder.overlay(ProgressView().tint(TaillyTheme.accent))
                @unknown default:
                    placeholder
                }
            }
        } else {
            placeholder
        }
    }

    private var placeholder: some View {
        Rectangle().fill(TaillyTheme.card)
    }
}

struct SquareImage: View {
    let url: String?
    var contentMode: ContentMode = .fill

    var body: some View {
        Color.clear
            .aspectRatio(1, contentMode: .fit)
            .overlay(
                TaillyRemoteImage(url: url, contentMode: contentMode)
            )
            .clipped()
    }
}

struct TaillyLoader: View {
    var body: some View {
        ProgressView()
            .progressViewStyle(.circular)
            .tint(TaillyTheme.accent)
            .controlSize(.large)
    }
}

struct TaillySectionTitle: View {
    let title: String

    var body: some View {
        Text(title)
            .font(.headline.weight(.bold))
            .foregroundStyle(.white)
    }
}

struct TaillyErrorBanner: View {
    let message: String

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(TaillyTheme.danger)
            Text(message)
                .font(.footnote)
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(12)
        .background(TaillyTheme.danger.opacity(0.12), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(TaillyTheme.danger.opacity(0.35), lineWidth: 1)
        )
    }
}

struct ModerationBanner: View {
    let status: String
    let reason: String

    var body: some View {
        if !status.isEmpty, status.uppercased() != "APPROVED" {
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(tint)
                if !reason.isEmpty {
                    Text(reason)
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.85))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(background, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
    }

    private var normalized: String { status.uppercased() }

    private var isPending: Bool {
        ["NEEDS_REVIEW", "PENDING", "PENDING_REVIEW"].contains(normalized)
    }

    private var title: String {
        if isPending { return "На модерации" }
        if normalized == "REJECTED" { return "Отклонено" }
        return status
    }

    private var background: Color {
        isPending ? Color(hex: 0x3A2A10) : Color(hex: 0x3A1717)
    }

    private var tint: Color {
        isPending ? Color(hex: 0xFFC857) : Color(hex: 0xFF6B6B)
    }
}

struct TaillyEmptyState: View {
    let title: String
    let systemImage: String
    let description: String

    var body: some View {
        ContentUnavailableView(
            title,
            systemImage: systemImage,
            description: Text(description)
        )
        .foregroundStyle(TaillyTheme.muted)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 32)
    }
}

struct FollowButton: View {
    let userId: Int
    let currentUserId: Int?
    let height: CGFloat
    let onChanged: ((Bool) -> Void)?
    @Environment(\.graphQLClient) private var api
    @State private var isFollowing: Bool?
    @State private var isWorking = false
    @State private var error: String?

    init(
        userId: Int,
        currentUserId: Int?,
        height: CGFloat = 40,
        onChanged: ((Bool) -> Void)? = nil
    ) {
        self.userId = userId
        self.currentUserId = currentUserId
        self.height = height
        self.onChanged = onChanged
    }

    var body: some View {
        if currentUserId != userId {
            Button {
                Task { await toggle() }
            } label: {
                if isWorking {
                    ProgressView()
                        .tint(.white)
                        .scaleEffect(0.8)
                        .frame(maxWidth: .infinity, minHeight: height)
                } else {
                    Text(isFollowing == true ? "Подписки" : "Подписаться")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .frame(minHeight: height)
                }
            }
            .buttonStyle(.plain)
            .background {
                if isFollowing == true {
                    Capsule().fill(TaillyTheme.card)
                } else {
                    Capsule().fill(TaillyTheme.accentGradient)
                }
            }
            .overlay(
                Capsule().stroke(TaillyTheme.accent.opacity(0.55), lineWidth: 1)
            )
            .disabled(isWorking || isFollowing == nil)
            .accessibilityLabel(isFollowing == true ? "Подписки" : "Подписаться")
            .task(id: userId) {
                isFollowing = nil
                await load()
            }
            .alert("Не удалось изменить подписку", isPresented: Binding(
                get: { error != nil },
                set: { if !$0 { error = nil } }
            )) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(error ?? "")
            }
        }
    }

    private func load() async {
        do {
            isFollowing = try await api.isFollowing(userId: userId)
        } catch {
            self.error = TaillyValidation.friendlyMessage(for: error)
        }
    }

    private func toggle() async {
        guard let wasFollowing = isFollowing else { return }
        isWorking = true
        defer { isWorking = false }
        do {
            let success: Bool
            let message: String
            if wasFollowing {
                let result = try await api.unfollow(userId: userId)
                success = result.success
                message = result.message
            } else {
                let result = try await api.follow(userId: userId)
                success = result.success
                message = result.message
            }
            if success {
                isFollowing = !wasFollowing
                onChanged?(!wasFollowing)
            } else if !message.isEmpty {
                error = message
            }
        } catch {
            self.error = TaillyValidation.friendlyMessage(for: error)
        }
    }
}
