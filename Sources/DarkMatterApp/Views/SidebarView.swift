import DarkMatterCore
import SwiftUI

struct SidebarView: View {
    @Environment(ChatStore.self) private var store
    @EnvironmentObject private var aiSettings: AISettingsStore
    @EnvironmentObject private var aiBots: AIBotStore
    @Environment(\.palette) private var palette
    @Environment(\.dmDensity) private var density
    @AppStorage(SettingsKeys.showFavorites) private var showFavorites = true
    @AppStorage(SettingsKeys.showChannels) private var showChannels = true
    @AppStorage(SettingsKeys.showDirectMessages) private var showDirectMessages = true
    @AppStorage(SettingsKeys.channelSort) private var channelSortRaw = ChannelSortOption.alphabetical.rawValue
    @AppStorage(SettingsKeys.keyboardHints) private var keyboardHints = true
    let onSearch: () -> Void
    let onQuickSwitcher: () -> Void
    let onSettings: () -> Void

    @State private var searchHovering = false
    @State private var showProfileMenu = false
    @State private var showTeamMenu = false
    @State private var showBotEditor = false
    @State private var editingBot: AIBot?

    private var teamID: String { store.selectedTeamID ?? "" }

    private var favorites: [Channel] {
        let favorites = store.favoriteChannelIDs
        return channelsSorted(store.sortedChannels(for: teamID)).filter { favorites.contains($0.id) }
    }

    private var regularChannels: [Channel] {
        let favoriteIDs = store.favoriteChannelIDs
        return channelsSorted(store.sortedChannels(for: teamID)).filter { !$0.isDirectOrGroup && !favoriteIDs.contains($0.id) }
    }

    private var directChannels: [Channel] {
        channelsSorted(store.sortedChannels(for: teamID)).filter(\.isDirectOrGroup)
    }

