import AppKit
import DarkMatterCore
import SwiftUI

/// Cmd+K command palette: search channels and people, move with the arrow keys, and open
/// the selected result with Return. Choosing a person lands you in the direct message with
/// the composer already focused so you can start typing immediately.
struct QuickSwitcherView: View {
    @Environment(ChatStore.self) private var store
    @Environment(\.palette) private var palette
    @EnvironmentObject private var aiBots: AIBotStore
    @AppStorage(SettingsKeys.showChannelIcons) private var showChannelIcons = true
    @AppStorage(SettingsKeys.showUnreadIndicators) private var showUnreadIndicators = true
    @Binding var isPresented: Bool

    @State private var query = ""
    @State private var selectedIndex = 0
    @State private var actionError: String?
    @State private var keyMonitor: Any?
    @FocusState private var focused: Bool

    private enum Item: Identifiable {
        case person(User)
        case channel(Channel)

        var id: String {
            switch self {
            case .person(let user): return "person-\(user.id)"
            case .channel(let channel): return "channel-\(channel.id)"
            }
        }
    }

    private var teamID: String { store.selectedTeamID ?? "" }
    private var trimmedQuery: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var normalizedQuery: String { trimmedQuery.lowercased() }

    private var channels: [Channel] {
        let all = store.sortedChannels(for: teamID)
        let filtered: [Channel]
        if trimmedQuery.isEmpty {
            filtered = all
        } else {
            filtered = all.filter { channel in
                channel.displayName.localizedCaseInsensitiveContains(trimmedQuery)
                    || channel.name.localizedCaseInsensitiveContains(trimmedQuery)
                    || channel.purpose.localizedCaseInsensitiveContains(trimmedQuery)
            }
        }
        return Array(filtered.prefix(40))
    }

