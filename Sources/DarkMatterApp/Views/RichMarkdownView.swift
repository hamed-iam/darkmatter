import DarkMatterCore
import SwiftUI

/// Block-aware Markdown renderer for message bodies and composer previews.
/// Supports headings, quotes, lists, fenced code blocks with lightweight syntax highlighting,
/// inline formatting, emoji shortcodes, and selection.
struct RichMarkdownView: View {
    let text: String
    var color: Color? = nil
    var fillWidth: Bool = true
    var expandShortcodes: Bool = true

    @Environment(\.palette) private var palette
    @AppStorage(SettingsKeys.expandEmoji) private var expandEmojiPreference = true
    @AppStorage(SettingsKeys.renderMarkdown) private var renderMarkdown = true

    private enum Block {
        case paragraph(String)
        case heading(Int, String)
        case quote(String)
        case code(String, String?)
        case bullet(String)
        case numbered(Int, String)
        case rule
    }

    private var baseColor: Color { color ?? palette.textPrimary }

    private var expandedText: String {
        let shouldExpand = expandShortcodes && expandEmojiPreference
        return shouldExpand ? EmojiCatalog.replacingShortcodes(in: text) : text
    }

    var body: some View {
        Group {
            if renderMarkdown {
                VStack(alignment: .leading, spacing: 5) {
                    ForEach(Array(parse(expandedText).enumerated()), id: \.offset) { _, block in
                        blockView(block)
                    }
                }
                .frame(maxWidth: fillWidth ? .infinity : nil, alignment: .leading)
            } else {
                Text(expandedText)
                    .dmFont(size: 14)
                    .foregroundStyle(baseColor)
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
                    .frame(maxWidth: fillWidth ? .infinity : nil, alignment: .leading)
            }
        }
    }

    // MARK: - Block parsing

    private func parse(_ source: String) -> [Block] {
        let lines = source.components(separatedBy: "\n")
        var result: [Block] = []
        var index = 0

        while index < lines.count {
            let line = lines[index]
            let trimmed = line.trimmingCharacters(in: .whitespaces)

            if trimmed.hasPrefix("```") {
                let language = String(trimmed.dropFirst(3)).trimmingCharacters(in: .whitespaces)
                index += 1
                var codeLines: [String] = []
                while index < lines.count, !lines[index].trimmingCharacters(in: .whitespaces).hasPrefix("```") {
                    codeLines.append(lines[index])
                    index += 1
                }
                if index < lines.count { index += 1 }
                result.append(.code(codeLines.joined(separator: "\n"), language.isEmpty ? nil : language))
                continue
            }

            if trimmed.hasPrefix("### ") {
                result.append(.heading(3, String(trimmed.dropFirst(4))))
                index += 1
                continue
            }
            if trimmed.hasPrefix("## ") {
                result.append(.heading(2, String(trimmed.dropFirst(3))))
                index += 1
                continue
            }
            if trimmed.hasPrefix("# ") {
                result.append(.heading(1, String(trimmed.dropFirst(2))))
                index += 1
                continue
            }

            if trimmed.hasPrefix(">") {
                var quoteLines: [String] = []
                while index < lines.count {
                    let current = lines[index].trimmingCharacters(in: .whitespaces)
                    guard current.hasPrefix(">") else { break }
                    let stripped = current.hasPrefix("> ") ? String(current.dropFirst(2)) : String(current.dropFirst(1))
                    quoteLines.append(stripped)
                    index += 1
                }
                result.append(.quote(quoteLines.joined(separator: "\n")))
                continue
            }

            if trimmed == "---" || trimmed == "***" || trimmed == "___" {
                result.append(.rule)
                index += 1
                continue
            }

            if trimmed.hasPrefix("- ") || trimmed.hasPrefix("* ") {
                result.append(.bullet(String(trimmed.dropFirst(2))))
                index += 1
                continue
            }

            if let numbered = parseNumbered(trimmed) {
                result.append(.numbered(numbered.number, numbered.text))
                index += 1
                continue
            }

            if trimmed.isEmpty {
                index += 1
                continue
            }

            result.append(.paragraph(trimmed))
            index += 1
        }
        return result
    }

