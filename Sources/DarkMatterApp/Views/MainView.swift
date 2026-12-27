import DarkMatterCore
import SwiftUI

struct MainView: View {
    @Environment(ChatStore.self) private var store
    @State private var showSearch = false
    @State private var showQuickSwitcher = false
    @State private var showSettings = false

    var body: some View {
        HStack(spacing: 0) {
            SidebarView(
                onSearch: { showSearch = true },
                onQuickSwitcher: { showQuickSwitcher = true },
                onSettings: { showSettings = true }
            )
            .frame(width: DMTheme.sidebarWidth)
            .background(Color(nsColor: .underPageBackgroundColor))

            Divider()

            if let channel = store.selectedChannel {
                if let rootID = store.threadRootID, !store.threadPosts.isEmpty || store.posts(for: channel.id).contains(where: { $0.id == rootID }) {
                    HStack(spacing: 0) {
                        ChatView(channel: channel)
                        Divider()
                        ThreadView(channel: channel, rootID: rootID)
                            .frame(width: DMTheme.threadWidth)
                    }
                } else {
                    ChatView(channel: channel)
                }
            } else {
                EmptyStateView()
            }
        }
        .sheet(isPresented: $showSearch) {
            SearchView()
                .environment(store)
        }
        .sheet(isPresented: $showSettings) {
            SettingsView()
                .environment(store)
        }
        .overlay {
            if showQuickSwitcher {
                QuickSwitcherView(isPresented: $showQuickSwitcher)
                    .environment(store)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .dmShowQuickSwitcher)) { _ in
            showQuickSwitcher.toggle()
        }
    }
}

private struct EmptyStateView: View {
    @Environment(ChatStore.self) private var store

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "bubble.left.and.bubble.right")
                .font(.system(size: 44, weight: .light))
                .foregroundStyle(.secondary)
            Text("No channel selected")
                .font(.title3.weight(.semibold))
            Text("Pick a channel or conversation from the sidebar to start chatting.")
                .font(.callout)
                .foregroundStyle(.secondary)
            if store.teams.isEmpty && store.phase == .ready {
                Text("Your account isn’t a member of any team yet.")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
