import Foundation

public enum RealtimeConnectionState: Equatable, Sendable {
    case disconnected
    case connecting
    case connected
    case reconnecting(attempt: Int)

    public var isConnected: Bool { self == .connected }
}

public struct TypingEvent: Equatable, Sendable {
    public var userId: String
    public var channelId: String
    public var parentId: String

    public init(userId: String, channelId: String, parentId: String = "") {
        self.userId = userId
        self.channelId = channelId
        self.parentId = parentId
    }
}

public struct PostedEvent: Sendable, Equatable {
    public var post: Post
    public var channelId: String
    public var teamId: String
    public var senderName: String
    public var channelType: String
    public var channelName: String
    public var channelDisplayName: String
    public var mentions: [String]

    public init(
        post: Post,
        channelId: String,
        teamId: String = "",
        senderName: String = "",
        channelType: String = "",
        channelName: String = "",
        channelDisplayName: String = "",
        mentions: [String] = []
    ) {
        self.post = post
        self.channelId = channelId
        self.teamId = teamId
        self.senderName = senderName
        self.channelType = channelType
        self.channelName = channelName
        self.channelDisplayName = channelDisplayName
        self.mentions = mentions
    }
}

public enum RealtimeEvent: Sendable, Equatable {
    case hello(serverVersion: String?)
    case posted(PostedEvent)
    case postEdited(Post)
    case postDeleted(Post)
    case reactionAdded(Reaction)
    case reactionRemoved(Reaction)
    case typing(TypingEvent)
    case statusChange(UserStatus)
    case preferencesChanged([Preference])
    case channelsChanged(reason: String)
    case unknown(name: String)
}

public enum RealtimeUpdate: Sendable {
    case state(RealtimeConnectionState)
    case event(RealtimeEvent)
    /// Emitted after a dropped connection is re-established; consumers should catch up on missed data.
    case reconnected
}

struct WebSocketBroadcast: Decodable, Sendable {
    var channelId: String?
    var teamId: String?
    var userId: String?
    var omitUsers: [String: Bool]?

    enum CodingKeys: String, CodingKey {
        case channelId = "channel_id"
        case teamId = "team_id"
        case userId = "user_id"
        case omitUsers = "omit_users"
    }
}

struct WebSocketEnvelope: Decodable, Sendable {
    var seq: Int?
    var event: String?
    var data: [String: JSONValue]?
    var broadcast: WebSocketBroadcast?
    var status: String?
}

public enum RealtimeEventParser {
    private static let decoder = JSONDecoder()

    /// Parses one raw WebSocket text frame into a typed event.
    public static func parse(_ data: Data) -> RealtimeEvent? {
        guard let envelope = try? decoder.decode(WebSocketEnvelope.self, from: data) else { return nil }
        guard let name = envelope.event else { return nil }
        let payload = envelope.data ?? [:]

        switch name {
        case "hello":
            return .hello(serverVersion: payload["server_version"]?.stringValue)

        case "posted":
            guard let post = decodeJSON(Post.self, from: payload["post"]),
                  let postData = try? JSONSerialization.jsonObject(with: Data((payload["post"]?.stringValue ?? "").utf8)) as? [String: Any]
            else { return nil }
            let mentions = decodeJSON([String].self, from: payload["mentions"]) ?? []
            let channelId = post.channelId.isEmpty ? (envelope.broadcast?.channelId ?? "") : post.channelId
            let teamId = payload["team_id"]?.stringValue ?? envelope.broadcast?.teamId ?? postData["team_id"] as? String ?? ""
            let event = PostedEvent(
                post: post,
                channelId: channelId,
                teamId: teamId,
                senderName: payload["sender_name"]?.stringValue ?? "",
                channelType: payload["channel_type"]?.stringValue ?? "",
                channelName: payload["channel_name"]?.stringValue ?? "",
                channelDisplayName: payload["channel_display_name"]?.stringValue ?? "",
                mentions: mentions
            )
            return .posted(event)

        case "post_edited":
            guard let post = decodeJSON(Post.self, from: payload["post"]) else { return nil }
            return .postEdited(post)

        case "post_deleted":
            guard let post = decodeJSON(Post.self, from: payload["post"]) else { return nil }
            return .postDeleted(post)

        case "reaction_added":
            guard let reaction = decodeJSON(Reaction.self, from: payload["reaction"]) else { return nil }
            return .reactionAdded(reaction)

        case "reaction_removed":
            guard let reaction = decodeJSON(Reaction.self, from: payload["reaction"]) else { return nil }
            return .reactionRemoved(reaction)

        case "typing":
            guard let channelId = payload["channel_id"]?.stringValue ?? envelope.broadcast?.channelId else { return nil }
            let userId = payload["user_id"]?.stringValue ?? envelope.broadcast?.userId ?? ""
            let parentId = payload["parent_id"]?.stringValue ?? ""
            return .typing(TypingEvent(userId: userId, channelId: channelId, parentId: parentId))

        case "status_change":
            let status = PresenceStatus(rawValue: (payload["status"]?.stringValue ?? "").lowercased()) ?? .offline
            let userId = payload["user_id"]?.stringValue ?? envelope.broadcast?.userId ?? ""
            guard !userId.isEmpty else { return nil }
            return .statusChange(UserStatus(userId: userId, status: status, manual: true))

        case "preferences_changed":
            let preferences = decodeJSON([Preference].self, from: payload["preferences"]) ?? []
            return .preferencesChanged(preferences)

        case "preferences_deleted":
            return .preferencesChanged([])

        case "channel_created", "channel_updated", "channel_deleted", "channel_restored",
             "direct_added", "group_added", "user_added", "user_removed",
             "channel_member_updated", "channel_member_removed", "channel_member_added":
            return .channelsChanged(reason: name)

        case "channel_viewed", "post_unread":
            return nil

        default:
            return .unknown(name: name)
        }
    }

    private static func decodeJSON<T: Decodable>(_ type: T.Type, from value: JSONValue?) -> T? {
        guard let raw = value?.stringValue, let data = raw.data(using: .utf8) else { return nil }
        return try? decoder.decode(T.self, from: data)
    }
}
