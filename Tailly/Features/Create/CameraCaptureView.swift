import AVFoundation
import Combine
import SwiftUI
import UIKit

/// Full-screen AVFoundation camera used by the content creation flow.
/// It mirrors the Android camera: photo/video modes, front/back switching,
/// torch, tap-to-focus, pinch-to-zoom, hold-to-record and a 30-second limit.
struct CameraCaptureView: View {
    @Binding var mode: CreateMode
    let onImage: (UIImage) -> Void
    let onVideo: (URL) -> Void
    let onCancel: () -> Void

    @StateObject private var camera = CameraController()
    @Environment(\.scenePhase) private var scenePhase
    @State private var isPressing = false
    @State private var pressTask: Task<Void, Never>?
    @State private var pressWantsVideo = false
    @State private var focusMarker: CGPoint?
    @State private var focusMarkerTask: Task<Void, Never>?
    @State private var isZooming = false
    @State private var previewProxy = CameraPreviewProxy()

    private var isBusy: Bool {
        camera.isRecording || camera.isCapturingPhoto
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            switch camera.authorizationStatus {
            case .authorized:
                if camera.isConfigured {
                    cameraContent
                } else if let message = camera.startupError {
                    unavailableView(message: message)
                } else {
                    launchingView
                }
            case .denied, .restricted:
                permissionView
            case .notDetermined:
                permissionView
            @unknown default:
                permissionView
            }
        }
        .preferredColorScheme(.dark)
        .onAppear {
            camera.onPhoto = onImage
            camera.onVideo = onVideo
            camera.prepare()
        }
        .onDisappear {
            pressTask?.cancel()
            pressTask = nil
            focusMarkerTask?.cancel()
            focusMarkerTask = nil
            isPressing = false
            camera.shutdown()
        }
        .onChange(of: scenePhase) { _, phase in
            camera.setBackgrounded(phase != .active)
            if phase == .active {
                camera.prepare()
            } else if phase == .background, camera.isRecording {
                camera.stopRecording()
            } else {
                camera.pause()
            }
        }
    }

    private var cameraContent: some View {
        ZStack {
            CameraPreview(session: camera.session, proxy: previewProxy)
                .ignoresSafeArea()

            Color.clear
                .contentShape(Rectangle())
                .ignoresSafeArea()
                .gesture(
                    SpatialTapGesture()
                        .onEnded { value in
                            handleTap(value.location)
                        }
                )
                .simultaneousGesture(
                    MagnifyGesture()
                        .onChanged { value in
                            handleZoom(value.magnification)
                        }
                        .onEnded { _ in
                            isZooming = false
                        }
                )

            VStack(spacing: 0) {
                LinearGradient(
                    colors: [Color.black.opacity(0.55), Color.clear],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .frame(height: 170)
                .ignoresSafeArea(edges: .top)

                Spacer()

                LinearGradient(
                    colors: [Color.clear, Color.black.opacity(0.82)],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .frame(height: 320)
                .ignoresSafeArea(edges: .bottom)
            }
            .allowsHitTesting(false)

            if let focusMarker {
                ZStack(alignment: .topLeading) {
                    Color.clear
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .stroke(Color.white, lineWidth: 2)
                        .frame(width: 52, height: 52)
                        .offset(x: focusMarker.x - 26, y: focusMarker.y - 26)
                }
                .ignoresSafeArea()
                .allowsHitTesting(false)
            }

            VStack(spacing: 0) {
                topControls
                Spacer()
                bottomControls
            }
            .padding(.top, TaillyWindowMetrics.safeAreaInsets.top)
            .padding(.bottom, TaillyWindowMetrics.safeAreaInsets.bottom)
        }
    }

    private var topControls: some View {
        HStack {
            cameraButton("xmark", label: "Закрыть", disabled: isBusy) {
                onCancel()
            }

            Spacer()

            HStack(spacing: 10) {
                if !camera.isFrontCamera, camera.hasTorch {
                    cameraButton(
                        camera.isTorchOn ? "bolt.fill" : "bolt.slash.fill",
                        label: camera.isTorchOn ? "Выключить вспышку" : "Включить вспышку",
                        disabled: isBusy
                    ) {
                        camera.toggleTorch()
                    }
                }
                if camera.canSwitchCamera {
                    cameraButton(
                        "arrow.triangle.2.circlepath.camera",
                        label: "Сменить камеру",
                        disabled: isBusy
                    ) {
                        camera.switchCamera()
                    }
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.top, 8)
    }

    private var bottomControls: some View {
        VStack(spacing: 18) {
            modeChips

            ZStack {
                shutterButton

                HStack {
                    Color.clear
                        .frame(width: 58, height: 58)

                    Spacer()

                    VStack(alignment: .leading, spacing: 3) {
                        Text(captureHint)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(.white.opacity(0.9))
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)

                        if mode != .post {
                            Text(recordingTime)
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(camera.isRecording ? TaillyTheme.danger : .white.opacity(0.7))

                            if !camera.isAudioEnabled {
                                Text("Без звука")
                                    .font(.system(size: 10, weight: .medium))
                                    .foregroundStyle(.white.opacity(0.65))
                            }
                        }
                    }
                    .frame(width: 100, alignment: .leading)
                }
            }

            if let message = camera.errorMessage {
                Text(message)
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 9)
                    .background(Color.black.opacity(0.62), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
        }
        .padding(.horizontal, 18)
        .padding(.bottom, 18)
    }

    private var modeChips: some View {
        HStack(spacing: 8) {
            ForEach(CreateMode.allCases) { item in
                Button {
                    mode = item
                } label: {
                    Text(item.title)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 14)
                        .frame(minHeight: 38)
                        .background(
                            mode == item
                                ? TaillyTheme.accent
                                : Color.white.opacity(0.14),
                            in: RoundedRectangle(cornerRadius: 14, style: .continuous)
                        )
                }
                .buttonStyle(.plain)
                .disabled(isBusy || isPressing)
            }
        }
    }

    private var shutterButton: some View {
        ZStack {
            Circle()
                .fill(Color.white.opacity(0.20))
                .frame(width: 94, height: 94)

            if mode != .post {
                Circle()
                    .trim(from: 0, to: recordingProgress)
                    .stroke(
                        TaillyTheme.danger,
                        style: StrokeStyle(lineWidth: 6, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))
                    .frame(width: 86, height: 86)
            }

            RoundedRectangle(
                cornerRadius: camera.isRecording ? 12 : 32,
                style: .continuous
            )
            .fill(mode == .post ? Color.white : TaillyTheme.danger)
            .frame(
                width: camera.isRecording ? 32 : 64,
                height: camera.isRecording ? 32 : 64
            )
            .overlay {
                if mode == .clip, !camera.isRecording {
                    Image(systemName: "video.fill")
                        .font(.system(size: 24, weight: .semibold))
                        .foregroundStyle(.black.opacity(0.78))
                }
            }
        }
        .frame(width: 96, height: 96)
        .contentShape(Circle())
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { _ in pressBegan() }
                .onEnded { _ in pressEnded() }
        )
        .disabled(camera.isCapturingPhoto)
        .accessibilityLabel(shutterLabel)
    }

    private var captureHint: String {
        switch mode {
        case .post:
            return "Коснитесь для фото"
        case .clip:
            return "Удерживайте для записи"
        case .story:
            return "Касание — фото, удержание — видео"
        }
    }

    private var shutterLabel: String {
        switch mode {
        case .post:
            return "Сделать фото"
        case .clip, .story:
            return "Удерживайте, чтобы записать видео"
        }
    }

    private var recordingTime: String {
        TaillyCapturePolicy.formattedDuration(camera.recordingDuration)
    }

    private var recordingProgress: Double {
        TaillyCapturePolicy.progress(
            duration: camera.recordingDuration,
            maximumSeconds: AppConfiguration.maxVideoDurationSeconds
        )
    }

    private var launchingView: some View {
        VStack(spacing: 14) {
            ProgressView()
                .tint(.white)
            Text("Запуск камеры…")
                .font(.footnote.weight(.medium))
                .foregroundStyle(.white.opacity(0.8))
            Button("Закрыть") {
                onCancel()
            }
            .font(.footnote.weight(.semibold))
            .foregroundStyle(.white.opacity(0.7))
        }
    }

    private func unavailableView(message: String) -> some View {
        VStack(spacing: 14) {
            Image(systemName: "video.slash")
                .font(.system(size: 42, weight: .semibold))
                .foregroundStyle(TaillyTheme.muted)
            Text("Камера недоступна")
                .font(.headline.weight(.bold))
                .foregroundStyle(.white)
            Text(message)
                .font(.footnote)
                .foregroundStyle(TaillyTheme.muted)
                .multilineTextAlignment(.center)
            Button("Закрыть") {
                onCancel()
            }
            .buttonStyle(.taillyPrimary)
        }
        .padding(28)
    }

    private var permissionView: some View {
        VStack(spacing: 16) {
            Image(systemName: "camera.fill")
                .font(.system(size: 44, weight: .semibold))
                .foregroundStyle(TaillyTheme.accent)
            Text("Доступ к камере")
                .font(.title3.weight(.bold))
                .foregroundStyle(.white)
            Text(
                camera.authorizationStatus == .notDetermined
                    ? "Нужен доступ, чтобы снимать фото и видео для публикаций."
                    : "Разрешите камеру в настройках iPhone, чтобы снимать фото и видео."
            )
            .font(.footnote)
            .foregroundStyle(TaillyTheme.muted)
            .multilineTextAlignment(.center)

            if camera.authorizationStatus == .notDetermined {
                ProgressView()
                    .tint(.white)
                Text("Запрашиваем доступ…")
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.7))
            } else {
                Button("Открыть настройки") {
                    openSettings()
                }
                .buttonStyle(.taillyPrimary)
                if camera.authorizationStatus == .restricted {
                    Text("Доступ ограничен настройками устройства.")
                        .font(.caption)
                        .foregroundStyle(TaillyTheme.muted)
                }
            }

            Button("Закрыть") {
                onCancel()
            }
            .font(.footnote.weight(.semibold))
            .foregroundStyle(.white.opacity(0.7))
        }
        .padding(28)
    }

    private func cameraButton(
        _ systemName: String,
        label: String,
        disabled: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 44, height: 44)
                .background(Color.black.opacity(0.35), in: Circle())
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .opacity(disabled ? 0.45 : 1)
        .accessibilityLabel(label)
    }

    private func pressBegan() {
        guard !isPressing, !camera.isCapturingPhoto else { return }
        isPressing = true
        pressWantsVideo = false

        if TaillyCapturePolicy.startsVideoOnPress(mode: mode) {
            pressWantsVideo = true
            camera.startRecording()
        } else if TaillyCapturePolicy.startsVideoAfterHold(mode: mode) {
            pressTask?.cancel()
            pressTask = Task { @MainActor in
                try? await Task.sleep(
                    nanoseconds: TaillyCapturePolicy.holdThresholdNanoseconds
                )
                guard !Task.isCancelled, isPressing else { return }
                pressWantsVideo = true
                camera.startRecording()
            }
        }
    }

    private func pressEnded() {
        guard isPressing else { return }
        isPressing = false
        pressTask?.cancel()
        pressTask = nil

        if pressWantsVideo {
            if camera.isRecording {
                camera.stopRecording()
            }
        } else if TaillyCapturePolicy.takesPhotoAfterRelease(
            mode: mode,
            videoIntent: pressWantsVideo
        ) {
            camera.capturePhoto()
        }
        pressWantsVideo = false
    }

    private func openSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        UIApplication.shared.open(url)
    }

    private func handleTap(_ location: CGPoint) {
        guard let point = previewProxy.captureDevicePoint(from: location) else { return }
        camera.focus(at: point)
        focusMarker = location
        focusMarkerTask?.cancel()
        focusMarkerTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 700_000_000)
            guard !Task.isCancelled else { return }
            focusMarker = nil
        }
    }

    private func handleZoom(_ scale: CGFloat) {
        if !isZooming {
            isZooming = true
            camera.beginZoom()
        }
        camera.updateZoom(scale: scale)
    }
}

