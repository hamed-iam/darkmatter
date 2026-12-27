import Foundation

public struct Preference: Codable, Hashable, Sendable, Identifiable {
    public var userId: String
    public var category: String
    public var name: String
    public var value: String

    public var id: String { "\(category)/\(name)" }

    public init(userId: String, category: String, name: String, value: String) {
        self.userId = userId
        self.category = category
        self.name = name
        self.value = value
    }

    enum CodingKeys: String, CodingKey {
        case category, name, value
        case userId = "user_id"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        userId = c.decodeLenient(String.self, forKey: .userId) ?? ""
        category = c.decodeString(.category)
        name = c.decodeString(.name)
        value = c.decodeString(.value)
    }
}

public enum PreferenceCategory {
    public static let favoriteChannel = "favorite_channel"
    public static let theme = "theme"
    public static let displayName = "name_format"
    public static let notifyDesktop = "notify_desktop"
}
