import AVFoundation
import PhotosUI
import SwiftUI
import UIKit

struct CreateContentFlow: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.graphQLClient) private var api

    let onCreated: (CreateMode) -> Void

    @State private var mode: CreateMode
    @State private var pickerItem: PhotosPickerItem?
    @State private var imageData: Data?
    @State private var imagePreview: UIImage?
    @State private var imageMimeType = "image/jpeg"
    @State private var videoURL: URL?
    @State private var videoMimeType = "video/quicktime"
    @State private var caption = ""
    @State private var loadingMedia = false
    @State private var uploading = false
    @State private var error: String?
    @State private var showCamera = false
    @State private var moderationMessage: String?
    @FocusState private var captionFocused: Bool

    init(initialMode: CreateMode, onCreated: @escaping (CreateMode) -> Void) {
        self.onCreated = onCreated
        _mode = State(initialValue: initialMode)
    }

    private var hasMedia: Bool {
        imageData != nil || videoURL != nil
    }

    private var pickerFilter: PHPickerFilter {
        switch mode {
        case .post: return .images
        case .clip: return .videos
        case .story: return .any(of: [.images, .videos])
        }
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            VStack(spacing: 0) {
                header
                if hasMedia {
                    previewContent
                } else {
                    composeContent
                }
            }
            .padding(.top, TaillyWindowMetrics.safeAreaInsets.top)
            .padding(.bottom, TaillyWindowMetrics.safeAreaInsets.bottom)
            if loadingMedia {
                blockingOverlay("Подготовка…")
            }
            if uploading {
                blockingOverlay("Публикация…")
            }
        }
        .preferredColorScheme(.dark)
        .fullScreenCover(isPresented: $showCamera) {
            CameraCaptureView(
                mode: $mode,
                onImage: { image in
                    showCamera = false
                    handleCameraImage(image)
                },
                onVideo: { url in
                    showCamera = false
                    handleCameraVideo(url)
                },
                onCancel: {
                    showCamera = false
                }
            )
            .ignoresSafeArea()
        }
        .onChange(of: pickerItem) { _, item in
            guard let item else { return }
            Task { await loadPickerItem(item) }
        }
        .onChange(of: mode) { _, _ in
            clearMedia()
        }
        .onDisappear {
            clearVideo()
        }
        .alert(
            "Публикация клипа",
            isPresented: Binding(
                get: { moderationMessage != nil },
                set: { if !$0 { moderationMessage = nil } }
            )
        ) {
            Button("Готово") {
                moderationMessage = nil
                onCreated(mode)
            }
        } message: {
            Text(moderationMessage ?? "")
        }
    }

    private var header: some View {
        HStack {
            if hasMedia {
                Button {
                    backToCompose()
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 44, height: 44)
                }
                .disabled(uploading)
                .accessibilityLabel("Назад")
            } else {
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 44, height: 44)
                }
                .disabled(uploading)
                .accessibilityLabel("Закрыть")
            }
            Spacer()
            Text(hasMedia ? "Новая публикация" : "Создать")
                .font(.headline.weight(.bold))
                .foregroundStyle(.white)
            Spacer()
            if hasMedia {
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 44, height: 44)
                }
                .disabled(uploading)
                .accessibilityLabel("Закрыть")
            } else {
                Color.clear.frame(width: 44, height: 44)
            }
        }
        .padding(.horizontal, 8)
        .padding(.top, 4)
        .padding(.bottom, 8)
    }

    private var composeContent: some View {
        VStack(spacing: 18) {
            modeChips
            Spacer()
            VStack(spacing: 12) {
                Image(systemName: composeIcon)
                    .font(.system(size: 56, weight: .semibold))
                    .foregroundStyle(TaillyTheme.accent)
                Text(composeTitle)
                    .font(.title3.weight(.bold))
                    .foregroundStyle(.white)
                Text(composeSubtitle)
                    .font(.footnote)
                    .foregroundStyle(TaillyTheme.muted)
                    .multilineTextAlignment(.center)
            }
            .padding(.horizontal, 24)
            Spacer()
            VStack(spacing: 10) {
                Button {
                    openCamera()
                } label: {
                    Label("Открыть камеру", systemImage: "camera.fill")
                }
                .buttonStyle(.taillyPrimary)
                .disabled(loadingMedia || uploading)

                PhotosPicker(
                    selection: $pickerItem,
                    matching: pickerFilter,
                    photoLibrary: .shared()
                ) {
                    HStack(spacing: 8) {
                        Image(systemName: "photo.on.rectangle")
                        Text("Выбрать из галереи")
                    }
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .background(TaillyTheme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .stroke(TaillyTheme.accent.opacity(0.45), lineWidth: 1)
                    )
                }
                .disabled(loadingMedia || uploading)
            }
            if let error {
                TaillyErrorBanner(message: error)
            }
        }
        .padding(.horizontal, 14)
        .padding(.bottom, 14)
    }

    private var modeChips: some View {
        HStack(spacing: 8) {
            ForEach([CreateMode.story, .post, .clip]) { item in
                Button {
                    mode = item
                } label: {
                    Text(item.title)
                        .font(.caption.weight(mode == item ? .bold : .medium))
                        .foregroundStyle(mode == item ? .white : TaillyTheme.muted)
                        .padding(.horizontal, 14)
                        .frame(minHeight: 34)
                        .background(
                            mode == item
                                ? TaillyTheme.accent.opacity(0.24)
                                : Color.white.opacity(0.06),
                            in: Capsule()
                        )
                }
                .buttonStyle(.plain)
                .accessibilityValue(mode == item ? "Выбрано" : "")
            }
            Spacer()
        }
    }

    private var previewContent: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                previewMedia
                NeonField(
                    label: mode == .post ? "Подпись к посту" : "Подпись",
                    text: $caption,
                    capitalization: .sentences,
                    submitLabel: .done
                )
                .focused($captionFocused)
                if let error {
                    TaillyErrorBanner(message: error)
                }
                Button {
                    Task { await publish() }
                } label: {
                    if uploading {
                        HStack(spacing: 10) {
                            ProgressView().tint(.white)
                            Text("Публикация…")
                        }
                    } else {
                        Text(publishActionTitle)
                    }
                }
                .buttonStyle(.taillyPrimary)
                .disabled(uploading || loadingMedia)
            }
            .padding(14)
            .padding(.bottom, 24)
        }
        .scrollDismissesKeyboard(.interactively)
    }

    @ViewBuilder
    private var previewMedia: some View {
        ZStack {
            Color.black
            if let imagePreview {
                Image(uiImage: imagePreview)
                    .resizable()
                    .scaledToFill()
            } else if let videoURL {
                CreateVideoPreview(url: videoURL)
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: mode == .post ? 320 : 430)
        .clipped()
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private var composeIcon: String {
        switch mode {
        case .post: return "photo"
        case .clip: return "video.fill"
        case .story: return "sparkles"
        }
    }

    private var composeTitle: String {
        switch mode {
        case .post: return "Фото для поста"
        case .clip: return "Видео для клипа"
        case .story: return "Фото или видео для истории"
        }
    }

    private var composeSubtitle: String {
        switch mode {
        case .post: return "Снимите фото или выберите его из галереи."
        case .clip: return "Снимите видео до 30 секунд или выберите ролик из галереи."
        case .story: return "Снимите фото или видео либо выберите готовое из галереи."
        }
    }

    private var publishActionTitle: String {
        switch mode {
        case .post: return "Опубликовать пост"
        case .clip: return "Опубликовать клип"
        case .story: return "Опубликовать историю"
        }
    }

    private func blockingOverlay(_ title: String) -> some View {
        ZStack {
            Color.black.opacity(0.68).ignoresSafeArea()
            VStack(spacing: 10) {
                ProgressView().tint(.white).controlSize(.large)
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
            }
            .padding(24)
            .background(TaillyTheme.card.opacity(0.95), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .contentShape(Rectangle())
    }

    private func openCamera() {
        guard AVCaptureDevice.default(for: .video) != nil else {
            error = "Камера недоступна на этом устройстве. Выберите файл из галереи."
            return
        }
        error = nil
        showCamera = true
    }

    private func backToCompose() {
        caption = ""
        error = nil
        clearMedia()
    }

    private func clearMedia() {
        clearVideo()
        imageData = nil
        imagePreview = nil
        pickerItem = nil
        error = nil
    }

    private func clearVideo() {
        if let videoURL {
            TaillyMedia.removeTemporaryFile(at: videoURL)
        }
        videoURL = nil
    }

    private func handleCameraImage(_ image: UIImage) {
        loadingMedia = true
        Task { @MainActor in
            let data = await Task.detached(priority: .userInitiated) {
                try? TaillyMedia.jpegData(from: image)
            }.value
            loadingMedia = false
            guard let data else {
                error = "Не удалось подготовить фото."
                return
            }
            imageData = data
            imagePreview = UIImage(data: data) ?? image
            imageMimeType = "image/jpeg"
            clearVideo()
            error = nil
        }
    }

    private func handleCameraVideo(_ url: URL) {
        loadingMedia = true
        Task { @MainActor in
            let prepared: (url: URL, mimeType: String)? = await Task.detached(priority: .userInitiated) {
                do {
                    let extensionName = url.pathExtension.isEmpty ? "mov" : url.pathExtension
                    let destination = FileManager.default.temporaryDirectory
                        .appendingPathComponent("create-\(UUID().uuidString).\(extensionName)")
                    try? FileManager.default.removeItem(at: destination)
                    try FileManager.default.copyItem(at: url, to: destination)
                    TaillyMedia.protectTemporaryFile(at: destination)
                    TaillyMedia.removeTemporaryFile(at: url)
                    guard let mimeType = TaillyMedia.videoMimeType(for: destination) else {
                        TaillyMedia.removeTemporaryFile(at: destination)
                        return nil
                    }
                    return (url: destination, mimeType: mimeType)
                } catch {
                    TaillyMedia.removeTemporaryFile(at: url)
                    return nil
                }
            }.value
            loadingMedia = false
            guard let prepared else {
                error = "Не удалось подготовить видео. Выберите другой файл."
                return
            }
            clearVideo()
            videoURL = prepared.url
            videoMimeType = prepared.mimeType
            imageData = nil
            imagePreview = nil
            error = nil
        }
    }

    private func handleImageData(_ data: Data) {
        do {
            let jpeg = try TaillyMedia.jpegData(from: data)
            imageData = jpeg
            imagePreview = UIImage(data: jpeg)
            imageMimeType = "image/jpeg"
            clearVideo()
            error = nil
        } catch {
            self.error = TaillyValidation.friendlyMessage(for: error)
        }
    }

    private func handleVideo(_ url: URL, removeSource: Bool = false) {
        do {
            let extensionName = url.pathExtension.isEmpty ? "mov" : url.pathExtension
            let destination = FileManager.default.temporaryDirectory
                .appendingPathComponent("create-\(UUID().uuidString).\(extensionName)")
            try? FileManager.default.removeItem(at: destination)
            try FileManager.default.copyItem(at: url, to: destination)
            TaillyMedia.protectTemporaryFile(at: destination)
            if removeSource {
                TaillyMedia.removeTemporaryFile(at: url)
            }
            clearVideo()
            guard let mimeType = TaillyMedia.videoMimeType(for: destination) else {
                TaillyMedia.removeTemporaryFile(at: destination)
                throw GraphQLError(message: "Поддерживаются только видео MP4 и MOV.")
            }
            videoURL = destination
            videoMimeType = mimeType
            imageData = nil
            imagePreview = nil
            error = nil
        } catch {
            self.error = "Не удалось подготовить видео. Выберите другой файл."
        }
    }

    private func loadPickerItem(_ item: PhotosPickerItem) async {
        loadingMedia = true
        defer {
            loadingMedia = false
            pickerItem = nil
        }
        do {
            if mode == .post {
                guard let data = try await item.loadTransferable(type: Data.self) else {
                    throw GraphQLError(message: "Не удалось прочитать выбранное фото.")
                }
                handleImageData(data)
            } else if let video = try? await item.loadTransferable(type: VideoTransferable.self) {
                handleVideo(video.url, removeSource: true)
            } else if mode == .story,
                      let data = try? await item.loadTransferable(type: Data.self) {
                handleImageData(data)
            } else {
                throw GraphQLError(
                    message: mode == .clip
                        ? "Для клипа выберите видео."
                        : "Не удалось прочитать выбранный файл."
                )
            }
        } catch {
            self.error = TaillyValidation.friendlyMessage(for: error)
        }
    }

    private func publish() async {
        guard !uploading else { return }
        uploading = true
        defer { uploading = false }
        captionFocused = false
        let trimmedCaption = caption.trimmingCharacters(in: .whitespacesAndNewlines)
        do {
            switch mode {
            case .post:
                guard let imageData else {
                    throw GraphQLError(message: "Сначала выберите фото.")
                }
                _ = try await api.createPost(
                    title: trimmedCaption,
                    imageData: imageData,
                    mimeType: imageMimeType
                )
            case .clip:
                guard let videoURL else {
                    throw GraphQLError(message: "Сначала выберите видео.")
                }
                let clip = try await api.createClip(
                    title: trimmedCaption.isEmpty ? nil : trimmedCaption,
                    videoURL: videoURL,
                    mimeType: videoMimeType
                )
                if !clip.moderationStatus.isEmpty,
                   clip.moderationStatus.uppercased() != "APPROVED" {
                    moderationMessage = clip.moderationStatus.uppercased() == "REJECTED"
                        ? "Клип отклонён модерацией."
                        : "Клип отправлен на модерацию."
                    return
                }
            case .story:
                if let videoURL {
                    _ = try await api.createStory(
                        caption: trimmedCaption.isEmpty ? nil : trimmedCaption,
                        videoURL: videoURL,
                        mimeType: videoMimeType
                    )
                } else if let imageData {
                    _ = try await api.createStory(
                        caption: trimmedCaption.isEmpty ? nil : trimmedCaption,
                        imageData: imageData,
                        mimeType: imageMimeType
                    )
                } else {
                    throw GraphQLError(message: "Сначала выберите фото или видео.")
                }
            }
            error = nil
            onCreated(mode)
        } catch {
            let message = error.localizedDescription
            self.error = message.contains("VIDEO_MODERATION_REJECTED")
                ? "Видео не прошло модерацию. Попробуйте другое видео."
                : TaillyValidation.friendlyMessage(for: error)
        }
    }
}

private struct CreateVideoPreview: View {
    let url: URL
    @StateObject private var player = LoopingVideoPlayer()

    var body: some View {
        ZStack {
            Color.black
            PlayerSurface(player: player.player)
        }
        .onAppear {
            player.setMuted(false)
            player.load(url: url)
            player.play()
        }
        .onDisappear {
            player.pause()
        }
    }
}
