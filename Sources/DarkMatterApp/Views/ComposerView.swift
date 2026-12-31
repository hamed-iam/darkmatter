import AppKit
import DarkMatterCore
import SwiftUI
import UniformTypeIdentifiers

private struct PendingAttachment: Identifiable {
    let id = UUID()
    let name: String
    let mimeType: String
    let data: Data
    var progress: Double = 0.05
    var uploadedFile: FileInfo?
    var error: String?

    var sizeText: String {
        ByteCountFormatter.string(fromByteCount: Int64(data.count), countStyle: .file)
    }
}

/// Rich message composer shared by channel view and thread panel. Text is edited as Markdown with
/// compact formatting controls, attachments, emoji, link previews, and message priority.
struct ComposerView: View {
    @Environment(ChatStore.self) private var store
    @Environment(\.palette) private var palette
    @Environment(\.dmFontScale) private var fontScale
    @EnvironmentObject private var aiSettings: AISettingsStore

    let channelId: String
    let rootId: String
    let draftKey: String
    let placeholder: String

    @AppStorage(SettingsKeys.enterToSend) private var enterToSend = true
    @AppStorage(SettingsKeys.sendTyping) private var sendTyping = true
    @AppStorage(SettingsKeys.linkPreviews) private var showLinkPreviews = true

    @State private var text = ""
    @State private var selection = NSRange(location: 0, length: 0)
    @State private var lastTypingSent = Date.distantPast
    @State private var isSending = false
    @State private var focusToken = 0
    @State private var attachments: [PendingAttachment] = []
    @State private var showEmojiPicker = false
    @State private var showPreview = false
    @State private var priority: MessagePriority = .standard
    @State private var isDropTargeted = false
    @State private var showFileImporter = false
    @State private var showAIAssistant = false
    @State private var attachmentError: String?

