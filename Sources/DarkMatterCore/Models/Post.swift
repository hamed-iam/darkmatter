import Foundation

public struct Reaction: Codable, Identifiable, Hashable, Sendable {
    public var userId: String
    public var postId: String
    public var emojiName: String
    public var createAt: Int64
    public var updateAt: Int64
    public var remoteId: String?
    public var channelId: String?

    public var id: String { "\(postId)-\(emojiName)-\(userId)" }

    public init(userId: String, postId: String, emojiName: String, createAt: Int64 = 0, updateAt: Int64 = 0, remoteId: String? = nil, channelId: String? = nil) {
        self.userId = userId
        self.postId = postId
        self.emojiName = emojiName
        self.createAt = createAt
        self.updateAt = updateAt
        self.remoteId = remoteId
        self.channelId = channelId
    }

    enum CodingKeys: String, CodingKey {
        case userId = "user_id"
        case postId = "post_id"
        case emojiName = "emoji_name"
        case createAt = "create_at"
        case updateAt = "update_at"
        case remoteId = "remote_id"
        case channelId = "channel_id"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        userId = c.decodeString(.userId)
        postId = c.decodeString(.postId)
        emojiName = c.decodeString(.emojiName)
        createAt = c.decodeLenient(Int64.self, forKey: .createAt) ?? 0
        updateAt = c.decodeLenient(Int64.self, forKey: .updateAt) ?? 0
        remoteId = c.decodeLenient(String.self, forKey: .remoteId)
        channelId = c.decodeLenient(String.self, forKey: .channelId)
    }
}

public struct FileInfo: Codable, Identifiable, Hashable, Sendable {
    public var id: String
    public var userId: String
    public var channelId: String
    public var createAt: Int64
    public var updateAt: Int64
    public var deleteAt: Int64
    public var name: String
    public var fileExtension: String
    public var size: Int64
    public var mimeType: String
    public var width: Int
    public var height: Int
    public var hasPreview: Bool

    public init(
        id: String,
        userId: String = "",
        channelId: String = "",
        name: String,
        fileExtension: String = "",
        size: Int64 = 0,
        mimeType: String = "application/octet-stream",
        width: Int = 0,
        height: Int = 0,
        hasPreview: Bool = false,
        createAt: Int64 = 0,
        updateAt: Int64 = 0,
        deleteAt: Int64 = 0
    ) {
        self.id = id
        self.userId = userId
        self.channelId = channelId
        self.createAt = createAt
        self.updateAt = updateAt
        self.deleteAt = deleteAt
        self.name = name
        self.fileExtension = fileExtension
        self.size = size
        self.mimeType = mimeType
        self.width = width
        self.height = height
        self.hasPreview = hasPreview
    }

    enum CodingKeys: String, CodingKey {
        case id, name, size, width, height
        case userId = "user_id"
        case channelId = "channel_id"
        case createAt = "create_at"
        case updateAt = "update_at"
        case deleteAt = "delete_at"
        case fileExtension = "extension"
        case mimeType = "mime_type"
        case hasPreview = "has_preview"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = c.decodeString(.id)
        userId = c.decodeLenient(String.self, forKey: .userId) ?? ""
        channelId = c.decodeLenient(String.self, forKey: .channelId) ?? ""
        createAt = c.decodeLenient(Int64.self, forKey: .createAt) ?? 0
        updateAt = c.decodeLenient(Int64.self, forKey: .updateAt) ?? 0
        deleteAt = c.decodeLenient(Int64.self, forKey: .deleteAt) ?? 0
        name = c.decodeLenient(String.self, forKey: .name) ?? "file"
        fileExtension = c.decodeLenient(String.self, forKey: .fileExtension) ?? ""
        size = c.decodeLenient(Int64.self, forKey: .size) ?? 0
        mimeType = c.decodeLenient(String.self, forKey: .mimeType) ?? "application/octet-stream"
        width = c.decodeLenient(Int.self, forKey: .width) ?? 0
        height = c.decodeLenient(Int.self, forKey: .height) ?? 0
        hasPreview = c.decodeLenient(Bool.self, forKey: .hasPreview) ?? false
    }

    public var isImage: Bool {
        let lowered = mimeType.lowercased()
        return lowered.hasPrefix("image/") && !lowered.contains("svg")
    }

    public var isSvg: Bool { mimeType.lowercased().contains("svg") }

    public var formattedSize: String {
        ByteCountFormatter.string(fromByteCount: size, countStyle: .file)
    }
}

public struct PostPriority: Codable, Hashable, Sendable {
    public var priority: String
    public var requestedAck: Bool?
    public var persistentNotifications: Bool?

    public init(priority: String, requestedAck: Bool? = nil, persistentNotifications: Bool? = nil) {
        self.priority = priority
        self.requestedAck = requestedAck
        self.persistentNotifications = persistentNotifications
    }

