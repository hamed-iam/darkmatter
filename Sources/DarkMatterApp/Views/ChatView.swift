import DarkMatterCore
import SwiftUI

struct ChatView: View {
    @Environment(ChatStore.self) private var store
    @Environment(\.palette) private var palette
    @AppStorage(SettingsKeys.groupMessages) private var groupMessages = true
    @AppStorage(SettingsKeys.dateSeparators) private var dateSeparators = true
    @AppStorage(SettingsKeys.typingIndicators) private var typingIndicators = true
    let channel: Channel

    @State private var deleteTarget: Post?
    @State private var showSearch = false

    private var newestFirst: [Post] { store.posts(for: channel.id) }
    private var ordered: [Post] { newestFirst.reversed() }

    var body: some View {
        VStack(spacing: 0) {
            header
            separator
            messageList
            typingIndicator
            separator
            ComposerView(
                channelId: channel.id,
                rootId: "",
                draftKey: channel.id,
                placeholder: channel.isDirect ? "Message \(store.displayName(for: channel))" : "Message #\(channel.name)"
            )
            .id(channel.id)
        }
        .background(palette.chatBackground)
        .confirmationDialog(
            "Delete this message?",
            isPresented: Binding(get: { deleteTarget != nil }, set: { if !$0 { deleteTarget = nil } }),
            presenting: deleteTarget
        ) { post in
            Button("Delete", role: .destructive) {
                Task { await store.deletePost(postId: post.id) }
                deleteTarget = nil
            }
            Button("Cancel", role: .cancel) { deleteTarget = nil }
        } message: { _ in
            Text("This removes the message for everyone in the channel.")
        }
        .sheet(isPresented: $showSearch) {
            SearchView()
                .environment(store)
        }
    }

    private var separator: some View {
        Rectangle()
            .fill(palette.separator)
            .frame(height: 1)
    }

    // MARK: - Header

