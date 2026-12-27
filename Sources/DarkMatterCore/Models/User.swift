import Foundation

public struct User: Codable, Identifiable, Hashable, Sendable {
    public var id: String
    public var username: String
    public var email: String?
    public var firstName: String?
    public var lastName: String?
    public var nickname: String?
    public var position: String?
    public var roles: String
    public var locale: String?
    public var emailVerified: Bool
    public var authService: String
    public var lastActivityAt: Int64
    public var props: [String: String]
    public var timezone: [String: String]?
    public var isBot: Bool
    public var deleteAt: Int64

    public init(
        id: String,
        username: String,
        email: String? = nil,
        firstName: String? = nil,
        lastName: String? = nil,
        nickname: String? = nil,
        position: String? = nil,
        roles: String = "system_user",
        locale: String? = nil,
        emailVerified: Bool = true,
        authService: String = "",
        lastActivityAt: Int64 = 0,
        props: [String: String] = [:],
        timezone: [String: String]? = nil,
        isBot: Bool = false,
        deleteAt: Int64 = 0
    ) {
        self.id = id
        self.username = username
        self.email = email
        self.firstName = firstName
        self.lastName = lastName
        self.nickname = nickname
        self.position = position
        self.roles = roles
        self.locale = locale
        self.emailVerified = emailVerified
        self.authService = authService
        self.lastActivityAt = lastActivityAt
        self.props = props
        self.timezone = timezone
        self.isBot = isBot
        self.deleteAt = deleteAt
    }

    enum CodingKeys: String, CodingKey {
        case id, username, email, nickname, position, roles, locale, timezone, props
        case firstName = "first_name"
        case lastName = "last_name"
        case emailVerified = "email_verified"
        case authService = "auth_service"
        case lastActivityAt = "last_activity_at"
        case isBot = "is_bot"
        case deleteAt = "delete_at"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = c.decodeString(.id)
        username = c.decodeString(.username)
        email = c.decodeLenient(String.self, forKey: .email)
        firstName = c.decodeLenient(String.self, forKey: .firstName)
        lastName = c.decodeLenient(String.self, forKey: .lastName)
        nickname = c.decodeLenient(String.self, forKey: .nickname)
        position = c.decodeLenient(String.self, forKey: .position)
        roles = c.decodeLenient(String.self, forKey: .roles) ?? "system_user"
        locale = c.decodeLenient(String.self, forKey: .locale)
        emailVerified = c.decodeLenient(Bool.self, forKey: .emailVerified) ?? false
        authService = c.decodeLenient(String.self, forKey: .authService) ?? ""
        lastActivityAt = c.decodeLenient(Int64.self, forKey: .lastActivityAt) ?? 0
        props = c.decodeLenient([String: String].self, forKey: .props) ?? [:]
        timezone = c.decodeLenient([String: String].self, forKey: .timezone)
        isBot = c.decodeLenient(Bool.self, forKey: .isBot) ?? false
        deleteAt = c.decodeLenient(Int64.self, forKey: .deleteAt) ?? 0
    }

    /// Friendly name following Mattermost's precedence: nickname, full name, username.
    public var displayName: String {
        if let nickname, !nickname.trimmingCharacters(in: .whitespaces).isEmpty { return nickname }
        let full = [firstName, lastName].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " ")
        return full.isEmpty ? username : full
    }

    public var initials: String {
        let parts = [firstName, lastName].compactMap { $0 }.filter { !$0.isEmpty }
        if parts.count >= 2 {
            return String(parts[0].prefix(1) + parts[1].prefix(1)).uppercased()
        }
        if let first = parts.first, first.count > 1 {
            return String(first.prefix(2)).uppercased()
        }
        if let first = parts.first, let last = username.first {
            return String(first.prefix(1) + String(last)).uppercased()
        }
        let cleaned = username.replacingOccurrences(of: "[^A-Za-z0-9]", with: "", options: .regularExpression)
        return String(cleaned.prefix(2)).uppercased()
    }

    private var roleSet: Set<String> {
        // Mattermost returns space-separated roles; tolerate commas from older payloads.
        Set(roles.components(separatedBy: CharacterSet(charactersIn: " ,")).filter { !$0.isEmpty })
    }

    public var isSystemAdmin: Bool { roleSet.contains("system_admin") }
    public var isGuest: Bool { roleSet.contains("system_guest") }
}