    private var hasSendableText: Bool {
        !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var readyFiles: [FileInfo] {
        attachments.compactMap(\.uploadedFile)
    }

    private var attachmentsReady: Bool {
        attachments.allSatisfy { $0.error == nil && $0.uploadedFile != nil }
    }

    private var canSend: Bool {
        (hasSendableText || !readyFiles.isEmpty) && attachmentsReady && !isSending
    }

    private var sendHelp: String {
        if isSending { return "Sending…" }
        if !attachmentsReady && !attachments.isEmpty { return "Waiting for attachments to finish uploading" }
        return enterToSend ? "Send message (↩ or ⌘↩)" : "Send message (⌘↩)"
    }

    private var editorHeight: CGFloat {
        let lines = text.split(separator: "\n", omittingEmptySubsequences: false)
        let estimatedLines = lines.reduce(0) { partial, line in
            partial + max(1, Int(ceil(Double(line.count) / 68.0)))
        }
        return min(150, max(38, CGFloat(max(1, estimatedLines)) * 18 + 12))
    }

    var body: some View {
        VStack(spacing: 0) {
            if !attachments.isEmpty || attachmentError != nil {
                attachmentArea
                divider
            }

            ZStack(alignment: .topLeading) {
                RichTextEditor(
                    text: $text,
                    selection: $selection,
                    palette: palette,
                    fontSize: 13.5 * fontScale,
                    placeholder: placeholder,
                    focusToken: focusToken,
                    enterToSend: enterToSend,
                    onSubmit: { send() },
                    onFormatShortcut: { key, modifiers in handleFormatShortcut(key: key, modifiers: modifiers) }
                )
                .frame(height: editorHeight)

                if text.isEmpty {
                    Text(placeholder)
                        .dmFont(size: 13.5 * fontScale)
                        .foregroundStyle(palette.textTertiary.opacity(0.9))
                        .padding(.top, 2)
                        .allowsHitTesting(false)
                }
            }
            .padding(.horizontal, 12)
            .padding(.top, 9)
            .padding(.bottom, 6)

            if showLinkPreviews, let url = LinkPreviewExtractor.firstURL(in: text) {
                LinkPreviewCard(url: url)
                    .padding(.horizontal, 12)
                    .padding(.bottom, 7)
            }

            if showPreview {
                divider
                previewPane
            }

            divider
            toolbar
        }
        .background(
            RoundedRectangle(cornerRadius: palette.inputCornerRadius, style: .continuous)
                .fill(palette.surface)
        )
        .overlay(
            RoundedRectangle(cornerRadius: palette.inputCornerRadius, style: .continuous)
                .strokeBorder(isDropTargeted ? palette.accent : palette.border, lineWidth: isDropTargeted ? 1.5 : 1)
        )
        .overlay {
            if isDropTargeted {
                RoundedRectangle(cornerRadius: palette.inputCornerRadius, style: .continuous)
                    .fill(palette.accent.opacity(0.08))
                    .overlay {
                        VStack(spacing: 4) {
                            Image(systemName: "arrow.down.doc.fill")
                                .dmFont(size: 18, weight: .semibold)
                            Text("Drop files to attach")
                                .dmFont(size: 12, weight: .semibold)
                        }
                        .foregroundStyle(palette.accent)
                    }
                    .allowsHitTesting(false)
            }
        }
        .shadow(color: palette.shadow.opacity(0.45), radius: 2, y: 1)
        .animation(.easeOut(duration: 0.14), value: isDropTargeted)
        .onDrop(of: [UTType.fileURL.identifier], isTargeted: $isDropTargeted) { providers in
            handleDrop(providers)
        }
        .fileImporter(
            isPresented: $showFileImporter,
            allowedContentTypes: [.item],
            allowsMultipleSelection: true
        ) { result in
            handleImporterResult(result)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .onAppear {
            text = store.draft(for: draftKey)
            if store.consumeComposerFocus(channelId: channelId) {
                DispatchQueue.main.async { focusToken += 1 }
            }
        }
        .onChange(of: text) { _, newValue in
            store.setDraft(newValue, for: draftKey)
            notifyTypingIfNeeded()
        }
        .onChange(of: store.composerFocusTick) { _, _ in
            if store.consumeComposerFocus(channelId: channelId) {
                focusToken += 1
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .dmFocusComposer)) { note in
            if let target = note.object as? String, target == channelId {
                focusToken += 1
            }
        }
    }

    private var divider: some View {
        Rectangle()
            .fill(palette.separator)
            .frame(height: 1)
    }

    // MARK: - Attachments

    private var attachmentArea: some View {
        VStack(alignment: .leading, spacing: 4) {
            if let attachmentError {
                HStack(spacing: 5) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .dmFont(size: 10)
                    Text(attachmentError)
                        .dmFont(size: 11)
                        .lineLimit(2)
                    Spacer(minLength: 4)
                    Button {
                        self.attachmentError = nil
                    } label: {
                        Image(systemName: "xmark")
                            .dmFont(size: 9, weight: .bold)
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(palette.mention)
                    .help("Dismiss")
                }
                .foregroundStyle(palette.mention)
                .padding(.horizontal, 12)
                .padding(.top, 8)
            }

            if !attachments.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(attachments) { attachment in
                            AttachmentPreviewChip(
                                attachment: attachment,
                                onRemove: { removeAttachment(attachment.id) },
                                onRetry: { uploadAttachment(id: attachment.id) }
                            )
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                }
            }
        }
    }

    // MARK: - Preview

    private var previewPane: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Preview")
                .dmFont(size: 10, weight: .bold)
                .tracking(0.6)
                .foregroundStyle(palette.textTertiary)
                .padding(.horizontal, 12)
                .padding(.top, 7)
            ScrollView {
                RichMarkdownView(
                    text: text.isEmpty ? "_Nothing to preview yet._" : text,
                    color: nil,
                    fillWidth: true,
                    expandShortcodes: true
                )
                .padding(.horizontal, 12)
                .padding(.bottom, 8)
            }
            .frame(maxHeight: 150)
        }
    }

    // MARK: - Toolbar

    private var toolbar: some View {
        HStack(spacing: 6) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 1) {
                    formatButton("bold", help: "Bold (⌘B)", format: .bold, key: "b")
                    formatButton("italic", help: "Italic (⌘I)", format: .italic, key: "i")
                    formatButton("strikethrough", help: "Strikethrough (⇧⌘X)", format: .strikethrough, key: "x", modifiers: [.command, .shift])
                    toolbarSeparator
                    formatButton("textformat.size", help: "Heading (⌥⌘1)", format: .heading, key: "1", modifiers: [.option, .command])
                    formatButton("text.quote", help: "Quote", format: .quote)
                    formatButton("curlybraces", help: "Inline code (⌘E)", format: .inlineCode, key: "e")
                    formatButton("chevron.left.forwardslash.chevron.right", help: "Code block (⇧⌘E)", format: .codeBlock, key: "e", modifiers: [.command, .shift])
                    toolbarSeparator
                    formatButton("list.bullet", help: "Bulleted list", format: .bulletList)
                    formatButton("list.number", help: "Numbered list", format: .numberedList)
                    ToolbarIconButton(symbol: "link", help: "Insert link (⇧⌘K)") {
                        insertLink()
                    }
                    .keyboardShortcut("k", modifiers: [.command, .shift])

                    toolbarSeparator
                    ToolbarIconButton(symbol: "paperclip", help: "Attach files (up to 5)") {
                        showFileImporter = true
                    }
                    ToolbarIconButton(symbol: "face.smiling", help: "Emoji") {
                        showEmojiPicker.toggle()
                    }
                    .popover(isPresented: $showEmojiPicker, arrowEdge: .bottom) {
                        EmojiPickerView { shortcode in
                            insertAtCursor(shortcode)
                            showEmojiPicker = false
                        }
                    }
                    priorityMenu
                    ToolbarIconButton(symbol: showPreview ? "eye.slash" : "eye", help: showPreview ? "Hide preview" : "Show Markdown preview") {
                        showPreview.toggle()
                    }
                    if aiSettings.composerAssistantEnabled && aiSettings.hasAnyReadyProvider {
                        ToolbarIconButton(symbol: "sparkles", help: "AI writing assistant") {
                            showAIAssistant = true
                        }
                        .popover(isPresented: $showAIAssistant, arrowEdge: .top) {
                            AIWritingAssistantView(sourceText: text) { suggestion in
                                applyAISuggestion(suggestion)
                            }
                        }
                    }
                }
                .padding(.vertical, 1)
            }

            sendButton
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
    }

    private var toolbarSeparator: some View {
        Rectangle()
            .fill(palette.separator)
            .frame(width: 1, height: 16)
            .padding(.horizontal, 3)
    }

    @ViewBuilder
    private func formatButton(
        _ symbol: String,
        help: String,
        format: MarkdownFormat,
        key: KeyEquivalent? = nil,
        modifiers: EventModifiers = .command
    ) -> some View {
        let button = ToolbarIconButton(symbol: symbol, help: help) {
            applyFormat(format)
        }
        if let key {
            button.keyboardShortcut(key, modifiers: modifiers)
        } else {
            button
        }
    }

    private var priorityMenu: some View {
        Menu {
            ForEach(MessagePriority.allCases) { option in
                Button {
                    priority = option
                } label: {
                    Label(option.title, systemImage: option == priority ? "checkmark" : option.symbolName)
                }
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: priority == .standard ? "flag" : priority.symbolName)
                    .dmFont(size: 11, weight: .semibold)
                Text(priority.title)
                    .dmFont(size: 11, weight: .medium)
            }
            .foregroundStyle(priority == .standard ? palette.textSecondary : palette.mention)
            .padding(.horizontal, 7)
            .padding(.vertical, 5)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(priority == .standard ? Color.clear : palette.mention.opacity(0.12))
            )
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("Message priority")
    }

    private var sendButton: some View {
        Button(action: send) {
            HStack(spacing: 5) {
                if isSending {
                    ProgressView()
                        .controlSize(.mini)
                        .tint(palette.onAccent)
                } else {
                    Image(systemName: "paperplane.fill")
                        .dmFont(size: 11, weight: .semibold)
                }
                Text("Send")
                    .dmFont(size: 11.5, weight: .semibold)
            }
            .foregroundStyle(palette.onAccent.opacity(canSend ? 1 : 0.55))
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(canSend ? palette.accent : palette.textTertiary.opacity(0.22))
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!canSend)
        .keyboardShortcut(.return, modifiers: .command)
        .help(sendHelp)
        .accessibilityLabel("Send message")
    }

    // MARK: - Editing actions

    private func handleFormatShortcut(key: String, modifiers: NSEvent.ModifierFlags) -> Bool {
        let flags = modifiers.intersection([.command, .shift, .option, .control])
        if key == "b", flags == .command { applyFormat(.bold); return true }
        if key == "i", flags == .command { applyFormat(.italic); return true }
        if key == "x", flags == [.command, .shift] { applyFormat(.strikethrough); return true }
        if key == "e", flags == .command { applyFormat(.inlineCode); return true }
        if key == "e", flags == [.command, .shift] { applyFormat(.codeBlock); return true }
        if key == "k", flags == [.command, .shift] { insertLink(); return true }
        if key == "1", flags == [.command, .option] { applyFormat(.heading); return true }
        return false
    }

    private func applyAISuggestion(_ suggestion: String) {
        text = suggestion
        selection = NSRange(location: suggestion.utf16.count, length: 0)
        focusToken += 1
        store.setDraft(suggestion, for: draftKey)
        attachmentError = nil
    }

    private func clippedSelection() -> NSRange {
        let length = (text as NSString).length
        let location = min(max(0, selection.location), length)
        let selectionLength = min(max(0, selection.length), length - location)
        return NSRange(location: location, length: selectionLength)
    }

    private func applyFormat(_ format: MarkdownFormat) {
        let edit = MarkdownFormatter.apply(format, to: text, selection: clippedSelection())
        text = edit.text
        let length = (edit.text as NSString).length
        let location = min(max(0, edit.selectionLocation), length)
        let selectionLength = min(max(0, edit.selectionLength), length - location)
        selection = NSRange(location: location, length: selectionLength)
        focusToken += 1
    }

    private func insertLink() {
        let range = clippedSelection()
        let ns = text as NSString
        let selected = range.length > 0 ? ns.substring(with: range) : ""
        let label = selected.isEmpty ? "link text" : selected
        let insertion = "[\(label)](https://)"
        text = ns.replacingCharacters(in: range, with: insertion)
        selection = NSRange(location: range.location + 1, length: label.utf16.count)
        focusToken += 1
    }

    private func insertAtCursor(_ string: String) {
        let range = clippedSelection()
        let ns = text as NSString
        text = ns.replacingCharacters(in: range, with: string)
        selection = NSRange(location: range.location + string.utf16.count, length: 0)
        focusToken += 1
    }

    private func notifyTypingIfNeeded() {
        guard sendTyping, !text.isEmpty else { return }
        let now = Date()
        if now.timeIntervalSince(lastTypingSent) > 3 {
            lastTypingSent = now
            store.sendTyping(channelId: channelId, parentId: rootId)
        }
    }

    // MARK: - Sending

    private func send() {
        let message = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let files = readyFiles
        guard !isSending, !message.isEmpty || !files.isEmpty, attachmentsReady else { return }

        let previousText = text
        let previousAttachments = attachments
        let previousPriority = priority
        let apiPriority = priority.postPriority

        isSending = true
        text = ""
        selection = NSRange(location: 0, length: 0)
        attachments = []
        priority = .standard
        showPreview = false
        showEmojiPicker = false
        attachmentError = nil
        store.setDraft("", for: draftKey)

        Task { @MainActor in
            let post = await store.sendMessage(
                channelId: channelId,
                message: message,
                rootId: rootId,
                fileIds: files.map(\.id),
                priority: apiPriority
            )
            if post == nil {
                if text.isEmpty {
                    text = previousText
                    attachments = previousAttachments
                    priority = previousPriority
                    store.setDraft(previousText, for: draftKey)
                }
                attachmentError = "Message could not be sent. Check your connection and retry."
            }
            isSending = false
            focusToken += 1
        }
    }

    // MARK: - Attachment upload

    private func handleImporterResult(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            for url in urls {
                addAttachment(from: url)
            }
        case .failure(let error):
            attachmentError = error.localizedDescription
        }
    }

    private func addAttachment(from url: URL) {
        guard attachments.count < 5 else {
            attachmentError = "Mattermost supports up to 5 attachments per message."
            return
        }
        let didAccess = url.startAccessingSecurityScopedResource()
        defer { if didAccess { url.stopAccessingSecurityScopedResource() } }

        do {
            let values = try url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey])
            guard values.isRegularFile == true else { return }
            if let size = values.fileSize, size > 50 * 1024 * 1024 {
                attachmentError = "\(url.lastPathComponent) is larger than the 50 MB attachment limit."
                return
            }
            let data = try Data(contentsOf: url)
            let mimeType = UTType(filenameExtension: url.pathExtension)?.preferredMIMEType ?? "application/octet-stream"
            let item = PendingAttachment(name: url.lastPathComponent, mimeType: mimeType, data: data)
            attachments.append(item)
            attachmentError = nil
            uploadAttachment(id: item.id)
        } catch {
            attachmentError = "Could not read \(url.lastPathComponent): \(error.localizedDescription)"
        }
    }

    private func uploadAttachment(id: UUID) {
        guard let index = attachments.firstIndex(where: { $0.id == id }) else { return }
        attachments[index].error = nil
        attachments[index].progress = 0.05
        let payload = attachments[index]

        let progressTask = Task { @MainActor in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 160_000_000)
                guard !Task.isCancelled,
                      let current = attachments.firstIndex(where: { $0.id == id }),
                      attachments[current].uploadedFile == nil,
                      attachments[current].error == nil else { return }
                attachments[current].progress = min(0.9, attachments[current].progress + 0.11)
            }
        }

        Task { @MainActor in
            do {
                let file = try await store.uploadFile(
                    channelId: channelId,
                    fileName: payload.name,
                    mimeType: payload.mimeType,
                    data: payload.data
                )
                progressTask.cancel()
                if let current = attachments.firstIndex(where: { $0.id == id }) {
                    attachments[current].uploadedFile = file
                    attachments[current].progress = 1
                    attachments[current].error = nil
                }
            } catch {
                progressTask.cancel()
                if let current = attachments.firstIndex(where: { $0.id == id }) {
                    attachments[current].error = error.localizedDescription
                    attachments[current].progress = 0
                }
            }
        }
    }

    private func removeAttachment(_ id: UUID) {
        attachments.removeAll { $0.id == id }
    }

    private func handleDrop(_ providers: [NSItemProvider]) -> Bool {
        var accepted = false
        for provider in providers {
            guard provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) else { continue }
            accepted = true
            provider.loadDataRepresentation(forTypeIdentifier: UTType.fileURL.identifier) { data, _ in
                guard let data, let url = URL(dataRepresentation: data, relativeTo: nil) else { return }
                DispatchQueue.main.async {
                    addAttachment(from: url)
                }
            }
        }
        if !accepted {
            attachmentError = "Drop files from Finder to attach them."
        }
        return accepted
    }
}

