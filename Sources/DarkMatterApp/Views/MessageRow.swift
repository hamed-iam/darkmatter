import AppKit
import DarkMatterCore
import SwiftUI

struct MessageRow: View {
    @Environment(ChatStore.self) private var store
    @EnvironmentObject private var aiSettings: AISettingsStore
    @EnvironmentObject private var aiBots: AIBotStore
    @Environment(\.palette) private var palette
    @Environment(\.dmDensity) private var density
    @AppStorage(SettingsKeys.linkPreviews) private var showLinkPreviews = true
    let post: Post
    let channel: Channel
    let isGrouped: Bool
    let onReply: () -> Void
    let onDelete: () -> Void

    @State private var hovering = false
    @State private var showReactionPicker = false
    @State private var isEditing = false
    @State private var editText = ""
    @State private var aiRequest: AIMessageRequest?
    @FocusState private var editFocused: Bool

    private var authorName: String { store.displayName(for: post.userId) }
    private var isOwn: Bool { post.userId == store.currentUserID }
    private var isFailed: Bool { post.didFailToSend }

    private var bubbleFill: Color { isOwn ? palette.outgoingBubble : palette.incomingBubble }
    private var bubbleText: Color { isOwn ? palette.outgoingBubbleText : palette.incomingBubbleText }

    var body: some View {
        Group {
            if post.isSystemMessage {
                systemRow
            } else if isEditing {
                editingRow
            } else {
                normalRow
            }
        }
        .sheet(item: $aiRequest) { request in
            AIMessageResultView(request: request)
        }
    }

    // MARK: - Normal

    private var normalRow: some View {
        HStack(alignment: .top, spacing: 10) {
            if isGrouped {
                Group {
                    if hovering {
                        Text(DMTime.time(post.createAt))
                            .dmFont(size: 10)
                            .foregroundStyle(palette.textTertiary)
                    } else {
                        Color.clear
                    }
                }
                .frame(width: 36, alignment: .trailing)
                .padding(.top, 2)
            } else {
                AvatarView(
                    name: authorName,
                    seed: post.userId,
                    status: store.user(forPost: post) ? store.status(for: post.userId) : nil,
                    size: 36,
                    ringColor: palette.chatBackground
                )
            }

            VStack(alignment: .leading, spacing: 4) {
                if !isGrouped {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(authorName)
                            .dmFont(size: 14, weight: .semibold)
                            .foregroundStyle(palette.textPrimary)
                        Text(DMTime.time(post.createAt))
                            .dmFont(size: 10.5)
                            .foregroundStyle(palette.textSecondary)
                        if post.wasEdited && !post.isPending {
                            Text("(edited)")
                                .dmFont(size: 10.5)
                                .foregroundStyle(palette.textTertiary)
                        }
                        if post.isPinned {
                            Image(systemName: "pin.fill")
                                .dmFont(size: 9)
                                .foregroundStyle(palette.away)
                                .help("Pinned")
                        }
                    }
                }

                if post.message.isEmpty && !post.files.isEmpty {
                    EmptyView()
                } else {
                    messageContent
                }


                if let priority = post.messagePriority, priority != .standard {

                    HStack(spacing: 4) {

                        Image(systemName: priority.symbolName)

                            .dmFont(size: 9)

                        Text("\(priority.title) priority")

                            .dmFont(size: 9.5, weight: .semibold)

                    }

                    .foregroundStyle(palette.mention)

                    .padding(.horizontal, 7)

                    .padding(.vertical, 2)

                    .background(Capsule().fill(palette.mention.opacity(0.12)))

                }

                if !post.files.isEmpty {
                    attachments
                }

                pendingStatus

                if post.replyCount > 0 && !post.isPending {
                    Button(action: onReply) {
                        HStack(spacing: 5) {
                            Image(systemName: "bubble.left.and.bubble.right.fill")
                                .dmFont(size: 10)
                            Text(post.replyCount == 1 ? "1 reply" : "\(post.replyCount) replies")
                                .dmFont(size: 11.5, weight: .semibold)
                        }
                        .foregroundStyle(palette.accent)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(palette.replyBackground))
                    }
                    .buttonStyle(.plain)
                    .help("Open thread")
                }

                if !reactionSummaries.isEmpty {
                    reactionsBar
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 6)
        .padding(.vertical, density == .compact ? (isGrouped ? 1.5 : 3.5) : (isGrouped ? 2.5 : 6))
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(hovering ? palette.hoverFill : Color.clear)
        )
        .overlay(alignment: .topTrailing) {
            if (hovering || showReactionPicker) && !post.isPending {
                hoverActions
                    .padding(.trailing, 8)
                    .offset(y: -10)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture {
            guard !post.isPending else { return }
            onReply()
        }
        .onHover { hovering = $0 }
        .contextMenu { contextMenuItems }
    }

    @ViewBuilder
    private var messageContent: some View {
        let dimmed = post.isPending && !isFailed
        if palette.messageStyle == .bubbles {
            VStack(alignment: isOwn ? .trailing : .leading, spacing: 4) {
                HStack(alignment: .bottom, spacing: 0) {
                    if isOwn { Spacer(minLength: 44) }
                    MarkdownMessageText(
                        text: post.message,
                        dimmed: dimmed,
                        color: bubbleText,
                        fillWidth: false
                    )
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(
                        RoundedRectangle(cornerRadius: palette.bubbleCornerRadius, style: .continuous)
                            .fill(bubbleFill)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: palette.bubbleCornerRadius, style: .continuous)
                            .strokeBorder(isOwn ? Color.clear : palette.border.opacity(0.5), lineWidth: 1)
                    )
                    .shadow(color: palette.shadow.opacity(0.35), radius: 1.5, y: 1)
                    if !isOwn { Spacer(minLength: 44) }
                }
                if showLinkPreviews, let url = LinkPreviewExtractor.firstURL(in: post.message) {
                    LinkPreviewCard(url: url, alignTrailing: isOwn)
                }
            }
            .padding(.top, 1)
            .padding(.bottom, 2)
        } else {
            VStack(alignment: .leading, spacing: 4) {
                MarkdownMessageText(text: post.message, dimmed: dimmed, color: palette.textPrimary)
                if showLinkPreviews, let url = LinkPreviewExtractor.firstURL(in: post.message) {
                    LinkPreviewCard(url: url)
                }
            }
        }
    }

