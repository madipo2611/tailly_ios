import PhotosUI
import SwiftUI
import UIKit
import UserNotifications

@MainActor
struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.graphQLClient) private var api
    @EnvironmentObject private var push: PushNotificationManager
    @EnvironmentObject private var pushSync: PushTokenCoordinator

    @Binding var me: Me

    @State private var username: String
    @State private var email: String
    @State private var selectedPhoto: PhotosPickerItem?
    @State private var uploadingAvatar = false
    @State private var savingProfile = false
    @State private var oldPassword = ""
    @State private var newPassword = ""
    @State private var savingPassword = false
    @State private var passwordChanged = false
    @State private var error: String?
    @State private var successMessage: String?

    init(me: Binding<Me>) {
        _me = me
        _username = State(initialValue: me.wrappedValue.username)
        _email = State(initialValue: me.wrappedValue.email)
    }

    var body: some View {
        TaillyScreen {
            VStack(spacing: 0) {
                header
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        profileSection
                        securitySection
                        notificationsSection
                        if let error {
                            TaillyErrorBanner(message: error)
                        }
                        if let successMessage {
                            Text(successMessage)
                                .font(.footnote)
                                .foregroundStyle(TaillyTheme.success)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        Text("Версия \(AppConfiguration.appVersion)")
                            .font(.caption2)
                            .foregroundStyle(TaillyTheme.muted)
                            .frame(maxWidth: .infinity, alignment: .center)
                    }
                    .padding(14)
                    .padding(.bottom, 24)
                }
                .scrollDismissesKeyboard(.interactively)
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .navigationBarBackButtonHidden(true)
        .onChange(of: selectedPhoto) { _, item in
            guard let item else { return }
            Task { await uploadAvatar(item) }
        }
        .alert("Пароль изменён", isPresented: $passwordChanged) {
            Button("Войти снова") {
                Task { await pushSync.logOut() }
            }
        } message: {
            Text("Войдите снова, чтобы обновить сессию.")
        }
        .onAppear {
            push.refreshAuthorizationStatus()
        }
    }

    private var header: some View {
        HStack {
            Button {
                dismiss()
            } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 44, height: 44)
            }
            .accessibilityLabel("Назад")
            Text("Настройки")
                .font(.system(size: 28, weight: .bold))
            Spacer()
        }
        .padding(.horizontal, 6)
        .padding(.top, 4)
        .padding(.bottom, 8)
    }

    private var profileSection: some View {
        NebulaPanel {
            VStack(alignment: .leading, spacing: 14) {
                TaillySectionTitle(title: "Профиль")
                HStack(spacing: 14) {
                    TaillyAvatar(
                        url: me.avatar,
                        username: me.username,
                        size: 72
                    )
                    VStack(alignment: .leading, spacing: 8) {
                        PhotosPicker(
                            selection: $selectedPhoto,
                            matching: .images,
                            photoLibrary: .shared()
                        ) {
                            HStack(spacing: 6) {
                                if uploadingAvatar {
                                    ProgressView().tint(.white)
                                    Text("Загрузка…")
                                } else {
                                    Image(systemName: "photo")
                                    Text("Выбрать фото")
                                }
                            }
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 14)
                            .frame(minHeight: 42)
                            .background(TaillyTheme.card, in: RoundedRectangle(cornerRadius: 14))
                            .overlay(
                                RoundedRectangle(cornerRadius: 14)
                                    .stroke(TaillyTheme.accent.opacity(0.45), lineWidth: 1)
                            )
                        }
                        .disabled(uploadingAvatar)
                        Text("JPEG, PNG или WebP, до 10 МБ.")
                            .font(.caption2)
                            .foregroundStyle(TaillyTheme.muted)
                    }
                }

                NeonField(
                    label: "Имя пользователя",
                    text: $username,
                    contentType: .username,
                    capitalization: .never,
                    submitLabel: .next
                )
                NeonField(
                    label: "Email",
                    text: $email,
                    keyboardType: .emailAddress,
                    contentType: .emailAddress,
                    capitalization: .never,
                    submitLabel: .done
                )
                Button {
                    Task { await saveProfile() }
                } label: {
                    if savingProfile {
                        HStack(spacing: 10) {
                            ProgressView().tint(.white)
                            Text("Сохранение…")
                        }
                    } else {
                        Text("Сохранить")
                    }
                }
                .buttonStyle(.taillyPrimary)
                .disabled(savingProfile || uploadingAvatar)
            }
        }
    }

    private var securitySection: some View {
        NebulaPanel {
            VStack(alignment: .leading, spacing: 14) {
                TaillySectionTitle(title: "Безопасность")
                NeonField(
                    label: "Текущий пароль",
                    text: $oldPassword,
                    isSecure: true,
                    contentType: .password,
                    capitalization: .never,
                    submitLabel: .next
                )
                NeonField(
                    label: "Новый пароль",
                    text: $newPassword,
                    isSecure: true,
                    contentType: .newPassword,
                    capitalization: .never,
                    submitLabel: .done
                )
                Button {
                    Task { await changePassword() }
                } label: {
                    if savingPassword {
                        HStack(spacing: 10) {
                            ProgressView().tint(.white)
                            Text("Смена пароля…")
                        }
                    } else {
                        Text("Сменить пароль")
                    }
                }
                .buttonStyle(.taillyPrimary)
                .disabled(
                    savingPassword
                        || oldPassword.isEmpty
                        || newPassword.isEmpty
                )
            }
        }
    }

    private var notificationsSection: some View {
        NebulaPanel {
            VStack(alignment: .leading, spacing: 14) {
                TaillySectionTitle(title: "Уведомления")
                HStack(spacing: 10) {
                    Image(systemName: "bell.badge")
                        .foregroundStyle(TaillyTheme.accent)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Push-уведомления")
                            .font(.subheadline.weight(.semibold))
                        Text(pushStatusText)
                            .font(.caption)
                            .foregroundStyle(TaillyTheme.muted)
                    }
                }

                switch push.authorizationStatus {
                case .notDetermined:
                    Button("Разрешить уведомления") {
                        push.requestAuthorization()
                    }
                    .buttonStyle(.taillyPrimary)
                case .denied:
                    Button("Открыть настройки") {
                        openSystemSettings()
                    }
                    .buttonStyle(.taillyPrimary)
                case .authorized, .provisional, .ephemeral:
                    if let token = push.deviceToken, !token.isEmpty {
                        Text("APNs-токен получен и сохранён.")
                            .font(.caption)
                            .foregroundStyle(TaillyTheme.success)
                    }
                    Button(
                        push.isRegistering
                            ? "Регистрация APNs…"
                            : (push.deviceToken == nil
                                ? "Зарегистрировать APNs"
                                : "Обновить APNs-регистрацию")
                    ) {
                        push.registerForRemoteNotifications()
                        pushSync.retryNow()
                    }
                    .buttonStyle(.taillySecondary)
                    .disabled(push.isRegistering)
                @unknown default:
                    EmptyView()
                }

                if let error = push.lastRegistrationError {
                    Text(error)
                        .font(.caption)
                        .foregroundStyle(TaillyTheme.danger)
                }

                Text(pushServerStatusText)
                    .font(.caption)
                    .foregroundStyle(pushServerStatusColor)

                if pushSync.canRetryServerSync {
                    Button("Повторить отправку токена") {
                        pushSync.retryNow()
                    }
                    .buttonStyle(.taillySecondary)
                }
            }
        }
    }

    private var pushServerStatusText: String {
        switch pushSync.serverState {
        case .idle:
            return "Push-токен ещё не отправлен на сервер."
        case .waitingForToken:
            return "Ожидаем APNs-токен, чтобы зарегистрировать устройство на сервере."
        case .syncing:
            return "Отправляем APNs-токен на сервер…"
        case .registered:
            return "APNs-токен зарегистрирован на сервере."
        case .failed(let message):
            return "Не удалось зарегистрировать токен на сервере: \(message)"
        }
    }

    private var pushServerStatusColor: Color {
        switch pushSync.serverState {
        case .registered:
            return TaillyTheme.success
        case .failed:
            return TaillyTheme.danger
        default:
            return TaillyTheme.muted
        }
    }

    private var pushStatusText: String {
        switch push.authorizationStatus {
        case .notDetermined:
            return "Разрешение ещё не запрошено."
        case .denied:
            return "Уведомления запрещены в настройках iPhone."
        case .authorized:
            return "Уведомления разрешены."
        case .provisional:
            return "Уведомления разрешены в тихом режиме."
        case .ephemeral:
            return "Временный доступ к уведомлениям."
        @unknown default:
            return "Статус уведомлений недоступен."
        }
    }

    private func openSystemSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        UIApplication.shared.open(url)
    }

    private func uploadAvatar(_ item: PhotosPickerItem) async {
        uploadingAvatar = true
        defer {
            uploadingAvatar = false
            selectedPhoto = nil
        }
        do {
            guard let raw = try await item.loadTransferable(type: Data.self) else {
                throw GraphQLError(message: "Не удалось прочитать выбранное фото.")
            }
            let jpeg = try TaillyMedia.jpegData(
                from: raw,
                maxDimension: 1_024,
                quality: 0.85
            )
            let updated = try await api.uploadAvatar(
                data: jpeg,
                mimeType: "image/jpeg"
            )
            me = updated
            email = updated.email
            username = updated.username
            error = nil
            successMessage = "Фото профиля обновлено."
        } catch {
            self.error = TaillyValidation.friendlyMessage(for: error)
            successMessage = nil
        }
    }

    private func saveProfile() async {
        if let error = TaillyValidation.usernameError(username) {
            self.error = error
            successMessage = nil
            return
        }
        if let error = TaillyValidation.emailError(email) {
            self.error = error
            successMessage = nil
            return
        }

        savingProfile = true
        defer { savingProfile = false }
        let trimmedUsername = username.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedEmail = email.trimmingCharacters(in: .whitespacesAndNewlines)
        let emailChanged = trimmedEmail.caseInsensitiveCompare(me.email) != .orderedSame

        do {
            let updated = try await api.updateProfile(
                username: trimmedUsername,
                email: trimmedEmail,
                avatar: me.avatar
            )
            me = updated
            username = updated.username
            email = updated.email
            error = nil
            successMessage = emailChanged
                ? "Профиль сохранён. Email изменён — подтвердите новый адрес по ссылке из письма."
                : "Профиль сохранён."
        } catch {
            self.error = TaillyValidation.friendlyMessage(for: error)
            successMessage = nil
        }
    }

    private func changePassword() async {
        if let error = TaillyValidation.passwordError(newPassword) {
            self.error = error
            successMessage = nil
            return
        }
        savingPassword = true
        defer { savingPassword = false }
        do {
            let changed = try await api.changePassword(
                oldPassword: oldPassword,
                newPassword: newPassword
            )
            if changed {
                oldPassword = ""
                newPassword = ""
                error = nil
                successMessage = "Пароль изменён. Войдите снова."
                passwordChanged = true
            } else {
                error = "Не удалось изменить пароль."
                successMessage = nil
            }
        } catch {
            self.error = TaillyValidation.friendlyMessage(for: error)
            successMessage = nil
        }
    }
}
