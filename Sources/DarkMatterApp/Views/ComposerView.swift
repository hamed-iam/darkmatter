import DarkMatterCore
import SwiftUI

/// Message composer shared by channel view and thread panel. Backed by `ChatStore` drafts so
/// unsent text survives channel switches and app restarts (drafts are cached).
struct ComposerView: View {
    @Environment(ChatStore.self) private var store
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
                .font(.system(size: 13.5))
                .lineLimit(1...8)
                .focused($focused)
                .onSubmit { send() }
                .padding(.horizontal, 11)
                .padding(.vertical, 8)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Color.primary.opacity(0.055))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(focused ? DMTheme.accent.opacity(0.65) : Color.primary.opacity(0.08), lineWidth: 1)
                )

            Button(action: send) {
                Image(systemName: "arrow.up.circle.fill")
                    .font(.system(size: 27))
                    .symbolRenderingMode(.hierarchical)
                    .foregroundStyle(canSend ? DMTheme.accent : Color.secondary.opacity(0.4))
            }
            .buttonStyle(.plain)
            .disabled(!canSend)
            .help("Send message (↩)")
            .accessibilityLabel("Send message")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .onAppear {
            text = store.draft(for: draftKey)
        }
        .onChange(of: text) { _, newValue in
            store.setDraft(newValue, for: draftKey)
            if !newValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                notifyTypingIfNeeded()
            }
        }
    }

    private func notifyTypingIfNeeded() {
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