    @ViewBuilder
    private var pendingStatus: some View {
        if post.isPending {
            if isFailed {
                HStack(spacing: 8) {
                    Label("Failed to send", systemImage: "exclamationmark.triangle.fill")
                        .font(.caption)
                        .foregroundStyle(palette.dnd)
                    Button("Retry") {
                        Task { await store.retrySend(postId: post.id) }
                    }
                    .buttonStyle(.link)
                    .font(.caption)
                    Button("Discard") {
                        store.discardPending(postId: post.id)
                    }
                    .buttonStyle(.link)
                    .font(.caption)
                }
            } else {
                Label("Sending…", systemImage: "clock")
                    .font(.caption)
                    .foregroundStyle(palette.textSecondary)
            }
        }
    }

    private var attachments: some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(post.files) { file in
                HStack(spacing: 8) {
                    Image(systemName: file.isImage ? "photo" : "doc")
                        .dmFont(size: 12)
                        .foregroundStyle(palette.textSecondary)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(file.name)
                            .dmFont(size: 12.5, weight: .medium)
                            .lineLimit(1)
                        if !file.formattedSize.isEmpty {
                            Text(file.formattedSize)
                                .dmFont(size: 10.5)
                                .foregroundStyle(palette.textSecondary)
                        }
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(palette.hoverFill))
            }
        }
    }

    // MARK: - Reactions

    private var reactionSummaries: [ReactionSummary] {
        var order: [String] = []
        var users: [String: [String]] = [:]
        for reaction in post.metadata?.reactions ?? [] {
            if users[reaction.emojiName] == nil { order.append(reaction.emojiName) }
            users[reaction.emojiName, default: []].append(reaction.userId)
        }
        return order.map { ReactionSummary(emoji: $0, userIds: users[$0] ?? []) }
    }

    private var reactionsBar: some View {
        FlowLayout(spacing: 5, lineSpacing: 5) {
            ForEach(reactionSummaries) { summary in
                let mine = summary.userIds.contains(store.currentUserID ?? "")
                Button {
                    Task { await store.toggleReaction(postId: post.id, emojiName: summary.emoji) }
                } label: {
                    HStack(spacing: 4) {
                        Text(EmojiCatalog.emoji(for: summary.emoji) ?? ":\(summary.emoji):")
                            .dmFont(size: 13)
                        Text("\(summary.userIds.count)")
                            .dmFont(size: 11, weight: .semibold)
                            .foregroundStyle(mine ? palette.accent : palette.textSecondary)
                    }
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(mine ? palette.reactionMineBackground : palette.reactionBackground)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .stroke(mine ? palette.accentBorder : Color.clear, lineWidth: 1)
                    )
                }
                .buttonStyle(.plain)
                .help(summary.userIds.map { store.displayName(for: $0) }.joined(separator: ", "))
            }
        }
        .padding(.top, 1)
    }

    // MARK: - Hover actions

    private var hoverActions: some View {
        HStack(spacing: 1) {
            if showAIActions {
                Menu {
                    aiMenuContents
                } label: {
                    Image(systemName: "sparkles")
                        .dmFont(size: 13)
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .help("AI actions")
                .accessibilityLabel("AI actions")
            }

            Button {
                showReactionPicker.toggle()
            } label: {
                Image(systemName: "face.smiling")
                    .dmFont(size: 13)
            }
            .buttonStyle(.borderless)
            .fixedSize()
            .help("React")
            .accessibilityLabel("Add reaction")
            .popover(isPresented: $showReactionPicker, arrowEdge: .top) {
                ReactionPickerView { emoji in
                    showReactionPicker = false
                    Task { await store.toggleReaction(postId: post.id, emojiName: emoji) }
                }
                .environment(\.palette, palette)
            }

            if !post.isReply {
                actionButton("bubble.left", help: "Reply in thread", action: onReply)
            }
            Button {
                isEditing = true
                editText = post.message
                DispatchQueue.main.async { editFocused = true }
            } label: {
                Image(systemName: "pencil").dmFont(size: 13)
            }
            .buttonStyle(.borderless)
            .help("Edit message")
            .opacity(isOwn ? 1 : 0)
            .disabled(!isOwn)

            Button {
                let pasteboard = NSPasteboard.general
                pasteboard.clearContents()
                pasteboard.setString(post.message, forType: .string)
            } label: {
                Image(systemName: "doc.on.doc").dmFont(size: 13)
            }
            .buttonStyle(.borderless)
            .help("Copy text")

            Button(role: .destructive, action: onDelete) {
                Image(systemName: "trash").dmFont(size: 13)
            }
            .buttonStyle(.borderless)
            .help("Delete message")
            .opacity(isOwn ? 1 : 0)
            .disabled(!isOwn)
        }
        .foregroundStyle(palette.textSecondary)
        .padding(.horizontal, 7)
        .padding(.vertical, 4)
        .background(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(palette.panelBackground)
                .shadow(color: palette.shadow, radius: 5, y: 2)
        )
        .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(palette.border, lineWidth: 1))
    }

    private func actionButton(_ symbol: String, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).dmFont(size: 13)
        }
        .buttonStyle(.borderless)
        .help(help)
    }

    @ViewBuilder
    private var contextMenuItems: some View {
        if !post.isPending {
            if !post.isReply {
                Button("Reply in Thread", action: onReply)
            }
            Menu("React with Emoji") {
                ForEach(EmojiCatalog.reactionChoices, id: \.self) { emoji in
                    Button(EmojiCatalog.emoji(for: emoji) ?? ":\(emoji):") {
                        Task { await store.toggleReaction(postId: post.id, emojiName: emoji) }
                    }
                }
            }
            Divider()
            Button("Copy Text") {
                let pasteboard = NSPasteboard.general
                pasteboard.clearContents()
                pasteboard.setString(post.message, forType: .string)
            }
            if isOwn {
                Button("Edit Message") {
                    isEditing = true
                    editText = post.message
                    DispatchQueue.main.async { editFocused = true }
                }
                Button("Delete Message", role: .destructive, action: onDelete)
            }
            if showAIActions {
                Divider()
                aiMenuContents
            }
        }
    }

    // MARK: - AI actions

    private var enabledMessageActions: [AIMessageAction] {
        AIMessageAction.allCases.filter { aiSettings.isMessageActionEnabled($0) }
    }

    private var availableAIBots: [AIBot] {
        aiBots.availableBots(using: aiSettings)
    }

    private var showAIActions: Bool {
        guard aiSettings.messageActionsEnabled, aiSettings.hasAnyReadyProvider else { return false }
        return !enabledMessageActions.isEmpty || !availableAIBots.isEmpty
    }

    @ViewBuilder
    private var aiMenuContents: some View {
        ForEach(enabledMessageActions) { action in
            Button {
                presentAI(action)
            } label: {
                Label(action.title, systemImage: action.symbolName)
            }
        }
        if !availableAIBots.isEmpty {
            if !enabledMessageActions.isEmpty { Divider() }
            ForEach(availableAIBots) { bot in
                Button {
                    shareWithBot(bot)
                } label: {
                    Label("Send to \(bot.displayName)", systemImage: "paperplane")
                }
            }
        }
    }

    private func conversationContext() -> [String] {
        let posts = store.posts(for: channel.id)
            .filter { !$0.isSystemMessage && !$0.message.isEmpty }
            .suffix(12)
        return posts.map { post in
            "\(store.displayName(for: post.userId)): \(post.message)"
        }
    }

    private func presentAI(_ action: AIMessageAction) {
        aiRequest = AIMessageRequest(
            action: action,
            messageText: post.message,
            author: authorName,
            channelName: channel.displayName,
            conversation: conversationContext()
        )
    }

    private func shareWithBot(_ bot: AIBot) {
        let content = post.message
        let context = conversationContext()
        Task {
            await aiBots.shareMessage(content, with: bot.id, settings: aiSettings, context: context)
        }
    }

    // MARK: - Editing

    private var editingRow: some View {
        HStack(alignment: .top, spacing: 10) {
            AvatarView(name: authorName, seed: post.userId, size: 36, ringColor: palette.chatBackground)
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Text(authorName)
                        .dmFont(size: 14, weight: .semibold)
                        .foregroundStyle(palette.textPrimary)
                    Text("Editing")
                        .dmFont(size: 10.5, weight: .medium)
                        .foregroundStyle(palette.accent)
                }
                TextField("Message", text: $editText, axis: .vertical)
                    .textFieldStyle(.plain)
                    .foregroundStyle(palette.textPrimary)
                    .dmFont(size: 13.5)
                    .lineLimit(1...10)
                    .focused($editFocused)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 7)
                    .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(palette.surface))
                    .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(palette.accent.opacity(0.65), lineWidth: 1))
                HStack(spacing: 8) {
                    Button("Cancel") {
                        isEditing = false
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    Button("Save") {
                        let message = editText
                        isEditing = false
                        Task { await store.editPost(postId: post.id, message: message) }
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                    .tint(palette.accent)
                    .foregroundStyle(palette.onAccent)
                    .disabled(editText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 5)
    }

    // MARK: - System messages

    private var systemRow: some View {
        HStack(spacing: 8) {
            Image(systemName: "info.circle")
                .dmFont(size: 11)
            MarkdownMessageText(text: post.message, dimmed: true)
        }
        .font(.caption)
        .foregroundStyle(palette.textSecondary)
        .frame(maxWidth: .infinity, alignment: .center)
        .padding(.vertical, 6)
        .padding(.horizontal, 24)
    }
}

private struct ReactionSummary: Identifiable {
    let emoji: String
    let userIds: [String]
    var id: String { emoji }
}

/// Renders message markdown with emoji shortcodes expanded. Falls back to plain text if the
/// markdown parser cannot handle the input.
struct MarkdownMessageText: View {
    @AppStorage(SettingsKeys.renderMarkdown) private var renderMarkdown = true
    @AppStorage(SettingsKeys.expandEmoji) private var expandEmoji = true
    let text: String
    var dimmed: Bool = false
    var color: Color? = nil
    var fillWidth: Bool = true

    private var resolvedColor: Color {
        if let color {
            return color.opacity(dimmed ? 0.62 : 1)
        }
        return dimmed ? Color.secondary : Color.primary
    }

    var body: some View {
        let expanded = expandEmoji ? EmojiCatalog.replacingShortcodes(in: text) : text
        if renderMarkdown {
            RichMarkdownView(text: expanded, color: resolvedColor, fillWidth: fillWidth, expandShortcodes: false)
        } else {
            Text(expanded)
                .dmFont(size: 14)
                .foregroundStyle(resolvedColor)
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
                .frame(maxWidth: fillWidth ? .infinity : nil, alignment: .leading)
        }
    }
}

private extension ChatStore {
    func user(forPost post: Post) -> Bool {
        post.userId != currentUserID && users[post.userId] != nil
    }
}


// MARK: - Link previews

enum LinkPreviewExtractor {
    static func firstURL(in text: String) -> URL? {
        guard let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue) else {
            return nil
        }
        let range = NSRange(text.startIndex..., in: text)
        return detector.firstMatch(in: text, options: [], range: range)?.url
    }
}

struct LinkPreviewCard: View {
    @Environment(\.palette) private var palette
    let url: URL
    var alignTrailing = false

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "link")
                .dmFont(size: 11, weight: .semibold)
                .foregroundStyle(palette.accent)
            VStack(alignment: .leading, spacing: 1) {
                Text(url.host ?? url.absoluteString)
                    .dmFont(size: 11.5, weight: .semibold)
                    .foregroundStyle(palette.textPrimary)
                    .lineLimit(1)
                Text(url.absoluteString)
                    .dmFont(size: 10.5)
                    .foregroundStyle(palette.textSecondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            Spacer(minLength: 4)
            Button("Open") { NSWorkspace.shared.open(url) }
                .buttonStyle(.link)
                .dmFont(size: 11, weight: .medium)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 6)
        .frame(maxWidth: 340, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: max(6, palette.cornerRadius - 2), style: .continuous)
                .fill(palette.surface)
        )
        .overlay(
            RoundedRectangle(cornerRadius: max(6, palette.cornerRadius - 2), style: .continuous)
                .strokeBorder(palette.border, lineWidth: 1)
        )
        .frame(maxWidth: .infinity, alignment: alignTrailing ? .trailing : .leading)
    }
}