    private func channelsSorted(_ channels: [Channel]) -> [Channel] {
        switch ChannelSortOption(rawValue: channelSortRaw) ?? .alphabetical {
        case .alphabetical:
            return channels.sorted { $0.displayName.localizedCaseInsensitiveCompare($1.displayName) == .orderedAscending }
        case .unreadFirst:
            return channels.sorted {
                let lhsUnread = store.unreadCount(for: $0.id) > 0
                let rhsUnread = store.unreadCount(for: $1.id) > 0
                if lhsUnread != rhsUnread { return lhsUnread }
                return $0.displayName.localizedCaseInsensitiveCompare($1.displayName) == .orderedAscending
            }
        case .recentActivity:
            return channels.sorted {
                if $0.lastPostAt != $1.lastPostAt { return $0.lastPostAt > $1.lastPostAt }
                return $0.displayName.localizedCaseInsensitiveCompare($1.displayName) == .orderedAscending
            }
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            teamHeader
            searchButton
            separator
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 2) {
                    if aiSettings.hasAnyReadyProvider {
                        botsSection
                    }
                    if showFavorites && !favorites.isEmpty {
                        sectionHeader("Favorites", symbol: "star.fill")
                        ForEach(favorites) { channelRow($0) }
                    }
                    if showChannels {
                        sectionHeader("Channels", symbol: "number")
                        if regularChannels.isEmpty {
                            emptyHint("No channels in this team")
                        } else {
                            ForEach(regularChannels) { channelRow($0) }
                        }
                    }
                    if showDirectMessages {
                        sectionHeader("Direct Messages", symbol: "person.2.fill")
                        if directChannels.isEmpty {
                            emptyHint("No conversations yet")
                        } else {
                            ForEach(directChannels) { channelRow($0) }
                        }
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 8)
            }
            separator
            footer
        }
        .background(palette.sidebarBackground)
        .sheet(item: $editingBot) { bot in
            BotEditorView(bot: bot)
                .environmentObject(aiBots)
                .environmentObject(aiSettings)
        }
        .sheet(isPresented: $showBotEditor) {
            BotEditorView()
                .environmentObject(aiBots)
                .environmentObject(aiSettings)
        }
    }

    // MARK: - Bots

    private var availableBots: [AIBot] {
        aiBots.availableBots(using: aiSettings)
    }

    private var botsSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: "sparkles")
                    .dmFont(size: 9, weight: .bold)
                    .foregroundStyle(palette.accent.opacity(0.9))
                Text("BOTS")
                    .dmFont(size: 10.5, weight: .bold)
                    .tracking(0.6)
                    .foregroundStyle(palette.textSecondary)
                if !availableBots.isEmpty {
                    Text("\(availableBots.count)")
                        .dmFont(size: 9.5, weight: .semibold)
                        .foregroundStyle(palette.textTertiary)
                }
                Spacer(minLength: 4)
                Button {
                    showBotEditor = true
                } label: {
                    Image(systemName: "plus")
                        .dmFont(size: 10, weight: .semibold)
                        .foregroundStyle(palette.textSecondary)
                        .frame(width: 20, height: 20)
                        .background(Circle().fill(palette.hoverFill))
                }
                .buttonStyle(.plain)
                .help("Create AI bot")
                .accessibilityLabel("Create AI bot")
            }
            .padding(.horizontal, 8)
            .padding(.top, 6)
            .padding(.bottom, 2)

            if availableBots.isEmpty {
                emptyHint("No bots enabled")
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(availableBots) { bot in
                            botButton(bot)
                        }
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                }
            }
        }
        .padding(.bottom, 4)
        .contextMenu {
            Button("Create Bot…") { showBotEditor = true }
        }
    }

    private func botButton(_ bot: AIBot) -> some View {
        let selected = aiBots.selectedBotID == bot.id
        return Button {
            aiBots.selectedBotID = bot.id
        } label: {
            VStack(spacing: 3) {
                BotAvatarView(bot: bot, size: 34, isAvailable: aiBots.isAvailable(bot, settings: aiSettings))
                    .overlay(
                        Circle().strokeBorder(selected ? palette.accent : Color.clear, lineWidth: 2)
                    )
                    .padding(2)
                    .overlay(
                        Circle()
                            .strokeBorder(selected ? palette.accent.opacity(0.35) : Color.clear, lineWidth: 1)
                            .padding(-1)
                    )
                Text(bot.name)
                    .dmFont(size: 9.5, weight: selected ? .semibold : .medium)
                    .foregroundStyle(selected ? palette.textPrimary : palette.textSecondary)
                    .lineLimit(1)
                    .frame(maxWidth: 52)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("\(bot.displayName) — \(aiBots.isAvailable(bot, settings: aiSettings) ? "Available" : "Unavailable")")
        .accessibilityLabel("Chat with \(bot.displayName)")
        .contextMenu {
            Button("Edit \(bot.displayName)…") { editingBot = bot }
            if !aiBots.conversation(for: bot.id).isEmpty {
                Button("Clear Conversation") { aiBots.clearConversation(for: bot.id) }
            }
        }
    }

    private var separator: some View {
        Rectangle()
            .fill(palette.separator)
            .frame(height: 1)
    }

    // MARK: - Header

    private var teamHeader: some View {
        HStack(spacing: 8) {
            Button {
                showTeamMenu.toggle()
            } label: {
                HStack(spacing: 8) {
                    Text(teamInitials)
                        .dmFont(size: 12, weight: .bold, design: .rounded)
                        .foregroundStyle(palette.onAccent)
                        .frame(width: 28, height: 28)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(palette.accent)
                        )
                        .shadow(color: palette.accent.opacity(0.32), radius: 4, x: 0, y: 2)
                    Text(selectedTeamName)
                        .dmFont(size: 15, weight: .bold)
                        .foregroundStyle(palette.textPrimary)
                        .lineLimit(1)
                    Image(systemName: "chevron.up.chevron.down")
                        .dmFont(size: 10, weight: .semibold)
                        .foregroundStyle(palette.textSecondary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .fixedSize()
            .help("Switch team")
            .accessibilityLabel("Switch team, \(selectedTeamName)")
            .popover(isPresented: $showTeamMenu, arrowEdge: .bottom) {
                teamMenu
                    .padding(10)
                    .frame(width: 220)
                    .background(palette.panelBackground)
            }
            Spacer()
            Button(action: onQuickSwitcher) {
                Image(systemName: "magnifyingglass")
                    .dmFont(size: 13, weight: .semibold)
                    .foregroundStyle(palette.textSecondary)
                    .frame(width: 26, height: 26)
                    .background(Circle().fill(palette.hoverFill))
            }
            .buttonStyle(.plain)
            .help("Quick switcher (⌘K)")
            .accessibilityLabel("Quick switcher")
        }
        .padding(.horizontal, 12)
        .padding(.top, 12)
        .padding(.bottom, 10)
    }

    private var teamMenu: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("TEAMS")
                .dmFont(size: 10, weight: .bold)
                .tracking(0.6)
                .foregroundStyle(palette.textTertiary)
                .padding(.horizontal, 8)
                .padding(.bottom, 4)

            if store.teams.isEmpty {
                Text("No teams")
                    .dmFont(size: 12.5)
                    .foregroundStyle(palette.textSecondary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 6)
            } else {
                ForEach(store.teams) { team in
                    let selected = team.id == store.selectedTeamID
                    let name = team.displayName.isEmpty ? team.name : team.displayName
                    Button {
                        showTeamMenu = false
                        Task { await store.selectTeam(team.id) }
                    } label: {
                        HStack(spacing: 8) {
                            Text(name)
                                .dmFont(size: 12.5, weight: .medium)
                                .foregroundStyle(palette.textPrimary)
                                .lineLimit(1)
                            Spacer()
                            if selected {
                                Image(systemName: "checkmark")
                                    .dmFont(size: 10, weight: .bold)
                                    .foregroundStyle(palette.accent)
                            }
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 6)
                        .background(
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .fill(selected ? palette.accentSoft : Color.clear)
                        )
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var selectedTeamName: String {
        guard let team = store.selectedTeam else { return "No team" }
        return team.displayName.isEmpty ? team.name : team.displayName
    }

    private var teamInitials: String {
        let name = selectedTeamName
        let letters = name.split(separator: " ").prefix(2).compactMap(\.first).map(String.init).joined()
        return (letters.isEmpty ? "DM" : letters).uppercased()
    }

    private var searchButton: some View {
        Button(action: onSearch) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .dmFont(size: 12, weight: .medium)
                Text("Search messages")
                    .dmFont(size: 12)
                Spacer()
                if keyboardHints {
                    Text("⌘⇧F")
                        .dmFont(size: 10, weight: .medium)
                        .foregroundStyle(palette.textTertiary)
                }
            }
            .foregroundStyle(palette.textSecondary)
            .padding(.horizontal, 9)
            .padding(.vertical, 6.5)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(searchHovering ? palette.accentSoft : palette.surface.opacity(palette.isDark ? 0.85 : 0.7))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(palette.border, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .onHover { searchHovering = $0 }
        .padding(.horizontal, 10)
        .padding(.bottom, 10)
        .keyboardShortcut("f", modifiers: [.command, .shift])
        .help("Search messages (⌘⇧F)")
    }

    // MARK: - Rows

    private func sectionHeader(_ title: String, symbol: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: symbol)
                .dmFont(size: 9, weight: .bold)
                .foregroundStyle(palette.accent.opacity(0.9))
            Text(title.uppercased())
                .dmFont(size: 10.5, weight: .bold)
                .tracking(0.6)
        }
        .foregroundStyle(palette.textSecondary)
        .padding(.horizontal, 8)
        .padding(.top, 14)
        .padding(.bottom, 4)
    }

    private func emptyHint(_ text: String) -> some View {
        Text(text)
            .font(.caption)
            .foregroundStyle(palette.textTertiary)
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
    }

    private func channelRow(_ channel: Channel) -> some View {
        SidebarChannelRow(channel: channel)
    }

    // MARK: - Footer

    private var footer: some View {
        HStack(spacing: 9) {
            if let user = store.currentUser {
                Button {
                    showProfileMenu.toggle()
                } label: {
                    HStack(spacing: 9) {
                        AvatarView(
                            name: user.bestName,
                            seed: user.id,
                            status: store.myStatus,
                            size: 32,
                            ringColor: palette.sidebarBackground
                        )
                        VStack(alignment: .leading, spacing: 1) {
                            Text(user.bestName)
                                .dmFont(size: 13, weight: .semibold)
                                .foregroundStyle(palette.textPrimary)
                                .lineLimit(1)
                            Text(store.myStatus == .online ? "Online" : store.myStatus.label)
                                .dmFont(size: 11)
                                .foregroundStyle(palette.textSecondary)
                                .lineLimit(1)
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.up.chevron.down")
                            .dmFont(size: 9, weight: .semibold)
                            .foregroundStyle(palette.textTertiary)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Status and account")
                .popover(isPresented: $showProfileMenu, arrowEdge: .top) {
                    profileMenu
                        .padding(10)
                        .frame(width: 220)
                        .background(palette.panelBackground)
                }
            }
            ConnectionIndicator(state: store.connectionState)
            Button(action: onSettings) {
                Image(systemName: "gearshape")
                    .dmFont(size: 13, weight: .medium)
                    .foregroundStyle(palette.textSecondary)
                    .frame(width: 26, height: 26)
                    .background(Circle().fill(palette.hoverFill))
            }
            .buttonStyle(.plain)
            .help("Settings (⌘,)")
            .accessibilityLabel("Settings")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
    }

    private func statusIcon(_ status: PresenceStatus) -> String {
        switch status {
        case .online: return "checkmark.circle.fill"
        case .away: return "clock.fill"
        case .dnd: return "minus.circle.fill"
        case .offline: return "moon.fill"
        }
    }

    private var profileMenu: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("SET STATUS")
                .dmFont(size: 10, weight: .bold)
                .tracking(0.6)
                .foregroundStyle(palette.textTertiary)
                .padding(.horizontal, 8)
                .padding(.bottom, 4)

            ForEach(PresenceStatus.allCases, id: \.self) { status in
                let selected = store.myStatus == status
                Button {
                    showProfileMenu = false
                    Task { await store.setStatus(status) }
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: statusIcon(status))
                            .dmFont(size: 11, weight: .semibold)
                            .frame(width: 16)
                            .foregroundStyle(selected ? palette.accent : palette.textSecondary)
                        Text(status.label)
                            .dmFont(size: 12.5, weight: .medium)
                            .foregroundStyle(palette.textPrimary)
                        Spacer()
                        if selected {
                            Image(systemName: "checkmark")
                                .dmFont(size: 10, weight: .bold)
                                .foregroundStyle(palette.accent)
                        }
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 6)
                    .background(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(selected ? palette.accentSoft : Color.clear)
                    )
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }

            Divider()
                .overlay(palette.separator)
                .padding(.vertical, 4)

            Button {
                showProfileMenu = false
                onSettings()
            } label: {
                Label("Settings…", systemImage: "gearshape")
                    .dmFont(size: 12.5, weight: .medium)
                    .foregroundStyle(palette.textPrimary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 6)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Button {
                showProfileMenu = false
                Task { await store.signOut() }
            } label: {
                Label("Sign Out", systemImage: "rectangle.portrait.and.arrow.right")
                    .dmFont(size: 12.5, weight: .medium)
                    .foregroundStyle(palette.dnd)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 6)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }
}

private struct ConnectionIndicator: View {
    @Environment(\.palette) private var palette
    let state: RealtimeConnectionState

    var body: some View {
        Circle()
            .fill(color)
            .frame(width: 8, height: 8)
            .help(label)
            .accessibilityLabel(label)
    }

    private var color: Color {
        switch state {
        case .connected: return palette.online
        case .connecting, .reconnecting: return palette.away
        case .disconnected: return palette.textTertiary.opacity(0.7)
        }
    }

    private var label: String {
        switch state {
        case .connected: return "Connected"
        case .connecting: return "Connecting…"
        case .reconnecting(let attempt): return "Reconnecting (attempt \(attempt))…"
        case .disconnected: return "Offline"
        }
    }
}

private struct SidebarChannelRow: View {
    @Environment(ChatStore.self) private var store
    @Environment(\.palette) private var palette
    @EnvironmentObject private var aiBots: AIBotStore
    @Environment(\.dmDensity) private var density
    @AppStorage(SettingsKeys.showChannelIcons) private var showChannelIcons = true
    @AppStorage(SettingsKeys.showUnreadIndicators) private var showUnreadIndicators = true
    let channel: Channel
    @State private var hovering = false

    private var isSelected: Bool { aiBots.selectedBotID == nil && store.selectedChannelID == channel.id }
    private var unread: Int { store.unreadCount(for: channel.id) }
    private var mentions: Int { store.mentionCount(for: channel.id) }
    private var name: String { store.displayName(for: channel) }
    private var selectedForeground: Color { palette.sidebarSelectionForeground }

    var body: some View {
        Button {
            aiBots.selectedBotID = nil
            Task { await store.selectChannel(channel.id) }
        } label: {
            HStack(spacing: 8) {
                if showChannelIcons {
                    leadingIcon
                }
                Text(name)
                    .dmFont(size: 13.5, weight: unread > 0 || isSelected ? .semibold : .regular)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .foregroundStyle(isSelected ? selectedForeground : (unread > 0 ? palette.textPrimary : palette.textPrimary.opacity(0.82)))
                if store.isMuted(channelId: channel.id) {
                    Image(systemName: "bell.slash.fill")
                        .dmFont(size: 9.5)
                        .foregroundStyle(isSelected ? selectedForeground.opacity(0.75) : palette.textSecondary)
                }
                Spacer(minLength: 4)
                if showUnreadIndicators {
                    if mentions > 0 {
                        UnreadBadge(count: mentions)
                    } else if unread > 0 {
                        Circle()
                            .fill(isSelected ? selectedForeground : palette.accent)
                            .frame(width: 8, height: 8)
                    }
                }
                if store.isFavorite(channelId: channel.id) {
                    Image(systemName: "star.fill")
                        .dmFont(size: 8.5)
                        .foregroundStyle(isSelected ? selectedForeground.opacity(0.8) : palette.away)
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, density.sidebarRowPadding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(isSelected ? palette.sidebarSelectionFill : (hovering ? palette.hoverFill : Color.clear))
            )
            .animation(.easeOut(duration: 0.14), value: isSelected)
            .animation(.easeOut(duration: 0.12), value: hovering)
            .overlay(alignment: .leading) {
                if showUnreadIndicators && !isSelected && unread > 0 && mentions == 0 {
                    Capsule()
                        .fill(palette.accent)
                        .frame(width: 3, height: 16)
                        .offset(x: -1)
                }
            }
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .contextMenu {
            Button {
                Task { await store.toggleFavorite(channelId: channel.id) }
            } label: {
                Label(store.isFavorite(channelId: channel.id) ? "Remove from Favorites" : "Add to Favorites", systemImage: store.isFavorite(channelId: channel.id) ? "star.slash" : "star")
            }
            Button {
                Task { await store.toggleMute(channelId: channel.id) }
            } label: {
                Label(store.isMuted(channelId: channel.id) ? "Unmute Channel" : "Mute Channel", systemImage: store.isMuted(channelId: channel.id) ? "bell" : "bell.slash")
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(channel.kindLabel) \(name)\(unread > 0 ? ", \(unread) unread" : "")\(mentions > 0 ? ", \(mentions) mentions" : "")")
    }

    @ViewBuilder
    private var leadingIcon: some View {
        if channel.isDirectOrGroup, let otherID = channel.otherParticipantIDs(currentUserID: store.currentUserID ?? "").first, !channel.isGroup {
            let user = store.user(id: otherID)
            AvatarView(
                name: user?.bestName ?? name,
                seed: otherID,
                status: user != nil ? store.status(for: otherID) : nil,
                size: 20,
                ringColor: isSelected ? (palette.sidebarSelectionTinted ? palette.sidebarBackground : palette.accent) : palette.sidebarBackground
            )
        } else {
            Image(systemName: channel.isGroup ? "person.2.fill" : channel.symbolName)
                .dmFont(size: 12, weight: .semibold)
                .foregroundStyle(isSelected ? selectedForeground.opacity(0.95) : palette.textSecondary)
                .frame(width: 18)
        }
    }
}
