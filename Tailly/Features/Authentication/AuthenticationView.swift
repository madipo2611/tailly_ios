import SwiftUI

struct AuthenticationView: View {
    @EnvironmentObject private var session: SessionStore
    @Environment(\.graphQLClient) private var api

    @State private var email = ""
    @State private var password = ""
    @State private var username = ""
    @State private var isRegistering = false
    @State private var error: String?
    @State private var successMessage: String?
    @State private var loading = false

    var body: some View {
        TaillyScreen {
            ScrollView {
                VStack(spacing: 24) {
                    VStack(spacing: 8) {
                        Text("tailly")
                            .font(.system(size: 52, weight: .black, design: .rounded))
                            .foregroundStyle(TaillyTheme.accentGradient)
                            .shadow(color: TaillyTheme.accent.opacity(0.35), radius: 22)
                            .accessibilityAddTraits(.isHeader)
                        Text("Люди. Истории. Моменты.")
                            .font(.subheadline)
                            .foregroundStyle(TaillyTheme.muted)
                    }
                    .padding(.top, 36)

                    NebulaPanel {
                        VStack(spacing: 16) {
                            if isRegistering {
                                NeonField(
                                    label: "Имя пользователя",
                                    text: $username,
                                    contentType: .username,
                                    capitalization: .never,
                                    submitLabel: .next
                                )
                            }
                            NeonField(
                                label: "Email",
                                text: $email,
                                keyboardType: .emailAddress,
                                contentType: .emailAddress,
                                capitalization: .never,
                                submitLabel: .next
                            )
                            NeonField(
                                label: "Пароль",
                                text: $password,
                                isSecure: true,
                                contentType: isRegistering ? .newPassword : .password,
                                capitalization: .never,
                                submitLabel: .go,
                                onSubmit: {
                                    if canSubmit { Task { await submit() } }
                                }
                            )

                            if let error {
                                TaillyErrorBanner(message: error)
                            }
                            if let successMessage {
                                Text(successMessage)
                                    .font(.footnote)
                                    .foregroundStyle(TaillyTheme.success)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }

                            Button {
                                Task { await submit() }
                            } label: {
                                if loading {
                                    HStack(spacing: 10) {
                                        ProgressView().tint(.white)
                                        Text("Подождите…")
                                    }
                                } else {
                                    Text(isRegistering ? "Зарегистрироваться" : "Войти")
                                }
                            }
                            .buttonStyle(.taillyPrimary)
                            .disabled(!canSubmit || loading)

                            Button(isRegistering ? "Уже есть аккаунт? Войти" : "Нет аккаунта? Регистрация") {
                                isRegistering.toggle()
                                error = nil
                                successMessage = nil
                            }
                            .font(.footnote)
                            .foregroundStyle(TaillyTheme.cyan)
                            .disabled(loading)
                        }
                    }

                    Spacer(minLength: 24)
                }
                .padding(.horizontal, 20)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .onChange(of: isRegistering) { _, _ in
            password = ""
            error = nil
        }
    }

    private var canSubmit: Bool {
        guard !email.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !password.isEmpty else { return false }
        if isRegistering {
            return TaillyValidation.usernameError(username) == nil
                && TaillyValidation.emailError(email) == nil
                && TaillyValidation.passwordError(password) == nil
        }
        return true
    }

    private func submit() async {
        guard canSubmit, !loading else { return }

        if isRegistering {
            if let error = TaillyValidation.usernameError(username) {
                self.error = error
                return
            }
        }
        if let error = TaillyValidation.emailError(email) {
            self.error = error
            return
        }
        if isRegistering, let error = TaillyValidation.passwordError(password) {
            self.error = error
            return
        }

        loading = true
        defer { loading = false }
        error = nil
        successMessage = nil

        do {
            if isRegistering {
                _ = try await api.register(
                    username: username.trimmingCharacters(in: .whitespacesAndNewlines),
                    email: email.trimmingCharacters(in: .whitespacesAndNewlines),
                    password: password
                )
                successMessage = "Регистрация завершена. Проверьте почту и подтвердите email, затем войдите."
                isRegistering = false
                password = ""
            } else {
                let tokens = try await api.login(
                    email: email.trimmingCharacters(in: .whitespacesAndNewlines),
                    password: password
                )
                if session.save(accessToken: tokens.accessToken, refreshToken: tokens.refreshToken) {
                    password = ""
                } else {
                    self.error = "Не удалось сохранить сессию в Keychain. Попробуйте ещё раз."
                }
            }
        } catch {
            self.error = TaillyValidation.friendlyMessage(for: error)
        }
    }
}