    enum CodingKeys: String, CodingKey {
        case priority
        case requestedAck = "requested_ack"
        case persistentNotifications = "persistent_notifications"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        priority = c.decodeLenient(String.self, forKey: .priority) ?? ""
        requestedAck = c.decodeLenient(Bool.self, forKey: .requestedAck)
        persistentNotifications = c.decodeLenient(Bool.self, forKey: .persistentNotifications)
    }
}

public enum MessagePriority: String, CaseIterable, Identifiable, Sendable {
    case standard
    case important
    case urgent

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .standard: return "Standard"
        case .important: return "Important"
        case .urgent: return "Urgent"
        }
    }

    public var symbolName: String {
        switch self {
        case .standard: return "minus.circle"
        case .important: return "flag.fill"
        case .urgent: return "exclamationmark.triangle.fill"
        }
    }

    public var postPriority: PostPriority? {
        self == .standard ? nil : PostPriority(priority: rawValue)
    }

    public init?(postPriority: PostPriority) {
        guard let value = MessagePriority(rawValue: postPriority.priority) else { return nil }
        self = value
    }
}

public struct PostMetadata: Codable, Hashable, Sendable {
    public var reactions: [Reaction]
    public var files: [FileInfo]?
    public var priority: PostPriority?

    public init(reactions: [Reaction] = [], files: [FileInfo]? = nil, priority: PostPriority? = nil) {
        self.reactions = reactions
        self.files = files
        self.priority = priority
    }

    enum CodingKeys: String, CodingKey {
        case reactions, files, priority
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        reactions = c.decodeLenient([Reaction].self, forKey: .reactions) ?? []
        files = c.decodeLenient([FileInfo].self, forKey: .files)
        priority = c.decodeLenient(PostPriority.self, forKey: .priority)
    }
}

public struct Post: Codable, Identifiable, Hashable, Sendable {
    public var id: String
    public var createAt: Int64
    public var updateAt: Int64
    public var deleteAt: Int64
    public var editAt: Int64
    public var isPinned: Bool
    public var userId: String
    public var channelId: String
    public var rootId: String
    public var originalId: String
    public var message: String
    public var type: String
    public var props: [String: JSONValue]
    public var hashtags: String
    public var pendingPostId: String
    public var fileIds: [String]
    public var metadata: PostMetadata?
    public var replyCount: Int
    public var lastReplyAt: Int64
    public var participants: [User]?

    public init(
        id: String,
        createAt: Int64,
        updateAt: Int64 = 0,
        deleteAt: Int64 = 0,
        editAt: Int64 = 0,
        isPinned: Bool = false,
        userId: String,
        channelId: String,
        rootId: String = "",
        originalId: String = "",
        message: String,
        type: String = "",
        props: [String: JSONValue] = [:],
        hashtags: String = "",
        pendingPostId: String = "",
        fileIds: [String] = [],
        metadata: PostMetadata? = nil,
        replyCount: Int = 0,
        lastReplyAt: Int64 = 0,
        participants: [User]? = nil
    ) {
        self.id = id
        self.createAt = createAt
        self.updateAt = updateAt
        self.deleteAt = deleteAt
        self.editAt = editAt
        self.isPinned = isPinned
        self.userId = userId
        self.channelId = channelId
        self.rootId = rootId
        self.originalId = originalId
        self.message = message
        self.type = type
        self.props = props
        self.hashtags = hashtags
        self.pendingPostId = pendingPostId
        self.fileIds = fileIds
        self.metadata = metadata
        self.replyCount = replyCount
        self.lastReplyAt = lastReplyAt
        self.participants = participants
    }

    enum CodingKeys: String, CodingKey {
        case id, message, type, props, hashtags, metadata, participants
        case createAt = "create_at"
        case updateAt = "update_at"
        case deleteAt = "delete_at"
        case editAt = "edit_at"
        case isPinned = "is_pinned"
        case userId = "user_id"
        case channelId = "channel_id"
        case rootId = "root_id"
        case originalId = "original_id"
        case pendingPostId = "pending_post_id"
        case fileIds = "file_ids"
        case replyCount = "reply_count"
        case lastReplyAt = "last_reply_at"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = c.decodeString(.id)
        createAt = c.decodeLenient(Int64.self, forKey: .createAt) ?? 0
        updateAt = c.decodeLenient(Int64.self, forKey: .updateAt) ?? 0
        deleteAt = c.decodeLenient(Int64.self, forKey: .deleteAt) ?? 0
        editAt = c.decodeLenient(Int64.self, forKey: .editAt) ?? 0
        isPinned = c.decodeLenient(Bool.self, forKey: .isPinned) ?? false
        userId = c.decodeString(.userId)
        channelId = c.decodeString(.channelId)
        rootId = c.decodeLenient(String.self, forKey: .rootId) ?? ""
        originalId = c.decodeLenient(String.self, forKey: .originalId) ?? ""
        message = c.decodeLenient(String.self, forKey: .message) ?? ""
        type = c.decodeLenient(String.self, forKey: .type) ?? ""
        props = c.decodeLenient([String: JSONValue].self, forKey: .props) ?? [:]
        hashtags = c.decodeLenient(String.self, forKey: .hashtags) ?? ""
        pendingPostId = c.decodeLenient(String.self, forKey: .pendingPostId) ?? ""
        let decodedFileIds = c.decodeLenient([String].self, forKey: .fileIds) ?? []
        metadata = c.decodeLenient(PostMetadata.self, forKey: .metadata)
        fileIds = decodedFileIds.isEmpty ? (metadata?.files?.map(\.id) ?? []) : decodedFileIds
        replyCount = c.decodeLenient(Int.self, forKey: .replyCount) ?? 0
        lastReplyAt = c.decodeLenient(Int64.self, forKey: .lastReplyAt) ?? 0
        participants = c.decodeLenient([User].self, forKey: .participants)
    }

