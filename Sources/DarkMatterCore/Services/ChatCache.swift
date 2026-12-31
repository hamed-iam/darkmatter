import Foundation

/// A serializable snapshot of the chat state so the app can paint instantly on launch and work offline.
public struct CachedState: Codable, Sendable {
    public var teams: [Team]
    public var channelsByTeam: [String: [Channel]]
    public var membersByChannel: [String: ChannelMember]
    public var postsByChannel: [String: [Post]]
    public var hasMoreHistory: [String: Bool]
    public var users: [String: User]
    public var statuses: [String: PresenceStatus]
    public var preferences: [Preference]
    public var drafts: [String: String]
    public var selectedTeamID: String?
    public var selectedChannelID: String?
    public var lastChannelByTeam: [String: String]
    public var myStatus: PresenceStatus
    public var notificationMode: NotificationMode?
    public var notificationSoundEnabled: Bool
    public var notificationShowPreview: Bool
    public var notificationKeywords: [String]
    public var notificationDesktopEnabled: Bool
    public var savedAt: Int64

    public init(
        teams: [Team] = [],
        channelsByTeam: [String: [Channel]] = [:],
        membersByChannel: [String: ChannelMember] = [:],
        postsByChannel: [String: [Post]] = [:],
        hasMoreHistory: [String: Bool] = [:],
        users: [String: User] = [:],
        statuses: [String: PresenceStatus] = [:],
        preferences: [Preference] = [],
        drafts: [String: String] = [:],
        selectedTeamID: String? = nil,
        selectedChannelID: String? = nil,
        lastChannelByTeam: [String: String] = [:],
        myStatus: PresenceStatus = .online,
        notificationMode: NotificationMode? = nil,
        notificationSoundEnabled: Bool = true,
        notificationShowPreview: Bool = true,
        notificationKeywords: [String] = [],
        notificationDesktopEnabled: Bool = true,
        savedAt: Int64 = 0
    ) {
        self.teams = teams
        self.channelsByTeam = channelsByTeam
        self.membersByChannel = membersByChannel
        self.postsByChannel = postsByChannel
        self.hasMoreHistory = hasMoreHistory
        self.users = users
        self.statuses = statuses
        self.preferences = preferences
        self.drafts = drafts
        self.selectedTeamID = selectedTeamID
        self.selectedChannelID = selectedChannelID
        self.lastChannelByTeam = lastChannelByTeam
        self.myStatus = myStatus
        self.notificationMode = notificationMode
        self.notificationSoundEnabled = notificationSoundEnabled
        self.notificationShowPreview = notificationShowPreview
        self.notificationKeywords = notificationKeywords
        self.notificationDesktopEnabled = notificationDesktopEnabled
        self.savedAt = savedAt
    }

    private enum CodingKeys: String, CodingKey {
        case teams, channelsByTeam, membersByChannel, postsByChannel, hasMoreHistory
        case users, statuses, preferences, drafts, selectedTeamID, selectedChannelID
        case lastChannelByTeam, myStatus, savedAt
        case notificationMode, notificationSoundEnabled, notificationShowPreview, notificationKeywords
        case notificationDesktopEnabled
    }

    /// Backward-compatible decoding: notification preferences were added after the first cache format.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        teams = (try? c.decode([Team].self, forKey: .teams)) ?? []
        channelsByTeam = (try? c.decode([String: [Channel]].self, forKey: .channelsByTeam)) ?? [:]
        membersByChannel = (try? c.decode([String: ChannelMember].self, forKey: .membersByChannel)) ?? [:]
        postsByChannel = (try? c.decode([String: [Post]].self, forKey: .postsByChannel)) ?? [:]
        hasMoreHistory = (try? c.decode([String: Bool].self, forKey: .hasMoreHistory)) ?? [:]
        users = (try? c.decode([String: User].self, forKey: .users)) ?? [:]
        statuses = (try? c.decode([String: PresenceStatus].self, forKey: .statuses)) ?? [:]
        preferences = (try? c.decode([Preference].self, forKey: .preferences)) ?? []
        drafts = (try? c.decode([String: String].self, forKey: .drafts)) ?? [:]
        selectedTeamID = try? c.decodeIfPresent(String.self, forKey: .selectedTeamID)
        selectedChannelID = try? c.decodeIfPresent(String.self, forKey: .selectedChannelID)
        lastChannelByTeam = (try? c.decode([String: String].self, forKey: .lastChannelByTeam)) ?? [:]
        myStatus = (try? c.decode(PresenceStatus.self, forKey: .myStatus)) ?? .online
        notificationMode = try? c.decodeIfPresent(NotificationMode.self, forKey: .notificationMode)
        notificationSoundEnabled = (try? c.decodeIfPresent(Bool.self, forKey: .notificationSoundEnabled)) ?? true
        notificationShowPreview = (try? c.decodeIfPresent(Bool.self, forKey: .notificationShowPreview)) ?? true
        notificationKeywords = (try? c.decode([String].self, forKey: .notificationKeywords)) ?? []
        notificationDesktopEnabled = (try? c.decodeIfPresent(Bool.self, forKey: .notificationDesktopEnabled)) ?? true
        savedAt = (try? c.decode(Int64.self, forKey: .savedAt)) ?? 0
    }
}

public protocol ChatCache: Sendable {
    func load(key: String) async -> CachedState?
    func save(_ state: CachedState, key: String) async
    func clear(key: String) async
}

/// JSON-file cache in Application Support. Atomic writes, bounded by the caller; failures are non-fatal.
public actor FileChatCache: ChatCache {
    public nonisolated let directory: URL

    public init(directory: URL? = nil) {
        if let directory {
            self.directory = directory
        } else {
            let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? FileManager.default.temporaryDirectory
            self.directory = base.appendingPathComponent("DarkMatter", isDirectory: true).appendingPathComponent("cache", isDirectory: true)
        }
    }

    private func fileURL(for key: String) -> URL {
        directory.appendingPathComponent("\(key).json", isDirectory: false)
    }

    public func load(key: String) async -> CachedState? {
        let url = fileURL(for: key)
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(CachedState.self, from: data)
    }

    public func save(_ state: CachedState, key: String) async {
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let data = try JSONEncoder().encode(state)
            try data.write(to: fileURL(for: key), options: [.atomic])
        } catch {
            // Cache writes are best-effort; never disrupt the UI for disk errors.
        }
    }

    public func clear(key: String) async {
        try? FileManager.default.removeItem(at: fileURL(for: key))
    }

    public func clearAll() async {
        try? FileManager.default.removeItem(at: directory)
    }
}

/// In-memory cache for tests and previews.
public actor InMemoryChatCache: ChatCache {
    private var storage: [String: CachedState] = [:]

    public init() {}

    public func load(key: String) async -> CachedState? { storage[key] }
    public func save(_ state: CachedState, key: String) async { storage[key] = state }
    public func clear(key: String) async { storage[key] = nil }
}
