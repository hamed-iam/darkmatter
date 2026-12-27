import DarkMatterCore
import SwiftUI

struct LoginView: View {
    @Environment(ChatStore.self) private var store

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
                colors: [Color(red: 0.06, green: 0.08, blue: 0.16), Color(red: 0.11, green: 0.13, blue: 0.28)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()

            VStack(spacing: 24) {
                VStack(spacing: 10) {
                    Image(systemName: "circle.hexagongrid.fill")
                        .font(.system(size: 52, weight: .medium))
                        .foregroundStyle(DMTheme.accent)
                    Text("Dark Matter")
                        .font(.system(size: 32, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                    Text("A fast, native Mattermost client")
                        .font(.callout)
                        .foregroundStyle(.white.opacity(0.65))
                }

                VStack(alignment: .leading, spacing: 14) {
                    fieldLabel("Server")
                    TextField("https://chat.example.com", text: $serverURL)
                        .textFieldStyle(.roundedBorder)
                        .disableAutocorrection(true)
                        .onSubmit(submit)

                    fieldLabel("Email or username")
                    TextField("you@example.com", text: $loginId)
                        .textFieldStyle(.roundedBorder)
                        .disableAutocorrection(true)
                        .onSubmit(submit)

                    fieldLabel("Password")
                    SecureField("Password", text: $password)
                        .textFieldStyle(.roundedBorder)
                        .onSubmit(submit)

                    if showMFA || needsMFA {
                        fieldLabel("Two-factor code")
                        TextField("123456", text: $mfaToken)
                            .textFieldStyle(.roundedBorder)
                            .onSubmit(submit)
                    }

                    if let error = store.authError {
                        Label(error, systemImage: "exclamationmark.triangle.fill")
                            .font(.callout)
                            .foregroundStyle(Color(red: 1.0, green: 0.55, blue: 0.55))
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    Button(action: submit) {
                        HStack(spacing: 8) {
                            if store.isAuthenticating {
                                ProgressView().controlSize(.small)
                            }
                            Text(store.isAuthenticating ? "Signing in…" : "Sign In")
                                .fontWeight(.semibold)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(DMTheme.accent)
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
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(.white.opacity(0.12), lineWidth: 1))

                Text("Connects directly to your Mattermost server. Credentials are only used to obtain a session token saved in Application Support.")
                    .font(.caption2)
                    .foregroundStyle(.white.opacity(0.45))
                    .multilineTextAlignment(.center)
                    .frame(width: 360)
            }
            .padding(40)
        }
        .preferredColorScheme(.dark)
        .frame(minWidth: 760, minHeight: 640)
    }

    private func fieldLabel(_ title: String) -> some View {
        Text(title)
            .font(.caption.weight(.semibold))
            .foregroundStyle(.white.opacity(0.75))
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
