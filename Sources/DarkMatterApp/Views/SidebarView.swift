import DarkMatterCore
import SwiftUI

struct SidebarView: View {
    @Environment(ChatStore.self) private var store
    let onSearch: () -> Void
    let onQuickSwitcher: () -> Void
    let onSettings: () -> Void

    private var teamID: String { store.selectedTeamID ?? "" }

    private var favorites: [Channel] {
        let favorites = store.favoriteChannelIDs
        return store.sortedChannels(for: teamID).filter { favorites.contains($0.id) }
    }

    private var regularChannels: [Channel] {
        store.sortedChannels(for: teamID).filter { !$0.isDirectOrGroup }
    }

    private var directChannels: [Channel] {
        store.sortedChannels(for: teamID).filter(\.isDirectOrGroup)
    }

    var body: some View {
        VStack(spacing: 0) {
            teamHeader
            searchButton
            Divider().opacity(0.5)
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 2) {
                    if !favorites.isEmpty {
                        sectionHeader("Favorites", symbol: "star.fill")
                        ForEach(favorites) { channelRow($0) }
                    }
                    sectionHeader("Channels", symbol: "number")
                    if regularChannels.isEmpty {
                        emptyHint("No channels in this team")
                    } else {
                        ForEach(regularChannels) { channelRow($0) }
                    }
                    sectionHeader("Direct Messages", symbol: "person.2.fill")
                    if directChannels.isEmpty {
                        emptyHint("No conversations yet")
                    } else {
                        ForEach(directChannels) { channelRow($0) }
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 8)
            }
            Divider().opacity(0.5)
            footer
        }
    }

    // MARK: - Header

    private var teamHeader: some View {
        HStack(spacing: 8) {
            Menu {
                ForEach(store.teams) { team in
                    Button {
                        Task { await store.selectTeam(team.id) }
                    } label: {
                        if team.id == store.selectedTeamID {
                            Label(team.displayName.isEmpty ? team.name : team.displayName, systemImage: "checkmark")
                        } else {
                            Text(team.displayName.isEmpty ? team.name : team.displayName)
                        }
                    }
                }
                if store.teams.isEmpty {
                    Text("No teams")
                }
            } label: {
                HStack(spacing: 8) {
                    Text(teamInitials)
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                        .frame(width: 26, height: 26)
                        .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(DMTheme.accent.gradient))
                    Text(selectedTeamName)
                        .font(.system(size: 15, weight: .bold))
                        .lineLimit(1)
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.secondary)
                }
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            Spacer()
            Button(action: onQuickSwitcher) {
                Image(systemName: "magnifyingglass.circle.fill")
                    .font(.system(size: 22))
                    .symbolRenderingMode(.hierarchical)
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.borderless)
            .help("Quick switcher (⌘K)")
        }
        .padding(.horizontal, 12)
        .padding(.top, 12)
        .padding(.bottom, 8)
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
                    .font(.system(size: 12, weight: .medium))
                Text("Search messages")
                    .font(.system(size: 12))
                Spacer()
                Text("⌘⇧F")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.tertiary)
            }
            .foregroundStyle(.secondary)
            .padding(.horizontal, 9)
            .padding(.vertical, 6)
            .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Color.primary.opacity(0.06)))
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 10)
        .padding(.bottom, 8)
        .keyboardShortcut("f", modifiers: [.command, .shift])
        .help("Search messages (⌘⇧F)")
    }

    // MARK: - Rows

    private func sectionHeader(_ title: String, symbol: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: symbol)
                .font(.system(size: 9, weight: .bold))
            Text(title.uppercased())
                .font(.system(size: 10.5, weight: .bold))
                .tracking(0.6)
        }
        .foregroundStyle(.secondary)
        .padding(.horizontal, 8)
        .padding(.top, 12)
        .padding(.bottom, 4)
    }

    private func emptyHint(_ text: String) -> some View {
        Text(text)
            .font(.caption)
            .foregroundStyle(.tertiary)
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
                Menu {
                    Section("Set status") {
                        ForEach(PresenceStatus.allCases, id: \.self) { status in
                            Button {
                                Task { await store.setStatus(status) }
                            } label: {
                                Label {
                                    Text(store.myStatus == status ? "\(status.label) ✓" : status.label)
                                } icon: {
                                    Image(systemName: statusIcon(status))
                                }
                            }
                        }
                    }
                    Divider()
                    Button("Settings…", action: onSettings)
                    Button("Sign Out") {
                        Task { await store.signOut() }
                    }
                } label: {
                    HStack(spacing: 9) {
                        AvatarView(name: user.bestName, seed: user.id, status: store.myStatus, size: 32)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(user.bestName)
                                .font(.system(size: 13, weight: .semibold))
                                .lineLimit(1)
                            Text(store.myStatus == .online ? "Online" : store.myStatus.label)
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                        Spacer(minLength: 0)
                    }
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
            }
            ConnectionIndicator(state: store.connectionState)
            Button(action: onSettings) {
                Image(systemName: "gearshape")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.borderless)
            .help("Settings (⌘,)")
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
}

private struct ConnectionIndicator: View {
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
        case .connected: return Color(red: 0.24, green: 0.78, blue: 0.46)
        case .connecting, .reconnecting: return Color(red: 0.95, green: 0.70, blue: 0.22)
        case .disconnected: return Color.secondary.opacity(0.5)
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
    let channel: Channel
    @State private var hovering = false

    private var isSelected: Bool { store.selectedChannelID == channel.id }
    private var unread: Int { store.unreadCount(for: channel.id) }
    private var mentions: Int { store.mentionCount(for: channel.id) }
    private var name: String { store.displayName(for: channel) }

    var body: some View {
        Button {
            Task { await store.selectChannel(channel.id) }
        } label: {
            HStack(spacing: 8) {
                leadingIcon
                Text(name)
                    .font(.system(size: 13.5, weight: unread > 0 ? .semibold : .regular))
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .foregroundStyle(isSelected ? Color.white : (unread > 0 ? Color.primary : Color.primary.opacity(0.78)))
                if store.isMuted(channelId: channel.id) {
                    Image(systemName: "bell.slash.fill")
                        .font(.system(size: 9.5))
                        .foregroundStyle(isSelected ? Color.white.opacity(0.7) : Color.secondary)
                }
                Spacer(minLength: 4)
                if mentions > 0 {
                    UnreadBadge(count: mentions)
                } else if unread > 0 {
                    Circle()
                        .fill(isSelected ? Color.white : Color.primary.opacity(0.75))
                        .frame(width: 8, height: 8)
                }
                if store.isFavorite(channelId: channel.id) {
                    Image(systemName: "star.fill")
                        .font(.system(size: 8.5))
                        .foregroundStyle(isSelected ? Color.white.opacity(0.75) : Color.yellow.opacity(0.9))
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(isSelected ? DMTheme.accent.opacity(0.85) : (hovering ? Color.primary.opacity(0.07) : Color.clear))
            )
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
                size: 20
            )
        } else {
            Image(systemName: channel.isGroup ? "person.2.fill" : channel.symbolName)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(isSelected ? Color.white.opacity(0.9) : Color.secondary)
                .frame(width: 18)
        }
    }
}