    private var header: some View {
        HStack(spacing: 10) {
            if channel.isDirectOrGroup, let other = channel.otherParticipantIDs(currentUserID: store.currentUserID ?? "").first, !channel.isGroup {
                let user = store.user(id: other)
                AvatarView(
                    name: user?.bestName ?? store.displayName(for: channel),
                    seed: other,
                    status: user != nil ? store.status(for: other) : nil,
                    size: 30,
                    ringColor: palette.headerBackground
                )
            } else {
                Image(systemName: channel.isGroup ? "person.2.fill" : channel.symbolName)
                    .dmFont(size: 13, weight: .semibold)
                    .foregroundStyle(palette.accent)
                    .frame(width: 28, height: 28)
                    .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(palette.accentSoft))
            }
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 6) {
                    Text(channel.isDirectOrGroup ? store.displayName(for: channel) : "#\(channel.name.isEmpty ? store.displayName(for: channel) : channel.name)")
                        .dmFont(size: 16, weight: .bold)
                        .foregroundStyle(palette.textPrimary)
                        .lineLimit(1)
                    if store.isMuted(channelId: channel.id) {
                        Image(systemName: "bell.slash.fill")
                            .dmFont(size: 10)
                            .foregroundStyle(palette.textSecondary)
                            .help("Muted")
                    }
                    if store.isFavorite(channelId: channel.id) {
                        Image(systemName: "star.fill")
                            .dmFont(size: 10)
                            .foregroundStyle(palette.away)
                            .help("Favorite")
                    }
                }
                if channel.isDirectOrGroup {
                    Text(store.status(for: channel.otherParticipantIDs(currentUserID: store.currentUserID ?? "").first ?? "").label)
                        .font(.caption)
                        .foregroundStyle(palette.textSecondary)
                } else if !channel.header.isEmpty {
                    Text(MessageText.plainText(from: channel.header, maxLength: 140).replacingOccurrences(of: "\n", with: " "))
                        .font(.caption)
                        .foregroundStyle(palette.textSecondary)
                        .lineLimit(1)
                } else if !channel.purpose.isEmpty {
                    Text(MessageText.plainText(from: channel.purpose, maxLength: 140).replacingOccurrences(of: "\n", with: " "))
                        .font(.caption)
                        .foregroundStyle(palette.textSecondary)
                        .lineLimit(1)
                }
            }
            Spacer()
            headerButton(symbol: "magnifyingglass", help: "Search this team’s messages (⌘⇧F)") {
                showSearch = true
            }
            headerButton(symbol: "arrow.clockwise", help: "Refresh (⌘R)") {
                Task { await store.refreshAll(initial: false) }
            }
            .disabled(store.isRefreshing)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(palette.headerBackground)
    }

    private func headerButton(symbol: String, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .dmFont(size: 13, weight: .semibold)
                .foregroundStyle(palette.textSecondary)
                .frame(width: 28, height: 28)
                .background(Circle().fill(palette.hoverFill))
        }
        .buttonStyle(.plain)
        .help(help)
    }

    // MARK: - Messages

    private var messageList: some View {
        let messages = ordered
        return ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    if store.hasMore(for: channel.id) {
                        HStack {
                            Spacer()
                            if store.isLoadingMore(for: channel.id) {
                                ProgressView().controlSize(.small)
                            } else {
                                Button("Load earlier messages") {
                                    Task { await store.loadMoreHistory(channelId: channel.id) }
                                }
                                .buttonStyle(.link)
                                .font(.caption)
                            }
                            Spacer()
                        }
                        .padding(.vertical, 8)
                    }

                    ForEach(Array(messages.enumerated()), id: \.element.id) { index, post in
                        let previous = index > 0 ? messages[index - 1] : nil
                        let newDay = previous.map { MessageGrouping.isDifferentDay($0.createAt, post.createAt) } ?? true
                        if dateSeparators && newDay && !post.isSystemMessage {
                            DateSeparatorView(milliseconds: post.createAt)
                        }
                        let grouped = groupMessages
                            && !newDay
                            && !post.isSystemMessage
                            && !(previous?.isSystemMessage ?? true)
                            && (previous.map { MessageGrouping.shouldGroup(previous: $0, current: post) } ?? false)
                        MessageRow(
                            post: post,
                            channel: channel,
                            isGrouped: grouped,
                            onReply: { Task { await store.openThread(rootId: post.rootId.isEmpty ? post.id : post.rootId) } },
                            onDelete: { deleteTarget = post }
                        )
                        .id(post.id)
                    }

                    Color.clear
                        .frame(height: 6)
                        .id("bottom-\(channel.id)")
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
            }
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
            .onAppear { scrollToBottom(proxy, animated: false) }
            .task(id: channel.id) {
                // Give the lazy stack a chance to materialise before jumping to the newest post.
                try? await Task.sleep(for: .milliseconds(30))
                scrollToBottom(proxy, animated: false)
            }
            .onChange(of: newestFirst.first?.id) { _, _ in
                withAnimation(.easeOut(duration: 0.18)) {
                    proxy.scrollTo("bottom-\(channel.id)", anchor: .bottom)
                }
            }
        }
    }

    private func scrollToBottom(_ proxy: ScrollViewProxy, animated: Bool) {
        let target = "bottom-\(channel.id)"
        if animated {
            withAnimation { proxy.scrollTo(target, anchor: .bottom) }
        } else {
            proxy.scrollTo(target, anchor: .bottom)
        }
    }

    @ViewBuilder
    private var typingIndicator: some View {
        let typing = store.typingUsers(in: channel.id)
        if typingIndicators, !typing.isEmpty {
            let names = typing.prefix(3).map { store.displayName(for: $0.userId) }
            let text: String = {
                if names.count == 1 { return "\(names[0]) is typing…" }
                return "\(names.joined(separator: ", ")) are typing…"
            }()
            HStack(spacing: 6) {
                Image(systemName: "ellipsis.bubble.fill")
                    .font(.caption)
                    .foregroundStyle(palette.accent)
                Text(text)
                    .font(.caption)
                    .foregroundStyle(palette.textSecondary)
                Spacer()
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 4)
        }
    }
}

struct DateSeparatorView: View {
    @Environment(\.palette) private var palette
    let milliseconds: Int64

    var body: some View {
        HStack(spacing: 10) {
            Rectangle().fill(palette.separator).frame(height: 1)
            Text(DMTime.day(milliseconds))
                .dmFont(size: 11, weight: .semibold)
                .foregroundStyle(palette.textSecondary)
                .fixedSize()
            Rectangle().fill(palette.separator).frame(height: 1)
        }
        .padding(.vertical, 12)
    }
}
