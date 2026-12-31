import Foundation

/// Inline and block formatting actions available from the rich message composer.
public enum MarkdownFormat: String, CaseIterable, Identifiable, Sendable {
    case bold
    case italic
    case strikethrough
    case heading
    case quote
    case inlineCode
    case codeBlock
    case bulletList
    case numberedList

    public var id: String { rawValue }
}

public struct MarkdownSelectionEdit: Equatable, Sendable {
    public var text: String
    public var selectionLocation: Int
    public var selectionLength: Int

    public init(text: String, selectionLocation: Int, selectionLength: Int) {
        self.text = text
        self.selectionLocation = selectionLocation
        self.selectionLength = selectionLength
    }
}

/// Pure markdown editing helpers used by the composer. All offsets are UTF-16 based,
/// matching `NSTextView`/`NSRange` selections.
public enum MarkdownFormatter {
    public static func apply(_ format: MarkdownFormat, to text: String, selection: NSRange) -> MarkdownSelectionEdit {
        let nsText = text as NSString
        let full = NSRange(location: 0, length: nsText.length)
        let range = NSIntersectionRange(selection, full)
        let selected = nsText.substring(with: range)

        switch format {
        case .bold:
            return wrap(text: text, range: range, selected: selected, prefix: "**", suffix: "**")
        case .italic:
            return wrap(text: text, range: range, selected: selected, prefix: "_", suffix: "_")
        case .strikethrough:
            return wrap(text: text, range: range, selected: selected, prefix: "~~", suffix: "~~")
        case .inlineCode:
            return wrap(text: text, range: range, selected: selected, prefix: "`", suffix: "`")
        case .codeBlock:
            return codeBlock(text: text, range: range, selected: selected)
        case .heading:
            return prefixLines(text: text, range: range, prefixes: ["# "], numbering: false)
        case .quote:
            return prefixLines(text: text, range: range, prefixes: ["> "], numbering: false)
        case .bulletList:
            return prefixLines(text: text, range: range, prefixes: ["- "], numbering: false)
        case .numberedList:
            return prefixLines(text: text, range: range, prefixes: [], numbering: true)
        }
    }

    private static func wrap(text: String, range: NSRange, selected: String, prefix: String, suffix: String) -> MarkdownSelectionEdit {
        let ns = text as NSString
        let inserted = prefix + selected + suffix
        let updated = ns.replacingCharacters(in: range, with: inserted)
        let location = range.location + (prefix as NSString).length
        let length = (selected as NSString).length
        return MarkdownSelectionEdit(text: updated, selectionLocation: location, selectionLength: length)
    }

    private static func codeBlock(text: String, range: NSRange, selected: String) -> MarkdownSelectionEdit {
        let ns = text as NSString
        let body: String
        let prefixLength: Int
        if selected.isEmpty {
            body = "```\n\n```"
            prefixLength = 4 // after "```\n"
        } else {
            let needsTrailingNewline = !selected.hasSuffix("\n")
            body = "```\n" + selected + (needsTrailingNewline ? "\n" : "") + "```"
            prefixLength = 4
        }
        let updated = ns.replacingCharacters(in: range, with: body)
        // Select original content inside the fence when possible.
        if selected.isEmpty {
            return MarkdownSelectionEdit(text: updated, selectionLocation: range.location + prefixLength, selectionLength: 0)
        }
        let contentLength = (selected as NSString).length
        return MarkdownSelectionEdit(text: updated, selectionLocation: range.location + prefixLength, selectionLength: contentLength)
    }

