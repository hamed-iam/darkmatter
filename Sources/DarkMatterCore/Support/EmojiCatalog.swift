import Foundation

/// Maps Mattermost/Slack-style emoji names to Unicode so messages render nicely without network access.
public enum EmojiCatalog {
    public static let quickReactions: [String] = ["+1", "joy", "tada", "heart", "eyes", "rocket"]

    /// Broader reaction palette used by the message reaction picker, ordered most-used first.
    public static let reactionChoices: [String] = [
        "+1", "-1", "joy", "rofl", "smile", "smiley", "grinning", "wink", "blush", "heart_eyes",
        "thinking", "sunglasses", "partying_face", "exploding_head", "cry", "sob", "rage", "scream",
        "heart", "broken_heart", "two_hearts", "tada", "confetti_ball", "rocket", "fire", "sparkles",
        "star", "zap", "hundred", "eyes", "clap", "raised_hands", "pray", "muscle", "ok_hand", "wave",
        "handshake", "salute", "white_check_mark", "x", "warning", "bulb", "coffee", "pizza", "cake",
        "beer", "skull", "robot", "trophy", "checkered_flag", "memo", "link", "speech_balloon", "sunny"
    ]

    public static let names: [String: String] = [
        "+1": "👍", "thumbsup": "👍", "-1": "👎", "thumbsdown": "👎",
        "smile": "🙂", "smiley": "😃", "grinning": "😁", "grin": "😁", "joy": "😂", "rofl": "🤣",
        "wink": "😉", "blush": "😊", "innocent": "😇", "heart_eyes": "😍", "kissing_heart": "😘",
        "thinking": "🤔", "thinking_face": "🤔", "neutral_face": "😐", "expressionless": "😑",
        "sunglasses": "😎", "sleeping": "😴", "mask": "😷", "cry": "😢", "sob": "😭", "rage": "😡",
        "scream": "😱", "exploding_head": "🤯", "partying_face": "🥳", "nerd_face": "🤓",
        "tada": "🎉", "confetti_ball": "🎊", "rocket": "🚀", "fire": "🔥", "sparkles": "✨",
        "star": "⭐", "star2": "🌟", "dizzy": "💫", "zap": "⚡", "boom": "💥", "collision": "💥",
        "heart": "❤️", "orange_heart": "🧡", "yellow_heart": "💛", "green_heart": "💚",
        "blue_heart": "💙", "purple_heart": "💜", "black_heart": "🖤", "broken_heart": "💔",
        "two_hearts": "💕", "sparkling_heart": "💖", "eyes": "👀", "clap": "👏", "raised_hands": "🙌",
        "pray": "🙏", "muscle": "💪", "ok_hand": "👌", "point_right": "👉", "point_left": "👈",
        "point_up": "👆", "point_down": "👇", "wave": "👋", "handshake": "🤝", "salute": "🫡",
        "white_check_mark": "✅", "check_mark": "✅", "heavy_check_mark": "✔️", "ballot_box_with_check": "☑️",
        "x": "❌", "warning": "⚠️", "no_entry": "⛔", "question": "❓", "exclamation": "❗",
        "bulb": "💡", "lock": "🔒", "unlock": "🔓", "key": "🔑", "bell": "🔔", "mega": "📣",
        "coffee": "☕", "tea": "🍵", "pizza": "🍕", "hamburger": "🍔", "beer": "🍺", "beers": "🍻",
        "cake": "🎂", "cookie": "🍪", "avocado": "🥑", "hundred": "💯", "poop": "💩", "hankey": "💩",
        "skull": "💀", "alien": "👽", "robot": "🤖", "ghost": "👻", "bug": "🐛", "wave_hand": "👋",
        "wrench": "🔧", "hammer": "🔨", "gear": "⚙️", "computer": "💻", "desktop_computer": "🖥️",
        "iphone": "📱", "email": "📧", "memo": "📝", "pencil": "📝", "pushpin": "📌", "paperclip": "📎",
        "link": "🔗", "mag": "🔍", "chart_with_upwards_trend": "📈", "chart_with_downwards_trend": "📉",
        "calendar": "📅", "clock1": "🕐", "hourglass": "⌛", "package": "📦", "art": "🎨",
        "speech_balloon": "💬", "thought_balloon": "💭", "white_circle": "⚪", "red_circle": "🔴",
        "green_circle": "🟢", "large_blue_circle": "🔵", "checkered_flag": "🏁", "trophy": "🏆",
        "medal": "🏅", "1st_place_medal": "🥇", "earth_americas": "🌎", "moon": "🌙", "crescent_moon": "🌙",
        "sunny": "☀️", "cloud": "☁️", "rainbow": "🌈", "snowflake": "❄️", "ocean": "🌊",
    ]

    public static func emoji(for name: String) -> String? {
        names[name.lowercased()]
    }

    public static func displayName(for name: String) -> String {
        emoji(for: name) ?? ":\(name):"
    }

    /// Replaces `:shortcode:` tokens with Unicode emoji when known. Unknown custom emoji are left untouched.
    public static func replacingShortcodes(in text: String) -> String {
        guard text.contains(":") else { return text }
        guard let regex = try? NSRegularExpression(pattern: ":([a-z0-9_+\\-]+):") else { return text }
        let ns = text as NSString
        var output = ""
        var cursor = 0
        for match in regex.matches(in: text, range: NSRange(location: 0, length: ns.length)) {
            guard let name = names[ns.substring(with: match.range(at: 1)).lowercased()] else { continue }
            output += ns.substring(with: NSRange(location: cursor, length: match.range.location - cursor))
            output += name
            cursor = match.range.location + match.range.length
        }
        output += ns.substring(from: cursor)
        return output
    }
}
