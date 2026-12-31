import DarkMatterCore
import SwiftUI

/// Message composer shared by channel view and thread panel. Backed by `ChatStore` drafts so
/// unsent text survives channel switches and app restarts (drafts are cached).
struct ComposerView: View {
    @Environment(ChatStore.self) private var store
    @Environment(\.palette) private var palette
    @AppStorage(SettingsKeys.enterToSend) private var enterToSend = true
    @AppStorage(SettingsKeys.sendTyping) private var sendTyping = true
    let channelId: String
    let rootId: String
    let draftKey: String
    let placeholder: String

    @State private var text = ""
    @State private var lastTypingSent = Date.distantPast
    @State private var isSending = false
    @FocusState private var focused: Bool

    private var canSend: Bool {
        !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !isSending
    }

    var body: some View {
        HStack(alignment: .bottom, spacing: 8) {
            TextField(placeholder, text: $text, axis: .vertical)
                .textFieldStyle(.plain)
                .foregroundStyle(palette.textPrimary)
                .dmFont(size: 13.5)
                .lineLimit(1...8)
                .focused($focused)
                .onSubmit { if enterToSend { send() } }
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .background(
                    RoundedRectangle(cornerRadius: palette.inputCornerRadius, style: .continuous)
                        .fill(palette.surface)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: palette.inputCornerRadius, style: .continuous)
                        .stroke(focused ? palette.accent.opacity(0.75) : palette.border, lineWidth: focused ? 1.5 : 1)
                )
                .shadow(color: palette.shadow.opacity(0.45), radius: 2, y: 1)
                .animation(.easeOut(duration: 0.14), value: focused)

            Button(action: send) {
                Image(systemName: "arrow.up.circle.fill")
                    .dmFont(size: 28)
                    .symbolRenderingMode(.hierarchical)
                    .foregroundStyle(canSend ? palette.accent : palette.textTertiary.opacity(0.55))
            }
            .buttonStyle(.plain)
            .disabled(!canSend)
            .help(enterToSend ? "Send message (↩)" : "Send message (⌘↩)")
            .keyboardShortcut(.return, modifiers: .command)
            .accessibilityLabel("Send message")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .onAppear {
            text = store.draft(for: draftKey)
            if store.consumeComposerFocus(channelId: channelId) {
                focused = true
            }
        }
        .onChange(of: store.composerFocusTick) { _, _ in
            if store.consumeComposerFocus(channelId: channelId) {
                focused = true
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .dmFocusComposer)) { note in
            if let target = note.object as? String, target == channelId {
                focused = true
            }
        }
        .onChange(of: text) { _, newValue in
            store.setDraft(newValue, for: draftKey)
            if !newValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                notifyTypingIfNeeded()
            }
        }
    }

    private func notifyTypingIfNeeded() {
        guard sendTyping else { return }
        let now = Date()
        guard now.timeIntervalSince(lastTypingSent) > 3 else { return }
        lastTypingSent = now
        store.sendTyping(channelId: channelId, parentId: rootId)
    }

    private func send() {
        let message = text
        guard !message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, !isSending else { return }
        isSending = true
        text = ""
        store.setDraft("", for: draftKey)
        lastTypingSent = .distantPast
        Task {
            let sent = await store.sendMessage(channelId: channelId, message: message, rootId: rootId)
            if sent == nil, text.isEmpty {
                // Sending failed; restore the draft so nothing is lost.
                text = message
            }
            isSending = false
        }
    }
}