private struct ToolbarIconButton: View {
    @Environment(\.palette) private var palette
    let symbol: String
    let help: String
    let action: () -> Void

    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .dmFont(size: 12.5, weight: .medium)
                .foregroundStyle(hovering ? palette.accent : palette.textSecondary)
                .frame(width: 27, height: 26)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(hovering ? palette.hoverFill : Color.clear)
                )
                .contentShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        }
        .buttonStyle(.plain)
        .help(help)
        .onHover { hovering = $0 }
    }
}

private struct AttachmentPreviewChip: View {
    @Environment(\.palette) private var palette
    let attachment: PendingAttachment
    let onRemove: () -> Void
    let onRetry: () -> Void

    var body: some View {
        HStack(spacing: 7) {
            Group {
                if let image = NSImage(data: attachment.data) {
                    Image(nsImage: image)
                        .resizable()
                        .scaledToFill()
                } else {
                    Image(systemName: "doc.fill")
                        .dmFont(size: 15)
                        .foregroundStyle(palette.textSecondary)
                }
            }
            .frame(width: 32, height: 32)
            .background(palette.hoverFill)
            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))

            VStack(alignment: .leading, spacing: 2) {
                Text(attachment.name)
                    .dmFont(size: 11.5, weight: .medium)
                    .foregroundStyle(palette.textPrimary)
                    .lineLimit(1)
                if let error = attachment.error {
                    Text(error)
                        .dmFont(size: 10)
                        .foregroundStyle(palette.mention)
                        .lineLimit(1)
                        .help(error)
                } else if attachment.uploadedFile != nil {
                    Text(attachment.sizeText)
                        .dmFont(size: 10)
                        .foregroundStyle(palette.textSecondary)
                } else {
                    HStack(spacing: 4) {
                        ProgressView(value: attachment.progress)
                            .progressViewStyle(.linear)
                            .tint(palette.accent)
                            .frame(width: 58)
                        Text("\(Int(attachment.progress * 100))%")
                            .dmFont(size: 9.5)
                            .foregroundStyle(palette.textSecondary)
                    }
                }
            }

            if attachment.error != nil {
                Button(action: onRetry) {
                    Image(systemName: "arrow.clockwise")
                        .dmFont(size: 10, weight: .semibold)
                }
                .buttonStyle(.plain)
                .foregroundStyle(palette.accent)
                .help("Retry upload")
            }

            Button(action: onRemove) {
                Image(systemName: "xmark")
                    .dmFont(size: 9, weight: .bold)
            }
            .buttonStyle(.plain)
            .foregroundStyle(palette.textSecondary)
            .help("Remove attachment")
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .frame(maxWidth: 240)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(palette.surface))
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(attachment.error != nil ? palette.mention.opacity(0.6) : palette.border, lineWidth: 1)
        )
    }
}
