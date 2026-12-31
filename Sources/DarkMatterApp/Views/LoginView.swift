import DarkMatterCore
import SwiftUI

struct LoginView: View {
    @Environment(ChatStore.self) private var store
    @Environment(\.palette) private var palette

    @State private var serverURL = UserDefaults.standard.string(forKey: "lastServerURL") ?? "https://"
    @State private var loginId = ""
    @State private var password = ""
    @State private var mfaToken = ""
    @State private var showMFA = false

    private var needsMFA: Bool {
        (store.authError ?? "").lowercased().contains("mfa") || (store.authError ?? "").contains("multi-factor")
    }

    private var canSubmit: Bool {
        ServerURL.normalize(serverURL) != nil && !loginId.trimmingCharacters(in: .whitespaces).isEmpty && !password.isEmpty && !store.isAuthenticating
    }

    var body: some View {
        ZStack {
            LinearGradient(
                colors: palette.loginBackground,
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()

            ThemeBackdropView(
                kind: palette.backdropKind,
                tint: palette.backdropTint,
                opacity: palette.backdropOpacity * 0.85,
                isDark: palette.isDark,
                allowsAnimation: true
            )
            .ignoresSafeArea()

            // Soft accent glow behind the mark.
            Circle()
                .fill(palette.loginGlow)
                .frame(width: 420, height: 420)
                .blur(radius: 110)
                .offset(y: -230)
                .allowsHitTesting(false)

            VStack(spacing: 24) {
                VStack(spacing: 10) {
                    Image(systemName: "circle.hexagongrid.fill")
                        .font(.system(size: 48, weight: .medium))
                        .foregroundStyle(palette.accent)
                        .frame(width: 80, height: 80)
                        .background(
                            RoundedRectangle(cornerRadius: 22, style: .continuous)
                                .fill(palette.loginCard)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 22, style: .continuous)
                                .stroke(palette.loginCardBorder, lineWidth: 1)
                        )
                        .shadow(color: palette.shadow, radius: 16, y: 8)
                    Text("Dark Matter")
                        .font(.system(size: 32, weight: .bold, design: palette.displayFontDesign))
                        .foregroundStyle(palette.loginTitle)
                    Text("A fast, native Mattermost client")
                        .font(.callout)
                        .foregroundStyle(palette.loginSubtitle)
                }

                VStack(alignment: .leading, spacing: 14) {
                    fieldLabel("Server")
                    TextField("https://chat.example.com", text: $serverURL)
                        .disableAutocorrection(true)
                        .onSubmit(submit)
                        .loginFieldStyle(palette)

                    fieldLabel("Email or username")
                    TextField("you@example.com", text: $loginId)
                        .disableAutocorrection(true)
                        .onSubmit(submit)
                        .loginFieldStyle(palette)

                    fieldLabel("Password")
                    SecureField("Password", text: $password)
                        .onSubmit(submit)
                        .loginFieldStyle(palette)

                    if showMFA || needsMFA {
                        fieldLabel("Two-factor code")
                        TextField("123456", text: $mfaToken)
                            .onSubmit(submit)
                            .loginFieldStyle(palette)
                    }

                    if let error = store.authError {
                        Label(error, systemImage: "exclamationmark.triangle.fill")
                            .font(.callout)
                            .foregroundStyle(palette.loginError)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    Button(action: submit) {
                        HStack(spacing: 8) {
                            if store.isAuthenticating {
                                ProgressView().controlSize(.small)
                            }
                            Text(store.isAuthenticating ? "Signing in…" : "Sign In")
                                .fontWeight(.semibold)
                                .foregroundStyle(palette.onAccent.opacity(store.isAuthenticating ? 0.7 : 1))
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(palette.accent)
                    .disabled(!canSubmit)
                    .keyboardShortcut(.defaultAction)

                    if !showMFA && !needsMFA {
                        Button("Use a two-factor code") { showMFA = true }
                            .buttonStyle(.link)
                            .font(.caption)
                    }
                }
                .padding(24)
                .frame(width: 380)
                .background(
                    palette.loginCard,
                    in: RoundedRectangle(cornerRadius: max(14, palette.cornerRadius + 3), style: .continuous)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: max(14, palette.cornerRadius + 3), style: .continuous)
                        .stroke(palette.loginCardBorder, lineWidth: 1)
                )
                .shadow(color: palette.shadow, radius: 24, y: 12)

                Text("Connects directly to your Mattermost server. Credentials are only used to obtain a session token saved in Application Support.")
                    .font(.caption2)
                    .foregroundStyle(palette.loginFooter)
                    .multilineTextAlignment(.center)
                    .frame(width: 360)
            }
            .padding(40)
        }
        .frame(minWidth: 760, minHeight: 640)
    }

    private func fieldLabel(_ title: String) -> some View {
        Text(title)
            .font(.caption.weight(.semibold))
            .foregroundStyle(palette.loginLabel)
    }

    private func submit() {
        guard canSubmit else { return }
        let token = mfaToken.trimmingCharacters(in: .whitespaces)
        Task {
            let ok = await store.signIn(
                serverURL: serverURL,
                loginId: loginId.trimmingCharacters(in: .whitespaces),
                password: password,
                mfaToken: token.isEmpty ? nil : token
            )
            if ok, let url = ServerURL.normalize(serverURL)?.absoluteString {
                UserDefaults.standard.set(url, forKey: "lastServerURL")
                password = ""
                mfaToken = ""
            }
        }
    }
}

private extension View {
    func loginFieldStyle(_ palette: ThemePalette) -> some View {
        self
            .textFieldStyle(.plain)
            .font(.system(size: 13.5))
            .foregroundStyle(palette.loginTitle)
            .padding(.horizontal, 11)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: max(8, min(palette.inputCornerRadius, 14)), style: .continuous)
                    .fill(palette.surface.opacity(palette.isDark ? 0.86 : 0.92))
            )
            .overlay(
                RoundedRectangle(cornerRadius: max(8, min(palette.inputCornerRadius, 14)), style: .continuous)
                    .strokeBorder(palette.loginCardBorder, lineWidth: 1)
            )
    }
}
