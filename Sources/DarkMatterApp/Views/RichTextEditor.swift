import AppKit
import SwiftUI

/// Markdown source editor backed by `NSTextView` so the composer can track selections,
/// insert formatting around a range, undo/redo, and accept immediate keyboard focus.
final class ComposerTextView: NSTextView {
    var onFormatShortcut: ((String, NSEvent.ModifierFlags) -> Bool)?

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        let flags = event.modifierFlags.intersection([.command, .shift, .option, .control])
        let key = event.charactersIgnoringModifiers?.lowercased() ?? ""
        if let onFormatShortcut, onFormatShortcut(key, flags) {
            return true
        }
        return super.performKeyEquivalent(with: event)
    }
}

struct RichTextEditor: NSViewRepresentable {
    @Binding var text: String
    @Binding var selection: NSRange
    let palette: ThemePalette
    let fontSize: CGFloat
    let placeholder: String
    let focusToken: Int
    let enterToSend: Bool
    let onSubmit: () -> Void
    var onFormatShortcut: ((String, NSEvent.ModifierFlags) -> Bool)? = nil

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSScrollView()
        scrollView.drawsBackground = false
        scrollView.borderType = .noBorder
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.scrollerStyle = .overlay

        let textView = ComposerTextView()
        textView.delegate = context.coordinator
        textView.onFormatShortcut = { [weak coordinator = context.coordinator] key, modifiers in
            coordinator?.parent.onFormatShortcut?(key, modifiers) ?? false
        }
        textView.isRichText = false
        textView.importsGraphics = false
        textView.allowsUndo = true
        textView.drawsBackground = false
        textView.isEditable = true
        textView.isSelectable = true
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.autoresizingMask = [.width]
        textView.textContainerInset = NSSize(width: 0, height: 2)
        textView.textContainer?.lineFragmentPadding = 0
        textView.textContainer?.widthTracksTextView = true
        textView.minSize = NSSize(width: 0, height: 0)
        textView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.isAutomaticTextReplacementEnabled = false
        textView.isAutomaticSpellingCorrectionEnabled = false
        textView.usesFindBar = false
        scrollView.documentView = textView
        return scrollView
    }

    func updateNSView(_ nsView: NSScrollView, context: Context) {
        context.coordinator.parent = self
        guard let textView = nsView.documentView as? NSTextView else { return }

        if textView.string != text {
            context.coordinator.isUpdating = true
            textView.string = text
            let length = (text as NSString).length
            let location = min(max(0, selection.location), length)
            let selectedLength = min(max(0, selection.length), length - location)
            textView.setSelectedRange(NSRange(location: location, length: selectedLength))
            context.coordinator.isUpdating = false
        }

        let textColor = NSColor(palette.textPrimary)
        let accent = NSColor(palette.accent)
        textView.font = NSFont.systemFont(ofSize: fontSize)
        textView.textColor = textColor
        textView.insertionPointColor = accent
        textView.selectedTextAttributes = [
            .backgroundColor: accent.withAlphaComponent(palette.isDark ? 0.34 : 0.22),
            .foregroundColor: textColor
        ]

        if context.coordinator.lastFocusToken != focusToken {
            context.coordinator.lastFocusToken = focusToken
            DispatchQueue.main.async { [weak textView] in
                guard let textView, let window = textView.window else { return }
                window.makeFirstResponder(textView)
            }
        }
    }

    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: RichTextEditor
        var isUpdating = false
        var lastFocusToken = -1

        init(_ parent: RichTextEditor) {
            self.parent = parent
        }

        func textDidChange(_ notification: Notification) {
            guard let textView = notification.object as? NSTextView, !isUpdating else { return }
            parent.text = textView.string
            parent.selection = textView.selectedRange()
        }

        func textViewDidChangeSelection(_ notification: Notification) {
            guard let textView = notification.object as? NSTextView, !isUpdating else { return }
            let range = textView.selectedRange()
            // Clicking a toolbar button can briefly resign first responder and collapse
            // the NSTextView selection before the button action runs. Keep the last
            // non-empty selection so formatting still targets the user's text.
            if range.length == 0, textView.window?.firstResponder !== textView, parent.selection.length > 0 {
                return
            }
            if parent.selection != range {
                parent.selection = range
            }
        }

        func textView(_ textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
            if commandSelector == #selector(NSResponder.insertNewline(_:)) {
                let modifiers = NSApp.currentEvent?.modifierFlags ?? []
                if parent.enterToSend && !modifiers.contains(.shift) {
                    parent.onSubmit()
                    return true
                }
            }
            return false
        }
    }
}