    private var people: [User] {
        guard !trimmedQuery.isEmpty else { return [] }
        let currentID = store.currentUserID ?? ""
        let directory = store.teamUsers[teamID] ?? []
        let candidates = directory.isEmpty ? Array(store.users.values) : directory
        let unique = Dictionary(candidates.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first }).values
        return unique
            .filter { user in
                guard user.id != currentID, !user.isBot else { return false }
                return user.bestName.localizedCaseInsensitiveContains(trimmedQuery)
                    || user.username.localizedCaseInsensitiveContains(trimmedQuery)
            }
            .sorted { $0.bestName.localizedCaseInsensitiveCompare($1.bestName) == .orderedAscending }
            .prefix(40)
            .map { $0 }
    }

    private var items: [Item] {
        people.map(Item.person) + channels.map(Item.channel)
    }

    var body: some View {
        ZStack {
            palette.scrim
                .ignoresSafeArea()
                .onTapGesture { close() }

            VStack(spacing: 0) {
                searchBar
                Rectangle().fill(palette.separator).frame(height: 1)
                results
            }
            .frame(width: 560)
            .background(palette.panelBackground)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(palette.border, lineWidth: 1)
            )
            .shadow(color: palette.shadow, radius: 28, y: 14)
            .padding(.top, 88)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .onAppear {
            focused = true
            DispatchQueue.main.async { focused = true }
            installKeyMonitor()
        }
        .onDisappear { removeKeyMonitor() }
        .task {
            try? await Task.sleep(for: .milliseconds(60))
            if !Task.isCancelled { focused = true }
        }
        .onExitCommand { close() }
    }

    private var searchBar: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .dmFont(size: 16, weight: .medium)
                .foregroundStyle(palette.accent)
            TextField("Search people and channels…", text: $query)
                .textFieldStyle(.plain)
                .foregroundStyle(palette.textPrimary)
                .dmFont(size: 17)
                .focused($focused)
                .onSubmit { activateSelection() }
            if !query.isEmpty {
                Button {
                    query = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .dmFont(size: 13)
                        .foregroundStyle(palette.textTertiary)
                }
                .buttonStyle(.plain)
                .help("Clear search")
            }
            Text("esc")
                .dmFont(size: 10.5, weight: .medium)
                .foregroundStyle(palette.textTertiary)
                .padding(.horizontal, 6)
                .padding(.vertical, 3)
                .background(RoundedRectangle(cornerRadius: 5, style: .continuous).fill(palette.hoverFill))
                .onTapGesture { close() }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
    }

    @ViewBuilder
    private var results: some View {
        if let actionError {
            HStack(spacing: 8) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(palette.mention)
                Text(actionError)
                    .dmFont(size: 12)
                    .foregroundStyle(palette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(palette.mention.opacity(0.08))
        }

        if items.isEmpty {
            VStack(spacing: 8) {
                Image(systemName: trimmedQuery.isEmpty ? "tray" : "magnifyingglass")
                    .dmFont(size: 22)
                    .foregroundStyle(palette.textTertiary)
                Text(trimmedQuery.isEmpty ? "No channels or people to show" : "No matching people or channels")
                    .dmFont(size: 13.5, weight: .medium)
                    .foregroundStyle(palette.textPrimary)
                if !trimmedQuery.isEmpty {
                    Text("Try a different name or username.")
                        .dmFont(size: 11.5)
                        .foregroundStyle(palette.textSecondary)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 40)
        } else {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 2) {
                        if !people.isEmpty {
                            sectionHeader("People")
                            ForEach(Array(people.enumerated()), id: \.element.id) { index, user in
                                personRow(user, index: index)
                                    .id(Item.person(user).id)
                            }
                        }
                        if !channels.isEmpty {
                            sectionHeader("Channels")
                            ForEach(Array(channels.enumerated()), id: \.element.id) { index, channel in
                                channelRow(channel, index: people.count + index)
                                    .id(Item.channel(channel).id)
                            }
                        }
                    }
                    .padding(8)
                }
                .frame(maxHeight: 360)
                .onChange(of: selectedIndex) { _, newValue in
                    guard items.indices.contains(newValue) else { return }
                    withAnimation(.easeOut(duration: 0.1)) {
                        proxy.scrollTo(items[newValue].id, anchor: .center)
                    }
                }
                .onChange(of: query) { _, _ in
                    selectedIndex = 0
                    actionError = nil
                    if let first = items.first {
                        proxy.scrollTo(first.id, anchor: .top)
                    }
                }
            }
        }
    }

    private func sectionHeader(_ title: String) -> some View {
        Text(title.uppercased())
            .dmFont(size: 10, weight: .bold)
            .tracking(0.6)
            .foregroundStyle(palette.textTertiary)
            .padding(.horizontal, 10)
            .padding(.top, 6)
            .padding(.bottom, 2)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func personRow(_ user: User, index: Int) -> some View {
        let isSelected = index == selectedIndex
        let existing = existingDirectChannel(for: user) != nil
        return Button {
            openPerson(user)
        } label: {
            HStack(spacing: 10) {
                AvatarView(
                    name: user.bestName,
                    seed: user.id,
                    status: store.status(for: user.id),
                    size: 28
                )
                VStack(alignment: .leading, spacing: 1) {
                    Text(user.bestName)
                        .dmFont(size: 14, weight: .medium)
                        .foregroundStyle(palette.textPrimary)
                        .lineLimit(1)
                    Text("@\(user.username)")
                        .dmFont(size: 11)
                        .foregroundStyle(palette.textSecondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 6)
                Text(existing ? "Direct message" : "New message")
                    .dmFont(size: 10.5, weight: .medium)
                    .foregroundStyle(existing ? palette.textSecondary : palette.accentText)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(
                        Capsule().fill(existing ? palette.hoverFill : palette.accentSoft)
                    )
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(isSelected ? palette.accentSoft : Color.clear)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .strokeBorder(isSelected ? palette.accent.opacity(0.45) : Color.clear, lineWidth: 1)
            )
            .contentShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            if hovering { selectedIndex = index }
        }
    }

    private func channelRow(_ channel: Channel, index: Int) -> some View {
        let isSelected = index == selectedIndex
        let unread = store.unreadCount(for: channel.id)
        let mentions = store.mentionCount(for: channel.id)
        return Button {
            openChannel(channel)
        } label: {
            HStack(spacing: 10) {
                if showChannelIcons {
                    ChannelIcon(channel: channel, currentUserID: store.currentUserID)
                }
                VStack(alignment: .leading, spacing: 1) {
                    Text(store.displayName(for: channel))
                        .dmFont(size: 14, weight: .medium)
                        .foregroundStyle(palette.textPrimary)
                        .lineLimit(1)
                    if !channel.isDirectOrGroup,
                       let purpose = readablePurpose(for: channel) {
                        Text(purpose)
                            .dmFont(size: 11)
                            .foregroundStyle(palette.textSecondary)
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: 6)
                Text(channel.kindLabel)
                    .dmFont(size: 10.5)
                    .foregroundStyle(palette.textTertiary)
                if showUnreadIndicators && unread > 0 {
                    UnreadBadge(count: mentions > 0 ? mentions : unread)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(isSelected ? palette.accentSoft : Color.clear)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .strokeBorder(isSelected ? palette.accent.opacity(0.45) : Color.clear, lineWidth: 1)
            )
            .contentShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            if hovering { selectedIndex = index }
        }
    }

    private func readablePurpose(for channel: Channel) -> String? {
        let raw = channel.purpose.isEmpty ? channel.header : channel.purpose
        let plain = MessageText.plainText(from: raw, maxLength: 72)
        return plain.isEmpty ? nil : plain
    }

    private func existingDirectChannel(for user: User) -> Channel? {
        guard let currentID = store.currentUserID else { return nil }
        return store.channelsByTeam.values
            .flatMap { $0 }
            .first { channel in
                channel.isDirect
                    && channel.participantIDs.contains(currentID)
                    && channel.participantIDs.contains(user.id)
            }
    }

    private func installKeyMonitor() {
        guard keyMonitor == nil else { return }
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            guard isPresented else { return event }
            switch event.keyCode {
            case 125: // Down arrow
                moveSelection(1)
                return nil
            case 126: // Up arrow
                moveSelection(-1)
                return nil
            case 36, 76: // Return / keypad Enter
                activateSelection()
                return nil
            case 53: // Escape
                close()
                return nil
            default:
                return event
            }
        }
    }

    private func removeKeyMonitor() {
        if let keyMonitor {
            NSEvent.removeMonitor(keyMonitor)
            self.keyMonitor = nil
        }
    }

    private func moveSelection(_ delta: Int) {
        let count = items.count
        guard count > 0 else { return }
        selectedIndex = (selectedIndex + delta + count) % count
    }

    private func activateSelection() {
        guard items.indices.contains(selectedIndex) else { return }
        switch items[selectedIndex] {
        case .person(let user): openPerson(user)
        case .channel(let channel): openChannel(channel)
        }
    }

    private func openChannel(_ channel: Channel) {
        removeKeyMonitor()
        isPresented = false
        aiBots.selectedBotID = nil
        Task { await store.selectChannel(channel.id) }
    }

    private func openPerson(_ user: User) {
        guard store.currentUserID != nil else { return }
        Task {
            do {
                let channel = try await store.openDirectMessage(with: user.id)
                if channel.participantIDs.isEmpty {
                    // Should not happen for server-created DMs, but keep the UX useful.
                    actionError = "Could not open a conversation with \(user.bestName)."
                    return
                }
                removeKeyMonitor()
                isPresented = false
                aiBots.selectedBotID = nil
                await store.selectChannel(channel.id)
                store.requestComposerFocus(channelId: channel.id)
                NotificationCenter.default.post(name: .dmFocusComposer, object: channel.id)
            } catch {
                actionError = error.localizedDescription
            }
        }
    }

    private func close() {
        removeKeyMonitor()
        isPresented = false
    }
}
