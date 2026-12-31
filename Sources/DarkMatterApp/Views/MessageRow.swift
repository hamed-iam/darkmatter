import AppKit
import DarkMatterCore
import SwiftUI

struct MessageRow: View {
    @Environment(ChatStore.self) private var store
    @Environment(\.palette) private var palette
    let post: Post
    let channel: Channel
    let isGrouped: Bool
    let onReply: () -> Void
    let onDelete: () -> Void

    @State private var hovering = false
    @State private var isEditing = false
    @State private var editText = ""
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
    }

    // MARK: - Normal

    private var normalRow: some View {
        HStack(alignment: .top, spacing: 10) {
            if isGrouped {
                Group {
                    if hovering {
                        Text(DMTime.time(post.createAt))
                            .font(.system(size: 10))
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
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(palette.textPrimary)
                        Text(DMTime.time(post.createAt))
                            .font(.system(size: 10.5))
                            .foregroundStyle(palette.textSecondary)
                        if post.wasEdited && !post.isPending {
                            Text("(edited)")
                                .font(.system(size: 10.5))
                                .foregroundStyle(palette.textTertiary)
                        }
                        if post.isPinned {
                            Image(systemName: "pin.fill")
                                .font(.system(size: 9))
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

                if !post.files.isEmpty {
                    attachments
                }

                pendingStatus

                if post.replyCount > 0 && !post.isPending {
                    Button(action: onReply) {
                        HStack(spacing: 5) {
                            Image(systemName: "bubble.left.and.bubble.right.fill")
                                .font(.system(size: 10))
                            Text(post.replyCount == 1 ? "1 reply" : "\(post.replyCount) replies")
                                .font(.system(size: 11.5, weight: .semibold))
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
        .padding(.vertical, isGrouped ? 2.5 : 6)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(hovering ? palette.hoverFill : Color.clear)
        )
        .overlay(alignment: .topTrailing) {
            if hovering && !post.isPending {
                hoverActions
                    .padding(.trailing, 8)
                    .offset(y: -10)
            }
        }
        .onHover { hovering = $0 }
        .contextMenu { contextMenuItems }
    }

    @ViewBuilder
    private var messageContent: some View {
        let dimmed = post.isPending && !isFailed
        if palette.messageStyle == .bubbles {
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
            .padding(.top, 1)
            .padding(.bottom, 2)
        } else {
            MarkdownMessageText(text: post.message, dimmed: dimmed, color: palette.textPrimary)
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
                        .font(.system(size: 12))
                        .foregroundStyle(palette.textSecondary)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(file.name)
                            .font(.system(size: 12.5, weight: .medium))
                            .lineLimit(1)
                        if !file.formattedSize.isEmpty {
                            Text(file.formattedSize)
                                .font(.system(size: 10.5))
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
                            .font(.system(size: 13))
                        Text("\(summary.userIds.count)")
                            .font(.system(size: 11, weight: .semibold))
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
            Menu {
                ForEach(EmojiCatalog.quickReactions, id: \.self) { emoji in
                    Button {
                        Task { await store.toggleReaction(postId: post.id, emojiName: emoji) }
                    } label: {
                        Text("\(EmojiCatalog.emoji(for: emoji) ?? "") \(EmojiCatalog.displayName(for: emoji))")
                    }
                }
            } label: {
                Image(systemName: "face.smiling")
                    .font(.system(size: 13))
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .help("React")

            if !post.isReply {
                actionButton("bubble.left", help: "Reply in thread", action: onReply)
            }
            Button {
                isEditing = true
                editText = post.message
                DispatchQueue.main.async { editFocused = true }
            } label: {
                Image(systemName: "pencil").font(.system(size: 13))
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
                Image(systemName: "doc.on.doc").font(.system(size: 13))
            }
            .buttonStyle(.borderless)
            .help("Copy text")

            Button(role: .destructive, action: onDelete) {
                Image(systemName: "trash").font(.system(size: 13))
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
            Image(systemName: symbol).font(.system(size: 13))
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
            ForEach(EmojiCatalog.quickReactions, id: \.self) { emoji in
                Button("React \(EmojiCatalog.emoji(for: emoji) ?? emoji)") {
                    Task { await store.toggleReaction(postId: post.id, emojiName: emoji) }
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
        }
    }

    // MARK: - Editing

    private var editingRow: some View {
        HStack(alignment: .top, spacing: 10) {
            AvatarView(name: authorName, seed: post.userId, size: 36, ringColor: palette.chatBackground)
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Text(authorName)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(palette.textPrimary)
                    Text("Editing")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(palette.accent)
                }
                TextField("Message", text: $editText, axis: .vertical)
                    .textFieldStyle(.plain)
                    .foregroundStyle(palette.textPrimary)
                    .font(.system(size: 13.5))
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
                .font(.system(size: 11))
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
        let expanded = EmojiCatalog.replacingShortcodes(in: text)
        let attributed = try? AttributedString(
            markdown: expanded,
            options: AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        )
        Group {
            if let attributed {
                Text(attributed)
            } else {
                Text(expanded)
            }
        }
        .font(.system(size: 14))
        .foregroundStyle(resolvedColor)
        .lineSpacing(3)
        .fixedSize(horizontal: false, vertical: true)
        .textSelection(.enabled)
        .frame(maxWidth: fillWidth ? .infinity : nil, alignment: .leading)
    }
}

private extension ChatStore {
    func user(forPost post: Post) -> Bool {
        post.userId != currentUserID && users[post.userId] != nil
    }
}