    private func parseNumbered(_ line: String) -> (number: Int, text: String)? {
        guard let dot = line.firstIndex(of: ".") else { return nil }
        let prefix = line[..<dot]
        guard let number = Int(prefix), number > 0, number < 1000 else { return nil }
        let remainderStart = line.index(after: dot)
        guard remainderStart < line.endIndex, line[remainderStart] == " " else { return nil }
        let text = String(line[line.index(after: remainderStart)...])
        return (number, text)
    }

    // MARK: - Rendering

    @ViewBuilder
    private func blockView(_ block: Block) -> some View {
        switch block {
        case .paragraph(let string):
            inlineText(string, size: 14, color: baseColor)
        case .heading(let level, let string):
            let size: CGFloat = level == 1 ? 20 : (level == 2 ? 17 : 15.5)
            inlineText(string, size: size, weight: .bold, color: baseColor)
                .padding(.top, level == 1 ? 4 : 2)
        case .quote(let string):
            HStack(alignment: .top, spacing: 8) {
                RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                    .fill(palette.accent.opacity(0.75))
                    .frame(width: 3)
                inlineText(string, size: 14, color: palette.textSecondary)
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(.vertical, 2)
        case .code(let code, let language):
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Text((language ?? "code").uppercased())
                        .dmFont(size: 9.5, weight: .semibold)
                        .foregroundStyle(palette.textTertiary)
                    Spacer()
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(palette.surface.opacity(palette.isDark ? 0.55 : 0.75))

                ScrollView(.horizontal, showsIndicators: false) {
                    Text(highlighted(code: code, language: language))
                        .font(.system(size: 12.5, weight: .regular, design: .monospaced))
                        .foregroundStyle(baseColor)
                        .textSelection(.enabled)
                        .padding(10)
                }
            }
            .background(palette.surface.opacity(palette.isDark ? 0.45 : 0.7))
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(palette.border, lineWidth: 1)
            )
        case .bullet(let string):
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Circle()
                    .fill(palette.accent)
                    .frame(width: 5, height: 5)
                    .padding(.top, 5)
                inlineText(string, size: 14, color: baseColor)
            }
        case .numbered(let number, let string):
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("\(number).")
                    .dmFont(size: 13, weight: .semibold)
                    .foregroundStyle(palette.accentText)
                    .frame(minWidth: 16, alignment: .trailing)
                inlineText(string, size: 14, color: baseColor)
            }
        case .rule:
            Rectangle()
                .fill(palette.separator)
                .frame(height: 1)
                .padding(.vertical, 3)
        }
    }

    @ViewBuilder
    private func inlineText(_ string: String, size: CGFloat, weight: Font.Weight = .regular, color: Color? = nil) -> some View {
        let attributed = try? AttributedString(
            markdown: string,
            options: AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        )
        if let attributed {
            Text(attributed)
                .dmFont(size: size, weight: weight)
                .foregroundStyle(color ?? baseColor)
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
        } else {
            Text(string)
                .dmFont(size: size, weight: weight)
                .foregroundStyle(color ?? baseColor)
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
        }
    }

    // MARK: - Syntax highlighting

    private func highlighted(code: String, language: String?) -> AttributedString {
        let nsCode = code as NSString
        var result = AttributedString()
        var cursor = 0

        for token in CodeSyntaxHighlighter.tokens(in: code, language: language) {
            if token.range.location > cursor {
                let gapRange = NSRange(location: cursor, length: token.range.location - cursor)
                if let range = Range(gapRange, in: code) {
                    result += AttributedString(String(code[range]))
                }
            }
            if let range = Range(token.range, in: code) {
                var piece = AttributedString(String(code[range]))
                piece.foregroundColor = tokenColor(token.kind)
                result += piece
            }
            cursor = token.range.location + token.range.length
        }

        if cursor < nsCode.length {
            let tailRange = NSRange(location: cursor, length: nsCode.length - cursor)
            if let range = Range(tailRange, in: code) {
                result += AttributedString(String(code[range]))
            }
        }
        return result
    }

    private func tokenColor(_ kind: CodeSyntaxTokenKind) -> Color {
        switch kind {
        case .keyword: return palette.accentText
        case .string: return palette.online
        case .comment: return palette.textTertiary
        case .number: return palette.away
        }
    }
}
