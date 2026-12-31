import DarkMatterCore
import SwiftUI

struct ThreadView: View {
    @Environment(ChatStore.self) private var store
    @Environment(\.palette) private var palette
    let channel: Channel
    let rootID: String

    @State private var deleteTarget: Post?

    private var messages: [Post] { store.threadPosts.reversed() }

    var body: some View {
        VStack(spacing: 0) {
            header
            separator
            content
            separator
            ComposerView(
                channelId: channel.id,
                rootId: rootID,
                draftKey: "thread:\(rootID)",
                placeholder: "Reply to thread…"
            )
            .id(rootID)
        }
        .background {
            ZStack {
                palette.threadBackground
                ThemeBackdropView(
                    kind: palette.backdropKind,
                    tint: palette.backdropTint,
                    opacity: palette.backdropOpacity * 0.8,
                    isDark: palette.isDark,
                    allowsAnimation: true
                )
            }
        }
        .confirmationDialog(
            "Delete this reply?",
            isPresented: Binding(get: { deleteTarget != nil }, set: { if !$0 { deleteTarget = nil } }),
            presenting: deleteTarget
        ) { post in
            Button("Delete", role: .destructive) {
                Task { await store.deletePost(postId: post.id) }
                deleteTarget = nil
            }
            Button("Cancel", role: .cancel) { deleteTarget = nil }
        } message: { _ in
            Text("This removes the reply for everyone in the thread.")
        }
    }

    private var separator: some View {
        Rectangle()
            .fill(palette.separator)
            .frame(height: 1)
    }

    private var header: some View {
        HStack(spacing: 8) {
            Image(systemName: "bubble.left.and.bubble.right.fill")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(palette.accent)
            VStack(alignment: .leading, spacing: 1) {
                Text("Thread")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(palette.textPrimary)
                Text(channel.isDirectOrGroup ? store.displayName(for: channel) : "#\(channel.name)")
                    .font(.system(size: 11))
                    .foregroundStyle(palette.textSecondary)
            }
            Spacer()
            Button {
                store.closeThread()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(palette.textSecondary)
                    .frame(width: 24, height: 24)
                    .background(Circle().fill(palette.hoverFill))
            }
            .buttonStyle(.plain)
            .help("Close thread")
            .accessibilityLabel("Close thread")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(palette.headerBackground)
    }

    @ViewBuilder
    private var content: some View {
        if store.isLoadingThread && store.threadPosts.isEmpty {
            VStack(spacing: 10) {
                ProgressView()
                Text("Loading thread…")
                    .font(.caption)
                    .foregroundStyle(palette.textSecondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            let items = messages
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ForEach(Array(items.enumerated()), id: \.element.id) { index, post in
                            let previous = index > 0 ? items[index - 1] : nil
                            let newDay = previous.map { MessageGrouping.isDifferentDay($0.createAt, post.createAt) } ?? true
                            if newDay && !post.isSystemMessage {
                                DateSeparatorView(milliseconds: post.createAt)
                            }
                            let grouped = !newDay
                                && index > 1
                                && !post.isSystemMessage
                                && !(previous?.isSystemMessage ?? true)
                                && (previous.map { MessageGrouping.shouldGroup(previous: $0, current: post) } ?? false)
                            MessageRow(
                                post: post,
                                channel: channel,
                                isGrouped: grouped,
                                onReply: {},
                                onDelete: { deleteTarget = post }
                            )
                            .id(post.id)
                        }
                        Color.clear.frame(height: 6).id("thread-bottom")
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 6)
                }
                .onAppear { proxy.scrollTo("thread-bottom", anchor: .bottom) }
                .onChange(of: items.last?.id) { _, _ in
                    withAnimation(.easeOut(duration: 0.18)) {
                        proxy.scrollTo("thread-bottom", anchor: .bottom)
                    }
                }
                .onChange(of: items.count) { _, _ in
                    proxy.scrollTo("thread-bottom", anchor: .bottom)
                }
            }
        }
    }
}