private final class CameraPreviewProxy {
    weak var previewLayer: AVCaptureVideoPreviewLayer?

    func captureDevicePoint(from location: CGPoint) -> CGPoint? {
        previewLayer?.captureDevicePointConverted(fromLayerPoint: location)
    }
}

private struct CameraPreview: UIViewRepresentable {
    let session: AVCaptureSession
    let proxy: CameraPreviewProxy

    func makeUIView(context: Context) -> CameraPreviewUIView {
        let view = CameraPreviewUIView()
        view.previewLayer.session = session
        view.previewLayer.videoGravity = .resizeAspectFill
        proxy.previewLayer = view.previewLayer
        return view
    }

    func updateUIView(_ uiView: CameraPreviewUIView, context: Context) {
        proxy.previewLayer = uiView.previewLayer
        uiView.previewLayer.session = session
        uiView.previewLayer.videoGravity = .resizeAspectFill
        if let connection = uiView.previewLayer.connection,
           connection.isVideoRotationAngleSupported(90) {
            connection.videoRotationAngle = 90
        }
    }
}

private final class CameraPreviewUIView: UIView {
    override class var layerClass: AnyClass {
        AVCaptureVideoPreviewLayer.self
    }

    var previewLayer: AVCaptureVideoPreviewLayer {
        layer as! AVCaptureVideoPreviewLayer
    }
}

