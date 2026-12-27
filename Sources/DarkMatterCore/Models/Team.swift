import Foundation

public struct Team: Codable, Identifiable, Hashable, Sendable {
    public var id: String
    public var displayName: String
    public var name: String
    public var description: String
    public var email: String
    public var type: String
    public var allowedDomains: String
    public var inviteId: String
    public var allowOpenInvite: Bool
    public var companyName: String
    public var createdAt: Int64
    public var updatedAt: Int64
    public var deleteAt: Int64

    public init(
        id: String,
        displayName: String,
        name: String,
        description: String = "",
        email: String = "",
        type: String = "O",
        allowOpenInvite: Bool = true,
        companyName: String = "",
        createdAt: Int64 = 0,
        updatedAt: Int64 = 0,
        deleteAt: Int64 = 0
    ) {
        self.id = id
        self.displayName = displayName
        self.name = name
        self.description = description
        self.email = email
        self.type = type
        self.allowedDomains = ""
        self.inviteId = ""
        self.allowOpenInvite = allowOpenInvite
        self.companyName = companyName
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.deleteAt = deleteAt
    }

    enum CodingKeys: String, CodingKey {
        case id, name, description, email, type
        case displayName = "display_name"
        case allowedDomains = "allowed_domains"
        case inviteId = "invite_id"
        case allowOpenInvite = "allow_open_invite"
        case companyName = "company_name"
        case createdAt = "create_at"
        case updatedAt = "update_at"
        case deleteAt = "delete_at"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = c.decodeString(.id)
        displayName = c.decodeLenient(String.self, forKey: .displayName) ?? ""
        name = c.decodeLenient(String.self, forKey: .name) ?? ""
        description = c.decodeLenient(String.self, forKey: .description) ?? ""
        email = c.decodeLenient(String.self, forKey: .email) ?? ""
        type = c.decodeLenient(String.self, forKey: .type) ?? "O"
        allowedDomains = c.decodeLenient(String.self, forKey: .allowedDomains) ?? ""
        inviteId = c.decodeLenient(String.self, forKey: .inviteId) ?? ""
        allowOpenInvite = c.decodeLenient(Bool.self, forKey: .allowOpenInvite) ?? false
        companyName = c.decodeLenient(String.self, forKey: .companyName) ?? ""
        createdAt = c.decodeLenient(Int64.self, forKey: .createdAt) ?? 0
        updatedAt = c.decodeLenient(Int64.self, forKey: .updatedAt) ?? 0
        deleteAt = c.decodeLenient(Int64.self, forKey: .deleteAt) ?? 0
    }

    public var initials: String {
        let words = displayName.split(separator: " ").prefix(2)
        let result = words.compactMap { $0.first }.map(String.init).joined().uppercased()
        return result.isEmpty ? String(name.prefix(2)).uppercased() : result
    }
}
