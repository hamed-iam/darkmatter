import DarkMatterCore
import SwiftUI

struct RootView: View {
    @Environment(ChatStore.self) private var store
    @Environment(\.palette) private var palette
    @EnvironmentObject private var updates: UpdateManager

    var body: some View {
        Group {
            if store.currentUser == nil {
                switch store.phase {
                case .failed(let message):
                    failureView(message)
                default:
                    LoginView()
                }
            } else if store.phase == .loading && store.teams.isEmpty {
                loadingView
            } else {
                MainView()
            }
        }
        .frame(minWidth: 860, minHeight: 560)
        .background(palette.windowBackground)
        .overlay(alignment: .topTrailing) {
            UpdateBannerView()
                .padding(14)
        }
        .sheet(isPresented: $updates.showWhatsNew) {
            UpdateChangelogView()
                .environmentObject(updates)
        }
        .task { updates.start() }
    }

    private var loadingView: some View {
        VStack(spacing: 14) {
            ProgressView()
                .controlSize(.large)
            Text("Loading your workspace…")
                .font(.headline)
                .foregroundStyle(palette.textPrimary)
            if let server = store.serverURL?.host() {
                Text(server)
                    .font(.caption)
                    .foregroundStyle(palette.textSecondary)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            ZStack {
                palette.chatBackground
                ThemeBackdropView(
                    kind: palette.backdropKind,
                    tint: palette.backdropTint,
                    opacity: palette.backdropOpacity,
                    isDark: palette.isDark,
                    allowsAnimation: true
                )
            }
        }
    }

    private func failureView(_ message: String) -> some View {
        VStack(spacing: 16) {
            Image(systemName: "wifi.exclamationmark")
                .dmFont(size: 42)
                .foregroundStyle(palette.away)
            Text("Couldn’t reach the server")
                .font(.title3.weight(.semibold))
                .foregroundStyle(palette.textPrimary)
            Text(message)
                .font(.callout)
                .foregroundStyle(palette.textSecondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 420)
            HStack {
                Button("Try Again") {
                    Task { await store.refreshAll(initial: true) }
                }
                .buttonStyle(.borderedProminent)
                .tint(palette.accent)
                .foregroundStyle(palette.onAccent)
                Button("Sign Out") {
                    Task { await store.signOut() }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            ZStack {
                palette.chatBackground
                ThemeBackdropView(
                    kind: palette.backdropKind,
                    tint: palette.backdropTint,
                    opacity: palette.backdropOpacity,
                    isDark: palette.isDark,
                    allowsAnimation: true
                )
            }
        }
    }
}
