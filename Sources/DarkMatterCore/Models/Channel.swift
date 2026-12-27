import Foundation

public enum ChannelType: String, Codable, Sendable, Hashable {
    case open = "O"
    case privateChannel = "P"
    case direct = "D"
    case group = "G"

    public init(from decoder: Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        self = ChannelType(rawValue: raw) ?? .open
    }
}

public struct Channel: Codable, Identifiable, Hashable, Sendable {
    public var id: String
    public var createAt: Int64
    public var updateAt: Int64
    public var deleteAt: Int64
    public var teamId: String
    public var type: ChannelType
    public var displayName: String
    public var name: String
    public var header: String
    public var purpose: String
    public var lastPostAt: Int64
    public var totalMsgCount: Int64
    public var creatorId: String

    public init(
        id: String,
        teamId: String,
        type: ChannelType,
        displayName: String,
        name: String,
        header: String = "",
        purpose: String = "",
        lastPostAt: Int64 = 0,
        totalMsgCount: Int64 = 0,
        creatorId: String = "",
        createAt: Int64 = 0,
        updateAt: Int64 = 0,
        deleteAt: Int64 = 0
    ) {
        self.id = id
        self.createAt = createAt
        self.updateAt = updateAt
        self.deleteAt = deleteAt
        self.teamId = teamId
        self.type = type
        self.displayName = displayName
        self.name = name
        self.header = header
        self.purpose = purpose
        self.lastPostAt = lastPostAt
        self.totalMsgCount = totalMsgCount
        self.creatorId = creatorId
    }

    enum CodingKeys: String, CodingKey {
        case id, type, name, header, purpose
        case createAt = "create_at"
        case updateAt = "update_at"
        case deleteAt = "delete_at"
        case teamId = "team_id"
        case displayName = "display_name"
        case lastPostAt = "last_post_at"
        case totalMsgCount = "total_msg_count"
        case creatorId = "creator_id"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = c.decodeString(.id)
        createAt = c.decodeLenient(Int64.self, forKey: .createAt) ?? 0
        updateAt = c.decodeLenient(Int64.self, forKey: .updateAt) ?? 0
        deleteAt = c.decodeLenient(Int64.self, forKey: .deleteAt) ?? 0
        teamId = c.decodeLenient(String.self, forKey: .teamId) ?? ""
        type = c.decodeLenient(ChannelType.self, forKey: .type) ?? .open
        displayName = c.decodeLenient(String.self, forKey: .displayName) ?? ""
        name = c.decodeLenient(String.self, forKey: .name) ?? ""
        header = c.decodeLenient(String.self, forKey: .header) ?? ""
        purpose = c.decodeLenient(String.self, forKey: .purpose) ?? ""
        lastPostAt = c.decodeLenient(Int64.self, forKey: .lastPostAt) ?? 0
        totalMsgCount = c.decodeLenient(Int64.self, forKey: .totalMsgCount) ?? 0
        creatorId = c.decodeLenient(String.self, forKey: .creatorId) ?? ""
    }

    public var isDirect: Bool { type == .direct }
    public var isGroup: Bool { type == .group }
    public var isPrivate: Bool { type == .privateChannel }
    public var isOpen: Bool { type == .open }
    public var isArchived: Bool { deleteAt > 0 }
    public var isDirectOrGroup: Bool { isDirect || isGroup }

    /// For DMs and GMs, Mattermost stores participant user IDs in `name`, joined by `__`.
    public var participantIDs: [String] {
        guard isDirectOrGroup else { return [] }
        return name.components(separatedBy: "__").filter { !$0.isEmpty }
    }

    public func otherParticipantIDs(currentUserID: String) -> [String] {
        participantIDs.filter { $0 != currentUserID }
    }
}

public struct ChannelMember: Codable, Hashable, Sendable {
    public var channelId: String
    public var userId: String
    public var roles: String
    public var lastViewedAt: Int64
    public var msgCount: Int64
    public var mentionCount: Int64
    public var notifyProps: [String: String]
    public var lastUpdateAt: Int64

    public init(
        channelId: String,
        userId: String,
        roles: String = "",
        lastViewedAt: Int64 = 0,
        msgCount: Int64 = 0,
        mentionCount: Int64 = 0,
        notifyProps: [String: String] = [:],
        lastUpdateAt: Int64 = 0
    ) {
        self.channelId = channelId
        self.userId = userId
        self.roles = roles
        self.lastViewedAt = lastViewedAt
        self.msgCount = msgCount
        self.mentionCount = mentionCount
        self.notifyProps = notifyProps
        self.lastUpdateAt = lastUpdateAt
    }

    enum CodingKeys: String, CodingKey {
        case roles
        case channelId = "channel_id"
        case userId = "user_id"
        case lastViewedAt = "last_viewed_at"
        case msgCount = "msg_count"
        case mentionCount = "mention_count"
        case notifyProps = "notify_props"
        case lastUpdateAt = "last_update_at"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        channelId = c.decodeString(.channelId)
        userId = c.decodeString(.userId)
        roles = c.decodeLenient(String.self, forKey: .roles) ?? ""
        lastViewedAt = c.decodeLenient(Int64.self, forKey: .lastViewedAt) ?? 0
        msgCount = c.decodeLenient(Int64.self, forKey: .msgCount) ?? 0
        mentionCount = c.decodeLenient(Int64.self, forKey: .mentionCount) ?? 0
        notifyProps = c.decodeLenient([String: String].self, forKey: .notifyProps) ?? [:]
        lastUpdateAt = c.decodeLenient(Int64.self, forKey: .lastUpdateAt) ?? 0
    }

    /// Mattermost mutes a channel by turning off desktop and push notifications.
    public var isMuted: Bool {
        let desktop = notifyProps["desktop"] ?? "default"
        let push = notifyProps["push"] ?? "default"
        return desktop == "none" && (push == "none" || push == "default" || push.isEmpty)
    }
}

/// Payload for `PUT /channels/{channel_id}/members/{user_id}/notify_props`.
public struct ChannelNotifyProps: Codable, Sendable, Hashable {
    public var desktop: String
    public var email: String
    public var markUnread: String
    public var push: String
    public var ignoreChannelMentions: String

    enum CodingKeys: String, CodingKey {
        case desktop, email, push
        case markUnread = "mark_unread"
        case ignoreChannelMentions = "ignore_channel_mentions"
    }

    public init(desktop: String = "mention", email: String = "true", markUnread: String = "all", push: String = "mention", ignoreChannelMentions: String = "default") {
        self.desktop = desktop
        self.email = email
        self.markUnread = markUnread
        self.push = push
        self.ignoreChannelMentions = ignoreChannelMentions
    }

    public static let muted = ChannelNotifyProps(desktop: "none", email: "false", markUnread: "mention", push: "none")
    public static let unmuted = ChannelNotifyProps(desktop: "mention", email: "true", markUnread: "all", push: "mention")

    public var asDictionary: [String: String] {
        [
            "desktop": desktop,
            "email": email,
            "mark_unread": markUnread,
            "push": push,
            "ignore_channel_mentions": ignoreChannelMentions,
        ]
    }
}