private final class CameraController: NSObject, ObservableObject {
    @Published private(set) var authorizationStatus = AVCaptureDevice.authorizationStatus(for: .video)
    @Published private(set) var isPreparing = false
    @Published private(set) var isConfigured = false
    @Published private(set) var isRunning = false
    @Published private(set) var isFrontCamera = true
    @Published private(set) var canSwitchCamera = false
    @Published private(set) var hasTorch = false
    @Published private(set) var isTorchOn = false
    @Published private(set) var isAudioEnabled = false
    @Published private(set) var isRecording = false
    @Published private(set) var isCapturingPhoto = false
    @Published private(set) var recordingDuration: TimeInterval = 0
    @Published private(set) var startupError: String?
    @Published private(set) var errorMessage: String?

    let session = AVCaptureSession()
    var onPhoto: ((UIImage) -> Void)?
    var onVideo: ((URL) -> Void)?

    private let sessionQueue = DispatchQueue(label: "ru.tailly.camera.session")
    private let stateLock = NSLock()
    private var videoDevice: AVCaptureDevice?
    private var videoInput: AVCaptureDeviceInput?
    private var audioInput: AVCaptureDeviceInput?
    private var photoOutput: AVCapturePhotoOutput?
    private var movieOutput: AVCaptureMovieFileOutput?
    private var currentPosition: AVCaptureDevice.Position = .front
    private var configured = false
    private var shuttingDown = false
    private var torchEnabled = false
    private var zoomStartFactor: CGFloat = 1
    private var recordingCancelled = false
    private var stopRequested = false
    private var backgrounded = false
    private var durationTimer: Timer?
    private var recordingStartDate: Date?