    private static func prefixLines(text: String, range: NSRange, prefixes: [String], numbering: Bool) -> MarkdownSelectionEdit {
        let ns = text as NSString
        // Determine the line range touched by the selection. With an empty selection,
        // operate on the current line.
        var lineStart = range.location
        var lineEnd = range.location + range.length
        if range.length == 0 {
            let lineRange = ns.lineRange(for: NSRange(location: range.location, length: 0))
            lineStart = lineRange.location
            lineEnd = lineRange.location + lineRange.length
            if lineEnd > lineStart && ns.character(at: lineEnd - 1) == 10 { lineEnd -= 1 }
        } else {
            let lineRange = ns.lineRange(for: NSRange(location: range.location, length: range.length))
            lineStart = lineRange.location
            lineEnd = lineRange.location + lineRange.length
            if lineEnd > lineStart && ns.character(at: lineEnd - 1) == 10 { lineEnd -= 1 }
        }
        let block = ns.substring(with: NSRange(location: lineStart, length: max(0, lineEnd - lineStart)))
        let lines = block.components(separatedBy: "\n")
        var added = 0
        let transformed = lines.enumerated().map { index, line -> String in
            let prefix: String
            if numbering {
                prefix = "\(index + 1). "
            } else {
                prefix = prefixes.first ?? ""
            }
            added += (prefix as NSString).length
            return prefix + line
        }.joined(separator: "\n")
        let replacementRange = NSRange(location: lineStart, length: max(0, lineEnd - lineStart))
        let updated = ns.replacingCharacters(in: replacementRange, with: transformed)
        let newLocation = lineStart
        let newLength = max(0, (block as NSString).length + added)
        return MarkdownSelectionEdit(text: updated, selectionLocation: newLocation, selectionLength: newLength)
    }
}

/// Lightweight, dependency-free syntax tokens for fenced code blocks.
public enum CodeSyntaxTokenKind: Equatable, Sendable {
    case keyword
    case string
    case comment
    case number
}

public struct CodeSyntaxToken: Equatable, Sendable {
    public var range: NSRange
    public var kind: CodeSyntaxTokenKind
    public init(range: NSRange, kind: CodeSyntaxTokenKind) {
        self.range = range
        self.kind = kind
    }
}

public enum CodeSyntaxHighlighter {
    private static let keywords: Set<String> = [
        "func", "let", "var", "if", "else", "for", "while", "return", "struct", "class",
        "enum", "import", "public", "private", "static", "switch", "case", "default",
        "try", "catch", "throw", "async", "await", "guard", "defer", "protocol", "extension",
        "def", "const", "function", "export", "from", "package", "type", "interface",
        "true", "false", "nil", "null", "None", "True", "False", "self", "this"
    ]

    public static func tokens(in code: String, language: String? = nil) -> [CodeSyntaxToken] {
        let ns = code as NSString
        let full = NSRange(location: 0, length: ns.length)
        var tokens: [CodeSyntaxToken] = []

        // Comments (// and # for shell/python). Keep it simple and deterministic.
        let commentPatterns = ["//[^\\n]*", "#[^\\n]*"]
        for pattern in commentPatterns {
            if let regex = try? NSRegularExpression(pattern: pattern) {
                for match in regex.matches(in: code, range: full) {
                    tokens.append(CodeSyntaxToken(range: match.range, kind: .comment))
                }
            }
        }
        // Strings: double, single and backtick quotes.
        if let regex = try? NSRegularExpression(pattern: "\"(?:\\\\.|[^\"\\\\])*\"|'(?:\\\\.|[^'\\\\])*'|`(?:\\\\.|[^`\\\\])*`") {
            for match in regex.matches(in: code, range: full) {
                tokens.append(CodeSyntaxToken(range: match.range, kind: .string))
            }
        }
        // Numbers.
        if let regex = try? NSRegularExpression(pattern: "\\b\\d+(?:\\.\\d+)?\\b") {
            for match in regex.matches(in: code, range: full) {
                tokens.append(CodeSyntaxToken(range: match.range, kind: .number))
            }
        }
        // Keywords.
        if let regex = try? NSRegularExpression(pattern: "\\b[A-Za-z_][A-Za-z0-9_]*\\b") {
            for match in regex.matches(in: code, range: full) {
                let word = ns.substring(with: match.range)
                if keywords.contains(word) {
                    tokens.append(CodeSyntaxToken(range: match.range, kind: .keyword))
                }
            }
        }
        // Resolve overlaps by priority: comments > strings > keywords > numbers.
        let priority: [CodeSyntaxTokenKind: Int] = [.comment: 4, .string: 3, .keyword: 2, .number: 1]
        var occupied = IndexSet()
        var result: [CodeSyntaxToken] = []
        for token in tokens.sorted(by: { (priority[$0.kind] ?? 0) > (priority[$1.kind] ?? 0) }) {
            let range = token.range
            guard range.location >= 0, range.location + range.length <= ns.length, range.length > 0 else { continue }
            let indexes = IndexSet(integersIn: range.location..<(range.location + range.length))
            if occupied.isDisjoint(with: indexes) {
                occupied.formUnion(indexes)
                result.append(token)
            }
        }
        return result.sorted { $0.range.location < $1.range.location }
    }
}
