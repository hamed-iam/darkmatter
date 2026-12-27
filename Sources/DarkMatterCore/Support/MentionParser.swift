import Foundation

/// Extracts Mattermost mentions from post markdown without being fooled by code, email addresses or links.
public enum MentionParser {
    public static let channelWideMentions: Set<String> = ["all", "channel", "here"]

    public static func mentions(in message: String) -> Set<String> {
        let cleaned = strippingCodeAndLinks(from: message)
        guard let regex = try? NSRegularExpression(pattern: "(?<![A-Za-z0-9_@/.])@([A-Za-z0-9][A-Za-z0-9._-]{0,63})") else {
            return []
        }
        let ns = cleaned as NSString
        var result: Set<String> = []
        for match in regex.matches(in: cleaned, range: NSRange(location: 0, length: ns.length)) {
            var token = ns.substring(with: match.range(at: 1)).lowercased()
            while token.hasSuffix(".") || token.hasSuffix("-") { token.removeLast() }
            if !token.isEmpty { result.insert(token) }
        }
        return result
    }

    public static func mentions(_ message: String, username: String) -> Bool {
        let target = username.lowercased()
        return mentions(in: message).contains(target)
    }

    public static func hasChannelWideMention(_ message: String) -> Bool {
        !mentions(in: message).isDisjoint(with: channelWideMentions)
    }

    /// Removes fenced code blocks, inline code and markdown link targets so they don't produce false positives.
    static func strippingCodeAndLinks(from text: String) -> String {
        var result = text
        let patterns = [
            "(?s)```.*?```",
            "(?s)~~~.*?~~~",
            "`[^`\\n]*`",
            "\\[[^\\]]*\\]\\([^)]*\\)",
            "(?:https?://|www\\.)\\S+",
        ]
        for pattern in patterns {
            if let regex = try? NSRegularExpression(pattern: pattern) {
                let range = NSRange(result.startIndex..., in: result)
                result = regex.stringByReplacingMatches(in: result, range: range, withTemplate: " ")
            }
        }
        return result
    }
}