    public var isReply: Bool { !rootId.isEmpty }
    public var isSystemMessage: Bool { !type.isEmpty }
    public var isDeleted: Bool { deleteAt > 0 || (props["delete_at"]?.stringValue ?? "0") != "0" }
    public var wasEdited: Bool { editAt > 0 || updateAt > createAt + 1000 }
    public var reactions: [Reaction] { metadata?.reactions ?? [] }
    public var files: [FileInfo] { metadata?.files ?? [] }
    public var messagePriority: MessagePriority? { metadata?.priority.flatMap { MessagePriority(postPriority: $0) } }
    public var isPending: Bool { id.hasPrefix("pending-") || (props["_dm_pending"]?.boolValue ?? false) }
    public var didFailToSend: Bool { props["_dm_failed"]?.boolValue ?? false }

    public func hasReacted(_ emoji: String, userId: String) -> Bool {
        reactions.contains { $0.emojiName == emoji && $0.userId == userId }
    }

    public func withProps(_ updates: [String: JSONValue], removing removeKeys: [String] = []) -> Post {
        var copy = self
        for key in removeKeys { copy.props.removeValue(forKey: key) }
        for (key, value) in updates { copy.props[key] = value }
        return copy
    }
}

public struct PostList: Codable, Sendable {
    public var order: [String]
    public var posts: [String: Post]
    public var nextPostId: String
    public var prevPostId: String
    public var hasNext: Bool
    public var firstInaccessiblePostTime: Int64?

    public init(order: [String] = [], posts: [String: Post] = [:], nextPostId: String = "", prevPostId: String = "", hasNext: Bool = false, firstInaccessiblePostTime: Int64? = nil) {
        self.order = order
        self.posts = posts
        self.nextPostId = nextPostId
        self.prevPostId = prevPostId
        self.hasNext = hasNext
        self.firstInaccessiblePostTime = firstInaccessiblePostTime
    }

    enum CodingKeys: String, CodingKey {
        case order, posts, hasNext
        case nextPostId = "next_post_id"
        case prevPostId = "prev_post_id"
        case firstInaccessiblePostTime = "first_inaccessible_post_time"
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(order, forKey: .order)
        try c.encode(posts, forKey: .posts)
        try c.encode(nextPostId, forKey: .nextPostId)
        try c.encode(prevPostId, forKey: .prevPostId)
        try c.encode(hasNext, forKey: .hasNext)
        try c.encodeIfPresent(firstInaccessiblePostTime, forKey: .firstInaccessiblePostTime)
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        order = c.decodeLenient([String].self, forKey: .order) ?? []
        posts = c.decodeLenient([String: Post].self, forKey: .posts) ?? [:]
        nextPostId = c.decodeLenient(String.self, forKey: .nextPostId) ?? ""
        prevPostId = c.decodeLenient(String.self, forKey: .prevPostId) ?? ""
        hasNext = c.decodeLenient(Bool.self, forKey: .hasNext) ?? false
        firstInaccessiblePostTime = c.decodeLenient(Int64.self, forKey: .firstInaccessiblePostTime)
    }

    /// Posts in the server's order (newest first), skipping references missing from the map.
    public var orderedPosts: [Post] {
        order.compactMap { posts[$0] }
    }
}

public struct FileUploadResponse: Codable, Sendable {
    public var fileInfos: [FileInfo]
    public var clientIds: [String]

    enum CodingKeys: String, CodingKey {
        case fileInfos = "file_infos"
        case clientIds = "client_ids"
    }

    public init(fileInfos: [FileInfo] = [], clientIds: [String] = []) {
        self.fileInfos = fileInfos
        self.clientIds = clientIds
    }
}

public struct LoginResult: Sendable, Equatable {
    public var user: User
    public var token: String

    public init(user: User, token: String) {
        self.user = user
        self.token = token
    }
}
