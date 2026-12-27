import DarkMatterCore
import SwiftUI

struct RootView: View {
    @Environment(ChatStore.self) private var store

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
    }

    private var loadingView: some View {
        VStack(spacing: 14) {
            ProgressView()
                .controlSize(.large)
            Text("Loading your workspace…")
                .font(.headline)
            if let server = store.serverURL?.host() {
                Text(server)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func failureView(_ message: String) -> some View {
        VStack(spacing: 16) {
            Image(systemName: "wifi.exclamationmark")
                .font(.system(size: 42))
                .foregroundStyle(.orange)
            Text("Couldn’t reach the server")
                .font(.title3.weight(.semibold))
            Text(message)
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 420)
            HStack {
                Button("Try Again") {
                    Task { await store.refreshAll(initial: true) }
                }
                .buttonStyle(.borderedProminent)
                Button("Sign Out") {
                    Task { await store.signOut() }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