    deinit {
        durationTimer?.invalidate()
    }

    func prepare() {
        setShuttingDown(false)
        let currentStatus = AVCaptureDevice.authorizationStatus(for: .video)
        publish { self.authorizationStatus = currentStatus }
        if isConfigured {
            if currentStatus == .authorized {
                resumeSessionIfNeeded()
            } else {
                pause()
            }
            return
        }
        guard !isPreparing else { return }
        startupError = nil

        switch currentStatus {
        case .authorized:
            prepareAudioAndStart()
        case .notDetermined:
            isPreparing = true
            AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
                guard let self else { return }
                self.publish {
                    self.authorizationStatus = AVCaptureDevice.authorizationStatus(for: .video)
                    if granted {
                        if self.shouldAbort() {
                            self.isPreparing = false
                        } else {
                            self.prepareAudioAndStart()
                        }
                    } else {
                        self.isPreparing = false
                    }
                }
            }
        case .denied, .restricted:
            isPreparing = false
        @unknown default:
            isPreparing = false
        }
    }

    func shutdown() {
        isPreparing = false
        durationTimer?.invalidate()
        durationTimer = nil
        setShuttingDown(true)
        sessionQueue.async { [weak self] in
            guard let self else { return }
            if self.movieOutput?.isRecording == true {
                self.setStopRequested(true)
                self.setRecordingCancelled(true)
                self.movieOutput?.stopRecording()
            } else {
                self.teardownSession()
            }
        }
    }

    func setBackgrounded(_ value: Bool) {
        stateLock.lock()
        backgrounded = value
        stateLock.unlock()
    }

    func pause() {
        guard isConfigured, !isRecording, !isCapturingPhoto else { return }
        sessionQueue.async { [weak self] in
            guard let self, !self.shouldAbort() else { return }
            if self.movieOutput?.isRecording == true { return }
            if self.session.isRunning {
                self.session.stopRunning()
            }
            self.disableTorch()
            if self.audioInput != nil {
                self.restorePlaybackAudio()
            }
            self.publish {
                self.isRunning = false
                self.isTorchOn = false
            }
        }
    }

    func switchCamera() {
        guard !isCapturingPhoto, !isRecording else { return }
        publish { self.isTorchOn = false }
        sessionQueue.async { [weak self] in
            guard let self, let oldInput = self.videoInput else { return }
            self.disableTorch()
            let target: AVCaptureDevice.Position = self.currentPosition == .front ? .back : .front
            guard let device = AVCaptureDevice.default(
                .builtInWideAngleCamera,
                for: .video,
                position: target
            ),
            let newInput = try? AVCaptureDeviceInput(device: device) else {
                self.publish { self.errorMessage = "Не удалось переключить камеру." }
                return
            }

            self.session.beginConfiguration()
            self.session.removeInput(oldInput)
            if self.session.canAddInput(newInput) {
                self.session.addInput(newInput)
                self.videoInput = newInput
                self.videoDevice = device
                self.currentPosition = target
                self.zoomStartFactor = device.videoZoomFactor
            } else {
                self.session.addInput(oldInput)
            }
            self.session.commitConfiguration()
            self.configureConnections()

            let activeDevice = self.videoDevice
            self.torchEnabled = false
            self.publish {
                self.isFrontCamera = self.currentPosition == .front
                self.hasTorch = self.currentPosition == .back && (activeDevice?.hasTorch ?? false)
                self.isTorchOn = false
                self.errorMessage = nil
            }
        }
    }

    func toggleTorch() {
        sessionQueue.async { [weak self] in
            guard let self,
                  let device = self.videoDevice,
                  device.hasTorch,
                  device.isTorchModeSupported(.on) else { return }
            let enabled = !self.torchEnabled
            do {
                try device.lockForConfiguration()
                device.torchMode = enabled ? .on : .off
                device.unlockForConfiguration()
                self.torchEnabled = enabled
                self.publish { self.isTorchOn = enabled }
            } catch {
                self.publish { self.errorMessage = "Не удалось переключить вспышку." }
            }
        }
    }

    func focus(at point: CGPoint) {
        sessionQueue.async { [weak self] in
            guard let self, let device = self.videoDevice else { return }
            do {
                try device.lockForConfiguration()
                defer { device.unlockForConfiguration() }
                if device.isFocusPointOfInterestSupported {
                    if device.isFocusModeSupported(.autoFocus) {
                        device.focusPointOfInterest = point
                        device.focusMode = .autoFocus
                    } else if device.isFocusModeSupported(.continuousAutoFocus) {
                        device.focusPointOfInterest = point
                        device.focusMode = .continuousAutoFocus
                    }
                }
                if device.isExposurePointOfInterestSupported {
                    if device.isExposureModeSupported(.autoExpose) {
                        device.exposurePointOfInterest = point
                        device.exposureMode = .autoExpose
                    } else if device.isExposureModeSupported(.continuousAutoExposure) {
                        device.exposurePointOfInterest = point
                        device.exposureMode = .continuousAutoExposure
                    }
                }
            } catch {
                // Focus failures are non-fatal; the preview keeps running.
            }
        }
    }

    func beginZoom() {
        sessionQueue.async { [weak self] in
            guard let self else { return }
            self.zoomStartFactor = self.videoDevice?.videoZoomFactor ?? 1
        }
    }

    func updateZoom(scale: CGFloat) {
        sessionQueue.async { [weak self] in
            guard let self, let device = self.videoDevice else { return }
            let requested = self.zoomStartFactor * scale
            let factor = min(
                max(requested, device.minAvailableVideoZoomFactor),
                device.maxAvailableVideoZoomFactor
            )
            do {
                try device.lockForConfiguration()
                device.videoZoomFactor = factor
                device.unlockForConfiguration()
            } catch {
                // Zoom failures are non-fatal.
            }
        }
    }

    func capturePhoto() {
        guard !isCapturingPhoto, !isRecording else { return }
        isCapturingPhoto = true
        errorMessage = nil
        sessionQueue.async { [weak self] in
            guard let self,
                  self.configured,
                  self.session.isRunning,
                  let output = self.photoOutput else {
                self?.publish {
                    self?.isCapturingPhoto = false
                    self?.errorMessage = "Камера недоступна. Попробуйте снова."
                }
                return
            }
            let settings: AVCapturePhotoSettings
            if output.availablePhotoCodecTypes.contains(.jpeg) {
                settings = AVCapturePhotoSettings(format: [AVVideoCodecKey: AVVideoCodecType.jpeg])
            } else {
                settings = AVCapturePhotoSettings()
            }
            settings.photoQualityPrioritization = .balanced
            output.capturePhoto(with: settings, delegate: self)
        }
    }

    func startRecording() {
        guard !isRecording, !isCapturingPhoto else { return }
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("tailly-camera-\(UUID().uuidString).mov")
        try? FileManager.default.removeItem(at: url)
        var started = false
        sessionQueue.sync {
            guard self.session.isRunning,
                  let output = self.movieOutput,
                  !output.isRecording else { return }
            self.setStopRequested(false)
            self.setRecordingCancelled(false)
            output.startRecording(to: url, recordingDelegate: self)
            started = true
        }
        guard started else {
            errorMessage = "Камера ещё не готова."
            return
        }
        isRecording = true
        errorMessage = nil
        recordingDuration = 0
        recordingStartDate = Date()
        startDurationTimer()
    }

    func stopRecording() {
        sessionQueue.async { [weak self] in
            guard let self else { return }
            self.setStopRequested(true)
            guard self.movieOutput?.isRecording == true else { return }
            self.movieOutput?.stopRecording()
        }
    }

    private func prepareAudioAndStart() {
        guard !shouldAbort() else {
            isPreparing = false
            return
        }
        isPreparing = true
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .authorized:
            configure(includeAudio: true)
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .audio) { [weak self] granted in
                guard let self else { return }
                self.publish {
                    if self.shouldAbort() {
                        self.isPreparing = false
                    } else {
                        self.configure(includeAudio: granted)
                    }
                }
            }
        case .denied, .restricted:
            configure(includeAudio: false)
        @unknown default:
            configure(includeAudio: false)
        }
    }

    private func configure(includeAudio: Bool) {
        sessionQueue.async { [weak self] in
            guard let self else { return }
            guard !self.shouldAbort() else {
                self.publish { self.isPreparing = false }
                return
            }
            if let message = self.configureSession(includeAudio: includeAudio) {
                self.resetPartialSession()
                self.publish {
                    self.startupError = message
                    self.isPreparing = false
                }
                return
            }
            self.session.startRunning()
            let running = self.session.isRunning
            self.publish {
                if running {
                    self.isConfigured = true
                    self.isRunning = true
                    self.startupError = nil
                } else {
                    self.startupError = "Не удалось запустить камеру."
                }
                self.isPreparing = false
            }
            self.pauseIfBackgrounded()
        }
    }

    private func resumeSessionIfNeeded() {
        guard !isPreparing, !isCapturingPhoto else { return }
        sessionQueue.async { [weak self] in
            guard let self, self.configured, !self.shouldAbort() else { return }
            guard !self.isBackgrounded() else { return }
            if self.movieOutput?.isRecording == true { return }
            self.addAudioInputIfAuthorized()
            if !self.session.isRunning, self.audioInput != nil {
                _ = self.configureRecordingAudio()
            }
            if !self.session.isRunning {
                self.session.startRunning()
            }
            let running = self.session.isRunning
            let audio = self.audioInput != nil
            self.publish {
                self.isRunning = running
                self.isAudioEnabled = audio
            }
        }
    }

    private func addAudioInputIfAuthorized() {
        guard audioInput == nil,
              AVCaptureDevice.authorizationStatus(for: .audio) == .authorized,
              let audioDevice = AVCaptureDevice.default(for: .audio),
              let input = try? AVCaptureDeviceInput(device: audioDevice),
              session.canAddInput(input),
              configureRecordingAudio() else {
            return
        }
        session.beginConfiguration()
        session.addInput(input)
        session.commitConfiguration()
        audioInput = input
    }

    /// Removes a half-configured session after a failure so a later retry does
    /// not add the same inputs or outputs twice.
    private func resetPartialSession() {
        let hadAudio = audioInput != nil
        session.beginConfiguration()
        if let photoOutput {
            session.removeOutput(photoOutput)
        }
        if let movieOutput {
            session.removeOutput(movieOutput)
        }
        if let audioInput {
            session.removeInput(audioInput)
        }
        if let videoInput {
            session.removeInput(videoInput)
        }
        session.commitConfiguration()

        photoOutput = nil
        movieOutput = nil
        audioInput = nil
        videoInput = nil
        videoDevice = nil
        torchEnabled = false
        zoomStartFactor = 1
        configured = false
        if hadAudio {
            restorePlaybackAudio()
        }
        publish {
            self.isAudioEnabled = false
            self.isRecording = false
            self.isCapturingPhoto = false
            self.isTorchOn = false
        }
    }

    private func configureSession(includeAudio: Bool) -> String? {
        guard !configured else { return nil }
        let front = AVCaptureDevice.default(
            .builtInWideAngleCamera,
            for: .video,
            position: .front
        )
        let back = AVCaptureDevice.default(
            .builtInWideAngleCamera,
            for: .video,
            position: .back
        )
        guard let device = front ?? back else {
            return "Камера недоступна на этом устройстве."
        }

        session.beginConfiguration()
        session.sessionPreset = session.canSetSessionPreset(.hd1920x1080) ? .hd1920x1080 : .high

        do {
            let input = try AVCaptureDeviceInput(device: device)
            guard session.canAddInput(input) else {
                session.commitConfiguration()
                return "Не удалось подключить камеру."
            }
            session.addInput(input)
            videoInput = input
            videoDevice = device
            currentPosition = device.position
        } catch {
            session.commitConfiguration()
            return "Не удалось подключить камеру."
        }

        var audioEnabled = false
        if includeAudio,
           let audioDevice = AVCaptureDevice.default(for: .audio),
           let input = try? AVCaptureDeviceInput(device: audioDevice),
           session.canAddInput(input),
           configureRecordingAudio() {
            session.addInput(input)
            audioInput = input
            audioEnabled = true
        }

        let photo = AVCapturePhotoOutput()
        guard session.canAddOutput(photo) else {
            session.commitConfiguration()
            restorePlaybackAudio()
            return "Камера не поддерживает фотосъёмку."
        }
        session.addOutput(photo)
        photoOutput = photo

        let movie = AVCaptureMovieFileOutput()
        guard session.canAddOutput(movie) else {
            session.commitConfiguration()
            restorePlaybackAudio()
            return "Камера не поддерживает видеозапись."
        }
        movie.maxRecordedDuration = CMTime(
            seconds: Double(AppConfiguration.maxVideoDurationSeconds),
            preferredTimescale: 600
        )
        movie.maxRecordedFileSize = Int64(AppConfiguration.maxVideoUploadBytes)
        session.addOutput(movie)
        movieOutput = movie

        session.commitConfiguration()
        configureConnections()
        configured = true

        let position = device.position
        let hasFront = front != nil
        let hasBack = back != nil
        publish {
            self.isFrontCamera = position == .front
            self.canSwitchCamera = hasFront && hasBack
            self.hasTorch = position == .back && device.hasTorch
            self.isTorchOn = false
            self.isAudioEnabled = audioEnabled
            self.errorMessage = nil
        }
        return nil
    }

    private func configureConnections() {
        for connection in [
            photoOutput?.connection(with: .video),
            movieOutput?.connection(with: .video)
        ] {
            guard let connection,
                  connection.isVideoRotationAngleSupported(90) else { continue }
            connection.videoRotationAngle = 90
        }
    }

    private func configureRecordingAudio() -> Bool {
        let audioSession = AVAudioSession.sharedInstance()
        do {
            try audioSession.setCategory(
                .playAndRecord,
                mode: .videoRecording,
                options: [.defaultToSpeaker]
            )
            try audioSession.setActive(true)
            return true
        } catch {
            restorePlaybackAudio()
            return false
        }
    }

    private func restorePlaybackAudio() {
        let audioSession = AVAudioSession.sharedInstance()
        try? audioSession.setActive(false, options: .notifyOthersOnDeactivation)
        try? audioSession.setCategory(.playback, mode: .default)
    }

    private func startDurationTimer() {
        durationTimer?.invalidate()
        let timer = Timer(timeInterval: 0.05, repeats: true) { [weak self] _ in
            guard let self else { return }
            let elapsed = Date().timeIntervalSince(self.recordingStartDate ?? Date())
            self.recordingDuration = min(
                elapsed,
                Double(AppConfiguration.maxVideoDurationSeconds)
            )
            if elapsed >= Double(AppConfiguration.maxVideoDurationSeconds) {
                self.durationTimer?.invalidate()
                self.durationTimer = nil
                self.stopRecording()
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        durationTimer = timer
    }

    private func finishDurationTimer() {
        durationTimer?.invalidate()
        durationTimer = nil
        recordingStartDate = nil
    }

    private func teardownSession() {
        disableTorch()
        if session.isRunning {
            session.stopRunning()
        }
        if audioInput != nil {
            restorePlaybackAudio()
        }
        publish {
            self.isRunning = false
            self.isRecording = false
            self.isCapturingPhoto = false
            self.isTorchOn = false
        }
    }

    private func disableTorch() {
        guard torchEnabled, let device = videoDevice else { return }
        do {
            try device.lockForConfiguration()
            device.torchMode = .off
            device.unlockForConfiguration()
            torchEnabled = false
        } catch {
            // The session teardown still turns the torch off on most devices.
        }
    }

    private func setShuttingDown(_ value: Bool) {
        stateLock.lock()
        shuttingDown = value
        stateLock.unlock()
    }

    private func shouldAbort() -> Bool {
        stateLock.lock()
        let value = shuttingDown
        stateLock.unlock()
        return value
    }

    private func isBackgrounded() -> Bool {
        stateLock.lock()
        let value = backgrounded
        stateLock.unlock()
        return value
    }

    private func pauseIfBackgrounded() {
        guard isBackgrounded() else { return }
        publish { [weak self] in
            self?.pause()
        }
    }

    private func setRecordingCancelled(_ value: Bool) {
        stateLock.lock()
        recordingCancelled = value
        stateLock.unlock()
    }

    private func isRecordingCancelled() -> Bool {
        stateLock.lock()
        let value = recordingCancelled
        stateLock.unlock()
        return value
    }

    private func setStopRequested(_ value: Bool) {
        stateLock.lock()
        stopRequested = value
        stateLock.unlock()
    }

    private func isStopRequested() -> Bool {
        stateLock.lock()
        let value = stopRequested
        stateLock.unlock()
        return value
    }

    private func publish(_ update: @escaping () -> Void) {
        if Thread.isMainThread {
            update()
        } else {
            DispatchQueue.main.async(execute: update)
        }
    }
}

extension CameraController: AVCapturePhotoCaptureDelegate {
    func photoOutput(
        _ output: AVCapturePhotoOutput,
        didFinishProcessingPhoto photo: AVCapturePhoto,
        error: Error?
    ) {
        guard error == nil,
              let data = photo.fileDataRepresentation(),
              let image = UIImage(data: data) else {
            publish {
                self.isCapturingPhoto = false
                self.errorMessage = "Не удалось сделать фото."
            }
            pauseIfBackgrounded()
            return
        }
        publish {
            self.isCapturingPhoto = false
            self.errorMessage = nil
            self.onPhoto?(image)
        }
        pauseIfBackgrounded()
    }
}

extension CameraController: AVCaptureFileOutputRecordingDelegate {
    func fileOutput(
        _ output: AVCaptureFileOutput,
        didStartRecordingTo fileURL: URL,
        from connections: [AVCaptureConnection]
    ) {
        if isStopRequested() {
            output.stopRecording()
        }
    }

    func fileOutput(
        _ output: AVCaptureFileOutput,
        didFinishRecordingTo outputFileURL: URL,
        from connections: [AVCaptureConnection],
        error: Error?
    ) {
        let cancelled = isRecordingCancelled()
        let shuttingDown = shouldAbort()
        let nsError = error as NSError?
        let finished = nsError?.userInfo[AVErrorRecordingSuccessfullyFinishedKey] as? Bool
            ?? (error == nil)

        if cancelled || !finished {
            TaillyMedia.removeTemporaryFile(at: outputFileURL)
            publish {
                self.isRecording = false
                self.finishDurationTimer()
                self.recordingDuration = 0
                if !cancelled {
                    self.errorMessage = "Не удалось записать видео."
                }
            }
            if shuttingDown {
                sessionQueue.async { [weak self] in self?.teardownSession() }
            } else {
                pauseIfBackgrounded()
            }
            return
        }

        publish {
            self.isRecording = false
            self.finishDurationTimer()
            self.errorMessage = nil
            self.onVideo?(outputFileURL)
        }
        if shuttingDown {
            sessionQueue.async { [weak self] in self?.teardownSession() }
        } else {
            pauseIfBackgrounded()
        }
    }
}
