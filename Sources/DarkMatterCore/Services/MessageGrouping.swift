import Foundation

public enum MessageGrouping {
    /// Consecutive posts from the same author within this window collapse into one visual block.
    public static let windowMilliseconds: Int64 = 5 * 60 * 1000

    /// Whether `current` should render compactly under `previous` without repeating author/avatar.
    public static func shouldGroup(previous: Post?, current: Post, calendar: Calendar = .current) -> Bool {
        guard let previous else { return false }
        guard !previous.isSystemMessage, !current.isSystemMessage else { return false }
        guard !current.isReply, previous.id != current.id else { return false }
        guard previous.userId == current.userId, previous.channelId == current.channelId else { return false }
        let delta = current.createAt - previous.createAt
        guard delta >= 0, delta < windowMilliseconds else { return false }
        return !isDifferentDay(previous.createAt, current.createAt, calendar: calendar)
    }

    public static func isDifferentDay(_ lhsMilliseconds: Int64, _ rhsMilliseconds: Int64, calendar: Calendar = .current) -> Bool {
        let lhs = Time.date(milliseconds: lhsMilliseconds)
        let rhs = Time.date(milliseconds: rhsMilliseconds)
        return !calendar.isDate(lhs, inSameDayAs: rhs)
    }

    /// Whether a dated separator should be inserted before `current` given the previous visible post.
    public static func needsDateSeparator(previous: Post?, current: Post, calendar: Calendar = .current) -> Bool {
        guard !current.isSystemMessage else { return false }
        guard let previous else { return true }
        return isDifferentDay(previous.createAt, current.createAt, calendar: calendar)
    }
}

public enum MessageText {
    /// A readable, single-line preview suitable for notifications and channel list snippets.
    public static func plainText(from markdown: String, maxLength: Int = 180) -> String {
        var text = markdown

        // Fenced code blocks → keep their content, drop the fences.
        if let fenceRegex = try? NSRegularExpression(pattern: "(?s)```[^\\n]*\\n?(.*?)```") {
            let range = NSRange(text.startIndex..., in: text)
            text = fenceRegex.stringByReplacingMatches(in: text, range: range, withTemplate: "$1")
        }
        // Images ![alt](url) → alt; links [label](url) → label.
        if let imageRegex = try? NSRegularExpression(pattern: "!\\[([^\\]]*)\\]\\([^)]*\\)") {
            text = imageRegex.stringByReplacingMatches(in: text, range: NSRange(text.startIndex..., in: text), withTemplate: "$1")
        }
        if let linkRegex = try? NSRegularExpression(pattern: "\\[([^\\]]+)\\]\\([^)]*\\)") {
            text = linkRegex.stringByReplacingMatches(in: text, range: NSRange(text.startIndex..., in: text), withTemplate: "$1")
        }
        // Strip common inline formatting markers.
        for pattern in ["\\*\\*", "__", "~~", "`", "\\*", "_"] {
            text = text.replacingOccurrences(of: pattern, with: "", options: .regularExpression)
        }
        // Blockquote / list prefixes at line starts.
        text = text.replacingOccurrences(of: "(?m)^\\s{0,3}(#{1,6}\\s+|>\\s?|[-*+]\\s+|\\d+\\.\\s+)", with: "", options: .regularExpression)
        text = EmojiCatalog.replacingShortcodes(in: text)
        text = text.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
        text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard text.count > maxLength else { return text }
        return String(text.prefix(maxLength - 1)).trimmingCharacters(in: .whitespaces) + "…"
    }
}
