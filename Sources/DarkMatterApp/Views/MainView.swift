import DarkMatterCore
import SwiftUI

struct MainView: View {
    @Environment(ChatStore.self) private var store
    @Environment(\.palette) private var palette
    @EnvironmentObject private var aiBots: AIBotStore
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
            .background(palette.sidebarBackground)

            Rectangle()
                .fill(palette.border)
                .frame(width: 1)

            if let botID = aiBots.selectedBotID, aiBots.bot(id: botID) != nil {
                AIBotConversationView(botID: botID)
            } else if let channel = store.selectedChannel {
                if let rootID = store.threadRootID, !store.threadPosts.isEmpty || store.posts(for: channel.id).contains(where: { $0.id == rootID }) {
                    HStack(spacing: 0) {
                        ChatView(channel: channel)
                        Rectangle()
                            .fill(palette.border)
                            .frame(width: 1)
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
        .background(palette.chatBackground)
        .onChange(of: store.selectedChannelID) { _, newValue in
            if newValue != nil { aiBots.selectedBotID = nil }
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
                    .transition(.opacity.combined(with: .scale(scale: 0.975, anchor: .top)))
            }
        }
        .animation(.easeOut(duration: 0.16), value: showQuickSwitcher)
        .onReceive(NotificationCenter.default.publisher(for: .dmShowQuickSwitcher)) { _ in
            showQuickSwitcher.toggle()
        }
    }
}

private struct EmptyStateView: View {
    @Environment(ChatStore.self) private var store
    @Environment(\.palette) private var palette

    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: "bubble.left.and.bubble.right.fill")
                .dmFont(size: 40, weight: .regular)
                .foregroundStyle(palette.accent.opacity(0.85))
                .frame(width: 76, height: 76)
                .background(Circle().fill(palette.accentSoft))
            Text("No channel selected")
                .font(.title3.weight(.semibold))
                .foregroundStyle(palette.textPrimary)
            Text("Pick a channel or conversation from the sidebar to start chatting.")
                .font(.callout)
                .foregroundStyle(palette.textSecondary)
                .multilineTextAlignment(.center)
            if store.teams.isEmpty && store.phase == .ready {
                Text("Your account isn’t a member of any team yet.")
                    .font(.caption)
                    .foregroundStyle(palette.textTertiary)
            }
        }
        .padding(32)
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
