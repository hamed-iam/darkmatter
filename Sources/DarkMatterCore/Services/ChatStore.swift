import Foundation
import Observation

public enum StorePhase: Equatable, Sendable {
    case idle
    case loading
    case ready
    case failed(String)
}

/// The single source of truth for the signed-in client.
///
/// `ChatStore` is platform-neutral and UI-framework-agnostic: the SwiftUI app, the CLI and
/// tests all drive the same store. It owns optimistic updates, unread accounting, notification
/// policy decisions and the (debounced) on-disk cache.
@MainActor
@Observable
public final class ChatStore {
    // MARK: - Published state

    public private(set) var phase: StorePhase = .idle
    public private(set) var currentUser: User?
    public private(set) var serverURL: URL?

    public private(set) var teams: [Team] = []
    public private(set) var selectedTeamID: String?
    public private(set) var channelsByTeam: [String: [Channel]] = [:]
    public private(set) var teamUsers: [String: [User]] = [:]
    /// One-shot focus handoff used by Quick Switcher to focus the composer after navigation.
    public var composerFocusChannelID: String?
    public var composerFocusTick: Int = 0

    public private(set) var membersByChannel: [String: ChannelMember] = [:]
    /// Top-level posts per channel, newest first. Thread replies are folded into the root's `replyCount`.
    public private(set) var postsByChannel: [String: [Post]] = [:]
    public private(set) var hasMoreHistory: [String: Bool] = [:]
    public private(set) var users: [String: User] = [:]
    public private(set) var statuses: [String: PresenceStatus] = [:]
    public private(set) var preferences: [Preference] = []
    public private(set) var drafts: [String: String] = [:]
    public private(set) var selectedChannelID: String?
    public private(set) var lastChannelByTeam: [String: String] = [:]
    public private(set) var myStatus: PresenceStatus = .online

    public private(set) var connectionState: RealtimeConnectionState = .disconnected
    public private(set) var serverVersion: String?
    public private(set) var typingByChannel: [String: [TypingEvent]] = [:]

    public private(set) var threadRootID: String?
    public private(set) var threadPosts: [Post] = []
    public private(set) var isLoadingThread = false

    public private(set) var searchResults: [Post] = []
    public private(set) var isSearching = false
    public private(set) var searchQuery = ""

    public private(set) var isAuthenticating = false
    public private(set) var isRefreshing = false
    public private(set) var authError: String?
    public private(set) var lastServerError: String?
    public private(set) var isAppActive: Bool = true
    public var notificationMode: NotificationMode = .mentionsAndDirectMessages {
        didSet {
            guard oldValue != notificationMode else { return }
            scheduleCacheSave()
        }
    }
    public var notificationSoundEnabled: Bool = true {
        didSet {
            guard oldValue != notificationSoundEnabled else { return }
            scheduleCacheSave()
        }
    }
    public var notificationShowPreview: Bool = true {
        didSet {
            guard oldValue != notificationShowPreview else { return }
            scheduleCacheSave()
        }
    }
    public var notificationKeywords: [String] = [] {
        didSet {
            guard oldValue != notificationKeywords else { return }
            scheduleCacheSave()
        }
    }
    public var notificationDesktopEnabled: Bool = true {
        didSet {
            guard oldValue != notificationDesktopEnabled else { return }
            scheduleCacheSave()
        }
    }

    // MARK: - Dependencies (not observed)

    @ObservationIgnored private let cache: any ChatCache
    @ObservationIgnored private let sessionStore: any SessionStore
    @ObservationIgnored private let notifications: any NotificationService
    @ObservationIgnored private let transport: any HTTPTransport
    @ObservationIgnored private let socketFactory: any RealtimeSocketFactory
    @ObservationIgnored private let realtimePolicy: ReconnectPolicy
    @ObservationIgnored private let realtimeSleep: @Sendable (Duration) async throws -> Void
    @ObservationIgnored private let pageSize: Int
    @ObservationIgnored private let realtimeEnabled: Bool

    @ObservationIgnored private var api: MattermostClient?
    @ObservationIgnored private var token: String?
    @ObservationIgnored private var cacheKey: String?
    @ObservationIgnored private var realtime: MattermostRealtimeClient?
    @ObservationIgnored private var realtimeTask: Task<Void, Never>?
    @ObservationIgnored private var cacheTask: Task<Void, Never>?
    @ObservationIgnored private var typingTasks: [String: Task<Void, Never>] = [:]
    @ObservationIgnored private var loadMoreInFlight: Set<String> = []
    @ObservationIgnored private var channelLoadTimestamps: [String: Date] = [:]
    @ObservationIgnored private var didStart = false
    @ObservationIgnored private var restoredFromCache = false
    // Ordering guards for optimistic/realtime races (both bounded).
    @ObservationIgnored private var countedReplyIDs: Set<String> = []
    @ObservationIgnored private var processedDeleteIDs: Set<String> = []
    @ObservationIgnored private var lastLocalReactionMutations: [String: Date] = [:]

    // MARK: - Init

    public init(
        cache: any ChatCache = InMemoryChatCache(),
        sessionStore: any SessionStore = InMemorySessionStore(),
        notifications: any NotificationService = NoopNotificationService(),
        transport: any HTTPTransport = URLSessionTransport(),
        socketFactory: any RealtimeSocketFactory = URLSessionRealtimeSocketFactory(),
        realtimePolicy: ReconnectPolicy = .default,
        realtimeSleep: @escaping @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) },
        notificationMode: NotificationMode = .mentionsAndDirectMessages,
        notificationSoundEnabled: Bool = true,
        notificationShowPreview: Bool = true,
        notificationKeywords: [String] = [],
        notificationDesktopEnabled: Bool = true,
        pageSize: Int = 60,
        enableRealtime: Bool = true
    ) {
        self.cache = cache
        self.sessionStore = sessionStore
        self.notifications = notifications
        self.transport = transport
        self.socketFactory = socketFactory
        self.realtimePolicy = realtimePolicy
        self.realtimeSleep = realtimeSleep
        self.notificationMode = notificationMode
        self.notificationSoundEnabled = notificationSoundEnabled
        self.notificationShowPreview = notificationShowPreview
        self.notificationKeywords = notificationKeywords
        self.notificationDesktopEnabled = notificationDesktopEnabled
        self.pageSize = pageSize
        self.realtimeEnabled = enableRealtime
    }

    deinit {
        realtimeTask?.cancel()
        cacheTask?.cancel()
        for task in typingTasks.values { task.cancel() }
    }

    // MARK: - Derived helpers

    public var currentUserID: String? { currentUser?.id }
    public var currentUsername: String? { currentUser?.username }

    public var selectedTeam: Team? {
        guard let selectedTeamID else { return nil }
        return teams.first { $0.id == selectedTeamID }
    }

    public var selectedChannel: Channel? {
        guard let selectedChannelID else { return nil }
        return channel(id: selectedChannelID)
    }

    public var favoriteChannelIDs: Set<String> {
        Set(preferences.filter { $0.category == PreferenceCategory.favoriteChannel && $0.value == "true" }.map(\.name))
    }

    public var mutedChannelIDs: Set<String> {
        Set(membersByChannel.values.filter(\.isMuted).map(\.channelId))
    }

    public var totalUnreadChannels: Int {
        membersByChannel.values.filter { $0.msgCount > 0 && !$0.isMuted }.count
    }

    public var totalMentions: Int {
        membersByChannel.values.filter { !$0.isMuted }.reduce(0) { $0 + Int($1.mentionCount) }
    }

    public func channel(id: String) -> Channel? {
        for channels in channelsByTeam.values {
            if let match = channels.first(where: { $0.id == id }) { return match }
        }
        return nil
    }

    public func channels(for teamId: String) -> [Channel] {
        (channelsByTeam[teamId] ?? []).filter { !$0.isArchived }
    }

    public func sortedChannels(for teamId: String) -> [Channel] {
        channels(for: teamId).sorted { lhs, rhs in
            let l = displayName(for: lhs).lowercased()
            let r = displayName(for: rhs).lowercased()
            if l != r { return l < r }
            return lhs.id < rhs.id
        }
    }

    public func members(for channelId: String) -> ChannelMember? { membersByChannel[channelId] }
    public func unreadCount(for channelId: String) -> Int { Int(membersByChannel[channelId]?.msgCount ?? 0) }
    public func mentionCount(for channelId: String) -> Int { Int(membersByChannel[channelId]?.mentionCount ?? 0) }
    public func isMuted(channelId: String) -> Bool { membersByChannel[channelId]?.isMuted ?? false }
    public func isFavorite(channelId: String) -> Bool { favoriteChannelIDs.contains(channelId) }
    public func hasMore(for channelId: String) -> Bool { hasMoreHistory[channelId] ?? false }
    public func isLoadingMore(for channelId: String) -> Bool { loadMoreInFlight.contains(channelId) }
    public func posts(for channelId: String) -> [Post] { postsByChannel[channelId] ?? [] }
    public func draft(for channelId: String) -> String { drafts[channelId] ?? "" }

    public func typingUsers(in channelId: String, parentId: String = "") -> [TypingEvent] {
        (typingByChannel[channelId] ?? []).filter { $0.userId != currentUserID && $0.parentId == parentId }
    }

    public func displayName(for userID: String) -> String {
        if let user = users[userID] { return user.displayName.isEmpty ? user.username : user.displayName }
        if userID == currentUserID, let currentUser { return currentUser.displayName.isEmpty ? currentUser.username : currentUser.displayName }
        return "Unknown user"
    }

    public func username(for userID: String) -> String {
        users[userID]?.username ?? (userID == currentUserID ? currentUser?.username ?? "" : "")
    }

    public func displayName(for channel: Channel) -> String {
        if channel.isDirectOrGroup {
            let others = channel.otherParticipantIDs(currentUserID: currentUserID ?? "")
                .map { userID -> String in
                    guard let user = users[userID] else { return "" }
                    return user.displayName.isEmpty ? user.username : user.displayName
                }
                .filter { !$0.isEmpty }
            if !others.isEmpty { return others.joined(separator: ", ") }
            if !channel.displayName.isEmpty { return channel.displayName }
            return channel.isDirect ? "Direct message" : "Group message"
        }
        return channel.displayName.isEmpty ? channel.name : channel.displayName
    }

    public func status(for userID: String) -> PresenceStatus {
        statuses[userID] ?? .offline
    }

    public func rootPost(for post: Post) -> Post? {
        let rootID = post.rootId.isEmpty ? post.id : post.rootId
        if let root = postsByChannel[post.channelId]?.first(where: { $0.id == rootID }) { return root }
        return threadPosts.first { $0.id == rootID }
    }

    public func notificationPolicySnapshot() -> NotificationPolicy {
        NotificationPolicy(
            mode: notificationMode,
            isAppActive: isAppActive,
            selectedChannelID: selectedChannelID,
            currentUserID: currentUserID ?? "",
            currentUsername: currentUsername ?? "",
            mutedChannelIDs: mutedChannelIDs,
            isDoNotDisturb: myStatus == .dnd,
            keywords: notificationKeywords
        )
    }

    private func errorMessage(_ error: Error) -> String {
        (error as? MattermostError)?.errorDescription ?? error.localizedDescription
    }

    private static func sortedNewestFirst(_ posts: [Post]) -> [Post] {
        posts.sorted { lhs, rhs in
            if lhs.createAt != rhs.createAt { return lhs.createAt > rhs.createAt }
            return lhs.id > rhs.id
        }
    }

    // MARK: - Session lifecycle

    /// Restores a persisted session (painting cached state immediately) and refreshes from the server.
    public func start() async {
        guard !didStart else { return }
        didStart = true
        guard let session = await sessionStore.load() else {
            phase = .idle
            return
        }
        await adopt(session: session)
        await refreshAll(initial: true)
    }

    /// Authenticates against a Mattermost server, persists the session and loads the workspace.
    @discardableResult
    public func signIn(serverURL input: String, loginId: String, password: String, mfaToken: String? = nil) async -> Bool {
        authError = nil
        lastServerError = nil
        guard let url = ServerURL.normalize(input) else {
            authError = MattermostError.invalidURL(input).errorDescription
            return false
        }
        isAuthenticating = true
        defer { isAuthenticating = false }
        let client = MattermostClient(serverURL: url, transport: transport)
        do {
            let result = try await client.login(loginId: loginId, password: password, mfaToken: mfaToken)
            let session = AuthSession(serverURL: url, token: result.token, user: result.user)
            await sessionStore.save(session)
            await adopt(session: session)
            await refreshAll(initial: false)
            return true
        } catch {
            authError = errorMessage(error)
            return false
        }
    }

    public func signOut() async {
        await performSignOut(expired: false)
    }

    private func performSignOut(expired: Bool) async {
        realtimeTask?.cancel()
        realtimeTask = nil
        if let realtime {
            await realtime.stop()
        }
        realtime = nil
        for task in typingTasks.values { task.cancel() }
        typingTasks = [:]
        cacheTask?.cancel()
        cacheTask = nil
        if !expired {
            try? await api?.logout()
        }
        api = nil
        token = nil
        if let cacheKey {
            await cache.clear(key: cacheKey)
        }
        cacheKey = nil
        await sessionStore.clear()
        resetState()
        authError = expired ? "Your session has expired. Please sign in again." : nil
        phase = .idle
    }

    private func resetState() {
        currentUser = nil
        serverURL = nil
        teams = []
        selectedTeamID = nil
        channelsByTeam = [:]
        teamUsers = [:]
        composerFocusChannelID = nil
        composerFocusTick &+= 1
        membersByChannel = [:]
        postsByChannel = [:]
        hasMoreHistory = [:]
        users = [:]
        statuses = [:]
        preferences = []
        drafts = [:]
        selectedChannelID = nil
        lastChannelByTeam = [:]
        myStatus = .online
        connectionState = .disconnected
        serverVersion = nil
        typingByChannel = [:]
        threadRootID = nil
        threadPosts = []
        isLoadingThread = false
        searchResults = []
        searchQuery = ""
        isSearching = false
        lastServerError = nil
        restoredFromCache = false
        loadMoreInFlight = []
        channelLoadTimestamps = [:]
        countedReplyIDs = []
        processedDeleteIDs = []
        lastLocalReactionMutations = [:]
    }

    private func adopt(session: AuthSession) async {
        serverURL = session.serverURL
        token = session.token
        currentUser = session.user
        users[session.user.id] = session.user
        api = MattermostClient(serverURL: session.serverURL, token: session.token, transport: transport)
        cacheKey = ServerURL.cacheKey(serverURL: session.serverURL, userID: session.user.id)
        phase = .loading
        restoredFromCache = false
        if let cached = await cache.load(key: cacheKey ?? "") {
            applyCachedState(cached)
            restoredFromCache = true
            phase = .ready
        }
    }

    private func applyCachedState(_ cached: CachedState) {
        teams = cached.teams
        channelsByTeam = cached.channelsByTeam
        membersByChannel = cached.membersByChannel
        postsByChannel = cached.postsByChannel
        hasMoreHistory = cached.hasMoreHistory
        for (id, user) in cached.users { users[id] = user }
        statuses = cached.statuses
        preferences = cached.preferences
        drafts = cached.drafts
        selectedTeamID = cached.selectedTeamID
        selectedChannelID = cached.selectedChannelID
        lastChannelByTeam = cached.lastChannelByTeam
        myStatus = cached.myStatus
        if let mode = cached.notificationMode { notificationMode = mode }
        notificationSoundEnabled = cached.notificationSoundEnabled
        notificationShowPreview = cached.notificationShowPreview
        notificationKeywords = cached.notificationKeywords
        notificationDesktopEnabled = cached.notificationDesktopEnabled
    }

    // MARK: - Refresh / bootstrap

    public func refreshAll(initial: Bool) async {
        guard let api else { return }
        isRefreshing = true
        defer { isRefreshing = false }
        do {
            let me = try await api.getMe()
            currentUser = me
            users[me.id] = me

            let fetchedTeams = try await api.getTeams()
            teams = fetchedTeams.sorted {
                let l = ($0.displayName.isEmpty ? $0.name : $0.displayName).lowercased()
                let r = ($1.displayName.isEmpty ? $1.name : $1.displayName).lowercased()
                return l < r
            }
            if selectedTeamID == nil || !teams.contains(where: { $0.id == selectedTeamID }) {
                selectedTeamID = teams.first?.id
                selectedChannelID = nil
            }

            if let prefs = try? await api.getPreferences(userId: me.id) {
                preferences = prefs
            }

            if let teamID = selectedTeamID {
                await loadTeamData(teamId: teamID)
                let candidates = channels(for: teamID)
                if let currentID = selectedChannelID, candidates.contains(where: { $0.id == currentID }) {
                    await selectChannel(currentID, forceReload: true)
                } else if let preferred = defaultChannel(in: candidates, teamID: teamID) {
                    await selectChannel(preferred.id, forceReload: true)
                } else {
                    selectedChannelID = nil
                }
            }

            if let status = try? await api.getStatuses(userIds: [me.id]).first {
                myStatus = status.status
                statuses[me.id] = status.status
            }

            lastServerError = nil
            phase = .ready
            startRealtime()
            scheduleCacheSave()
        } catch {
            let message = errorMessage(error)
            if let mm = error as? MattermostError, mm.isAuthenticationFailure {
                await performSignOut(expired: true)
                return
            }
            lastServerError = message
            if restoredFromCache {
                phase = .ready
                // Keep showing cached data and retry the socket in the background.
                startRealtime()
            } else if initial {
                phase = .failed(message)
            } else {
                phase = .failed(message)
            }
        }
    }

    /// Loads channels, memberships and DM participant profiles for one team.
    public func loadTeamData(teamId: String) async {
        guard let api else { return }
        do {
            async let channelsRequest = api.getChannels(teamId: teamId)
            async let membersRequest = api.getMyChannelMembers(teamId: teamId)
            let (channels, members) = try await (channelsRequest, membersRequest)
            channelsByTeam[teamId] = channels
            var channelsByID: [String: Channel] = [:]
            for channel in channels { channelsByID[channel.id] = channel }
            for var member in members {
                // Some servers (and jobs that settle asynchronously) briefly report stale unread
                // counts after everything has been viewed. If the last-viewed marker is at or past
                // the channel's latest post, the channel is read.
                if let channel = channelsByID[member.channelId],
                   member.lastViewedAt > 0,
                   channel.lastPostAt > 0,
                   member.lastViewedAt >= channel.lastPostAt,
                   member.msgCount != 0 || member.mentionCount != 0 {
                    member.msgCount = 0
                    member.mentionCount = 0
                }
                membersByChannel[member.channelId] = member
            }
            let dmUserIDs = channels.filter(\.isDirectOrGroup)
                .flatMap { $0.otherParticipantIDs(currentUserID: currentUserID ?? "") }
            if !dmUserIDs.isEmpty {
                await ensureUsers(ids: dmUserIDs)
                await refreshStatuses(for: dmUserIDs)
            }
            let directory = (try? await api.getUsersInTeam(teamId: teamId)) ?? []
            for user in directory { users[user.id] = user }
            teamUsers[teamId] = directory
            if !directory.isEmpty { await refreshStatuses(for: directory.map(\.id)) }
            scheduleCacheSave()
        } catch {
            if let mm = error as? MattermostError, mm.isAuthenticationFailure {
                await performSignOut(expired: true)
                return
            }
            lastServerError = errorMessage(error)
        }
    }

    /// Picks the channel to open for a team: last visited, then a read favorite, then any favorite,
    /// then the first channel.
    private func defaultChannel(in candidates: [Channel], teamID: String) -> Channel? {
        if let last = lastChannelByTeam[teamID], let saved = candidates.first(where: { $0.id == last }) {
            return saved
        }
        let favorites = preferences
            .filter { $0.category == PreferenceCategory.favoriteChannel && $0.value == "true" }
            .map(\.name)
        for id in favorites {
            if let channel = candidates.first(where: { $0.id == id }), unreadCount(for: id) == 0 {
                return channel
            }
        }
        if let favorite = favorites.compactMap({ id in candidates.first(where: { $0.id == id }) }).first {
            return favorite
        }
        return candidates.first
    }

    /// Returns the direct-message channel for `userId`, creating it on the server if needed.
    public func requestComposerFocus(channelId: String) {
        composerFocusChannelID = channelId
        composerFocusTick &+= 1
    }

    public func consumeComposerFocus(channelId: String) -> Bool {
        guard composerFocusChannelID == channelId else { return false }
        composerFocusChannelID = nil
        return true
    }

    public func openDirectMessage(with userId: String) async throws -> Channel {
        guard let api, let currentUserID, userId != currentUserID else { throw MattermostError.notAuthenticated }
        if let existing = channelsByTeam.values.flatMap({ $0 }).first(where: {
            $0.isDirect && $0.participantIDs.contains(currentUserID) && $0.participantIDs.contains(userId)
        }) {
            return existing
        }
        let channel = try await api.createDirectChannel(userIds: [currentUserID, userId])
        let teamKey = channel.teamId.isEmpty ? (selectedTeamID ?? "") : channel.teamId
        if channelsByTeam[teamKey]?.contains(where: { $0.id == channel.id }) != true {
            channelsByTeam[teamKey, default: []].append(channel)
        }
        if membersByChannel[channel.id] == nil {
            membersByChannel[channel.id] = ChannelMember(channelId: channel.id, userId: currentUserID)
        }
        if users[userId] == nil { await ensureUsers(ids: [userId]) }
        scheduleCacheSave()
        return channel
    }

    public func selectTeam(_ teamId: String) async {
        guard teams.contains(where: { $0.id == teamId }) else { return }
        if selectedTeamID != teamId {
            selectedTeamID = teamId
            selectedChannelID = nil
            closeThread()
            searchResults = []
            searchQuery = ""
            await loadTeamData(teamId: teamId)
        } else if channelsByTeam[teamId] == nil {
            await loadTeamData(teamId: teamId)
        }
        let candidates = channels(for: teamId)
        if let currentID = selectedChannelID, candidates.contains(where: { $0.id == currentID }) {
            await selectChannel(currentID, forceReload: false)
        } else if let target = defaultChannel(in: candidates, teamID: teamId) {
            await selectChannel(target.id, forceReload: false)
        }
        scheduleCacheSave()
    }

    public func selectChannel(_ channelId: String, forceReload: Bool = false) async {
        guard let target = channel(id: channelId) else { return }
        if selectedChannelID == channelId && !forceReload {
            await markSelectedChannelRead()
            return
        }
        if let previousTeam = selectedTeamID, let previous = selectedChannelID, previous != channelId {
            lastChannelByTeam[previousTeam] = previous
        }
        selectedChannelID = channelId
        let teamId = target.teamId.isEmpty ? (selectedTeamID ?? "") : target.teamId
        if !teamId.isEmpty { lastChannelByTeam[teamId] = channelId }

        closeThread()
        searchResults = []
        searchQuery = ""
        clearTyping(for: channelId)
        clearUnreadLocally(channelId)

        let stale = channelLoadTimestamps[channelId].map { Date().timeIntervalSince($0) > 30 } ?? true
        if forceReload || postsByChannel[channelId] == nil || stale {
            await loadLatestPosts(channelId)
        }
        await markSelectedChannelRead()
        scheduleCacheSave()
    }

    private func clearTyping(for channelId: String) {
        for (key, task) in typingTasks where key.hasPrefix("\(channelId)|") {
            task.cancel()
            typingTasks[key] = nil
        }
        typingByChannel[channelId] = nil
    }

    private func clearUnreadLocally(_ channelId: String) {
        guard var member = membersByChannel[channelId] else { return }
        member.msgCount = 0
        member.mentionCount = 0
        member.lastViewedAt = Time.milliseconds(Date())
        membersByChannel[channelId] = member
    }

    /// Marks the currently selected channel read locally and on the server, and marks it as viewed.
    public func markSelectedChannelRead() async {
        guard let channelId = selectedChannelID, let api else { return }
        clearUnreadLocally(channelId)
        do {
            try await api.viewChannel(channelId: channelId)
            try await api.markChannelRead(channelId)
        } catch let error as MattermostError where error.isAuthenticationFailure {
            await performSignOut(expired: true)
            return
        } catch {
            // Read receipts are best-effort; local unread state already reflects the view.
        }
        await notifications.removeNotifications(channelId: channelId)
        scheduleCacheSave()
    }

    public func markAllRead(teamId: String? = nil) async {
        guard let api else { return }
        let ids = membersByChannel.values
            .filter { $0.msgCount > 0 || $0.mentionCount > 0 }
            .filter { member in
                guard let teamId else { return true }
                return channel(id: member.channelId)?.teamId == teamId
            }
            .map(\.channelId)
        guard !ids.isEmpty else { return }
        for id in ids { clearUnreadLocally(id) }
        do {
            try await api.markChannelsRead(ids)
        } catch {
            lastServerError = errorMessage(error)
        }
        scheduleCacheSave()
    }

    // MARK: - Posts

    private func loadLatestPosts(_ channelId: String) async {
        guard let api else { return }
        do {
            let list = try await api.getPosts(channelId: channelId, page: 0, perPage: pageSize)
            let ordered = Self.sortedNewestFirst(list.orderedPosts)
            mergeLatestPosts(ordered, into: channelId)
            let hasMore = !list.prevPostId.isEmpty || ordered.count >= pageSize
            hasMoreHistory[channelId] = hasMore
            channelLoadTimestamps[channelId] = Date()
            let authorIDs = ordered.map(\.userId)
            await ensureUsers(ids: authorIDs)
            await refreshStatuses(for: authorIDs)
            scheduleCacheSave()
        } catch let error as MattermostError where error.isAuthenticationFailure {
            await performSignOut(expired: true)
        } catch {
            lastServerError = errorMessage(error)
        }
    }

    private func mergeLatestPosts(_ incoming: [Post], into channelId: String) {
        let existing = postsByChannel[channelId] ?? []
        let incomingIDs = Set(incoming.map(\.id))
        let newestIncoming = incoming.map(\.createAt).max() ?? 0
        let keepLocal = existing.filter { post in
            if incomingIDs.contains(post.id) { return false }
            if post.isPending { return true }
            return post.createAt > newestIncoming
        }
        postsByChannel[channelId] = Self.sortedNewestFirst(incoming + keepLocal)
    }

    public func loadMoreHistory(channelId: String) async {
        guard let api, !loadMoreInFlight.contains(channelId), hasMore(for: channelId) else { return }
        guard let oldest = postsByChannel[channelId]?.last(where: { !$0.isPending }) else {
            hasMoreHistory[channelId] = false
            return
        }
        loadMoreInFlight.insert(channelId)
        defer { loadMoreInFlight.remove(channelId) }
        do {
            let list = try await api.getPosts(channelId: channelId, page: 0, perPage: pageSize, before: oldest.id)
            let older = list.orderedPosts.filter { post in
                !(postsByChannel[channelId]?.contains(where: { $0.id == post.id }) ?? false)
            }
            if !older.isEmpty {
                let merged = Self.sortedNewestFirst((postsByChannel[channelId] ?? []) + older)
                postsByChannel[channelId] = merged
                await ensureUsers(ids: older.map(\.userId))
                await refreshStatuses(for: older.map(\.userId))
            }
            hasMoreHistory[channelId] = !older.isEmpty && (!list.prevPostId.isEmpty || older.count >= pageSize)
            scheduleCacheSave()
        } catch {
            lastServerError = errorMessage(error)
        }
    }

    /// Sends a message with an optimistic placeholder that is reconciled with the server response.
    /// Uploads one attachment and returns its server-assigned file metadata.
    public func uploadFile(channelId: String, fileName: String, mimeType: String, data: Data) async throws -> FileInfo {
        guard let api else { throw MattermostError.notAuthenticated }
        let response = try await api.uploadFiles(
            channelId: channelId,
            files: [(name: fileName, mimeType: mimeType, data: data)]
        )
        guard let file = response.fileInfos.first else { throw MattermostError.invalidResponse }
        return file
    }

    @discardableResult
    public func sendMessage(channelId: String, message: String, rootId: String = "", fileIds: [String] = [], priority: PostPriority? = nil) async -> Post? {
        let hasText = !message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        guard hasText || !fileIds.isEmpty else { return nil }
        guard let api, let user = currentUser else { return nil }

        let pendingID = "pending-\(Time.milliseconds(Date()))-\(UUID().uuidString.prefix(8))"
        let now = Time.milliseconds(Date())
        var pending = Post(
            id: pendingID,
            createAt: now,
            updateAt: now,
            userId: user.id,
            channelId: channelId,
            rootId: rootId,
            message: message,
            props: ["_dm_pending": .bool(true)],
            pendingPostId: pendingID,
            fileIds: fileIds,
            metadata: priority.map { PostMetadata(reactions: [], files: nil, priority: $0) }
        )
        pending.pendingPostId = pendingID
        insertPending(pending)
        scheduleCacheSave()

        do {
            let post = try await api.createPost(
                channelId: channelId,
                message: message,
                rootId: rootId,
                fileIds: fileIds,
                pendingPostId: pendingID,
                priority: priority
            )
            removePending(pendingID, channelId: channelId, rootId: rootId)
            upsertServerPost(post)
            bumpChannelActivity(channelId: channelId, post: post)
            await ensureUsers(ids: [post.userId])
            scheduleCacheSave()
            return post
        } catch {
            markPendingFailed(pendingID, channelId: channelId, rootId: rootId)
            lastServerError = errorMessage(error)
            if let mm = error as? MattermostError, mm.isAuthenticationFailure {
                await performSignOut(expired: true)
            }
            scheduleCacheSave()
            return nil
        }
    }

    private func insertPending(_ pending: Post) {
        if pending.isReply {
            if threadRootID == pending.rootId {
                threadPosts = Self.sortedNewestFirst(threadPosts + [pending])
            }
        } else {
            var list = postsByChannel[pending.channelId] ?? []
            list.append(pending)
            postsByChannel[pending.channelId] = Self.sortedNewestFirst(list)
        }
    }

    private func removePending(_ pendingID: String, channelId: String, rootId: String) {
        if rootId.isEmpty {
            postsByChannel[channelId]?.removeAll { $0.id == pendingID || ($0.isPending && $0.pendingPostId == pendingID) }
        } else if threadRootID == rootId {
            threadPosts.removeAll { $0.id == pendingID || ($0.isPending && $0.pendingPostId == pendingID) }
        }
    }

    private func markPendingFailed(_ pendingID: String, channelId: String, rootId: String) {
        func mark(_ list: inout [Post]) {
            guard let index = list.firstIndex(where: { $0.id == pendingID }) else { return }
            var post = list[index]
            post.props["_dm_failed"] = .bool(true)
            post.props["_dm_pending"] = .bool(true)
            post.updateAt = Time.milliseconds(Date())
            list[index] = post
        }
        if rootId.isEmpty {
            if var list = postsByChannel[channelId] {
                mark(&list)
                postsByChannel[channelId] = list
            }
        } else if threadRootID == rootId, let index = threadPosts.firstIndex(where: { $0.id == pendingID }) {
            var post = threadPosts[index]
            post.props["_dm_failed"] = .bool(true)
            post.props["_dm_pending"] = .bool(true)
            post.updateAt = Time.milliseconds(Date())
            threadPosts[index] = post
        }
    }

    public func retrySend(postId: String) async {
        guard let post = findPost(id: postId), post.isPending else { return }
        removePending(postId, channelId: post.channelId, rootId: post.rootId)
        _ = await sendMessage(
            channelId: post.channelId,
            message: post.message,
            rootId: post.rootId,
            fileIds: post.fileIds,
            priority: post.metadata?.priority
        )
    }

    public func discardPending(postId: String) {
        for channelId in Array(postsByChannel.keys) {
            postsByChannel[channelId]?.removeAll { $0.id == postId && $0.isPending }
        }
        threadPosts.removeAll { $0.id == postId && $0.isPending }
        scheduleCacheSave()
    }

    private func bumpChannelActivity(channelId: String, post: Post) {
        guard let teamId = channel(id: channelId)?.teamId, let idx = channelsByTeam[teamId]?.firstIndex(where: { $0.id == channelId }) else { return }
        var updated = channelsByTeam[teamId]![idx]
        updated.lastPostAt = max(updated.lastPostAt, post.createAt)
        updated.totalMsgCount += 1
        channelsByTeam[teamId]![idx] = updated
    }

    /// Inserts or updates a server-confirmed post, maintaining folded thread counts.
    private func upsertServerPost(_ post: Post) {
        let channelId = post.channelId
        if post.isReply {
            if threadRootID == post.rootId {
                if let pendingIndex = threadPosts.firstIndex(where: { $0.isPending && !post.pendingPostId.isEmpty && $0.pendingPostId == post.pendingPostId }) {
                    threadPosts[pendingIndex] = post
                } else if !threadPosts.contains(where: { $0.id == post.id }) {
                    threadPosts.append(post)
                }
                threadPosts = Self.sortedNewestFirst(threadPosts)
            }
            guard var list = postsByChannel[channelId], let rootIndex = list.firstIndex(where: { $0.id == post.rootId }) else { return }
            if !countedReplyIDs.contains(post.id) {
                var root = list[rootIndex]
                root.replyCount += 1
                root.lastReplyAt = max(root.lastReplyAt, post.createAt)
                list[rootIndex] = root
                postsByChannel[channelId] = list
                rememberCountedReply(post.id)
            }
            return
        }

        var list = postsByChannel[channelId] ?? []
        if let index = list.firstIndex(where: { $0.id == post.id }) {
            list[index] = post
        } else if let pendingIndex = list.firstIndex(where: { $0.isPending && !post.pendingPostId.isEmpty && $0.pendingPostId == post.pendingPostId }) {
            list[pendingIndex] = post
        } else {
            list.append(post)
        }
        postsByChannel[channelId] = Self.sortedNewestFirst(list)
        if threadRootID == post.id {
            if let index = threadPosts.firstIndex(where: { $0.id == post.id }) {
                threadPosts[index] = post
            } else {
                threadPosts.append(post)
                threadPosts = Self.sortedNewestFirst(threadPosts)
            }
        }
    }

    private func rememberCountedReply(_ id: String) {
        countedReplyIDs.insert(id)
        if countedReplyIDs.count > 600 { countedReplyIDs.removeAll() }
    }

    private func findPost(id: String) -> Post? {
        for list in postsByChannel.values {
            if let post = list.first(where: { $0.id == id }) { return post }
        }
        return threadPosts.first { $0.id == id }
    }

    @discardableResult
    private func mutatePostEverywhere(id: String, _ transform: (inout Post) -> Void) -> Bool {
        var found = false
        for channelId in Array(postsByChannel.keys) {
            guard var list = postsByChannel[channelId], let index = list.firstIndex(where: { $0.id == id }) else { continue }
            var post = list[index]
            transform(&post)
            list[index] = post
            postsByChannel[channelId] = list
            found = true
        }
        if let index = threadPosts.firstIndex(where: { $0.id == id }) {
            var post = threadPosts[index]
            transform(&post)
            threadPosts[index] = post
            found = true
        }
        return found
    }

    public func editPost(postId: String, message: String) async {
        let trimmed = message.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let api else { return }
        let previous = findPost(id: postId)
        if previous != nil {
            _ = mutatePostEverywhere(id: postId) { post in
                post.message = message
                post.editAt = Time.milliseconds(Date())
            }
        }
        do {
            let updated = try await api.updatePost(postId: postId, message: message)
            _ = mutatePostEverywhere(id: postId) { post in
                post = updated
            }
            scheduleCacheSave()
        } catch {
            if let previous {
                _ = mutatePostEverywhere(id: postId) { post in post = previous }
            }
            lastServerError = errorMessage(error)
        }
    }

    public func deletePost(postId: String) async {
        guard let api else { return }
        let localPost = findPost(id: postId)
        do {
            try await api.deletePost(postId: postId)
            if let localPost {
                applyDeletionOnce(localPost)
            }
            scheduleCacheSave()
        } catch {
            lastServerError = errorMessage(error)
        }
    }

    private func applyDeletionOnce(_ post: Post) {
        if processedDeleteIDs.remove(post.id) != nil {
            return // The realtime event and the HTTP response both arrived; apply once.
        }
        processedDeleteIDs.insert(post.id)
        if processedDeleteIDs.count > 600 { processedDeleteIDs.removeAll() }
        applyRemoval(post)
    }

    private func applyRemoval(_ post: Post) {
        if post.isReply {
            if var list = postsByChannel[post.channelId], let rootIndex = list.firstIndex(where: { $0.id == post.rootId }) {
                var root = list[rootIndex]
                root.replyCount = max(0, root.replyCount - 1)
                list[rootIndex] = root
                postsByChannel[post.channelId] = list
            }
            if threadRootID == post.rootId {
                threadPosts.removeAll { $0.id == post.id }
            }
        } else {
            postsByChannel[post.channelId]?.removeAll { $0.id == post.id }
            if threadRootID == post.id {
                closeThread()
            }
        }
    }

    // MARK: - Reactions

    public func toggleReaction(postId: String, emojiName: String) async {
        guard let api, let me = currentUserID else { return }
        guard let post = findPost(id: postId), !post.isPending else { return }
        let adding = !post.hasReacted(emojiName, userId: me)
        noteLocalReactionMutation(adding: adding, postId: postId, emojiName: emojiName)
        applyReactionMutation(postId: postId, adding: adding, reaction: Reaction(userId: me, postId: postId, emojiName: emojiName, createAt: Time.milliseconds(Date())))
        do {
            if adding {
                let reaction = try await api.addReaction(postId: postId, userId: me, emojiName: emojiName)
                // Replace the optimistic reaction with the server-confirmed one.
                applyReactionMutation(postId: postId, adding: false, reaction: Reaction(userId: me, postId: postId, emojiName: emojiName))
                applyReactionMutation(postId: postId, adding: true, reaction: reaction)
            } else {
                try await api.removeReaction(postId: postId, userId: me, emojiName: emojiName)
            }
            scheduleCacheSave()
        } catch {
            // Revert the optimistic change.
            applyReactionMutation(postId: postId, adding: !adding, reaction: Reaction(userId: me, postId: postId, emojiName: emojiName))
            lastServerError = errorMessage(error)
        }
    }

    /// Records a reaction change initiated locally so the matching realtime echo (which can
    /// arrive after a subsequent local toggle) does not resurrect stale state.
    private func noteLocalReactionMutation(adding: Bool, postId: String, emojiName: String) {
        let now = Date()
        lastLocalReactionMutations = lastLocalReactionMutations.filter { now.timeIntervalSince($0.value) < 10 }
        lastLocalReactionMutations["\(adding ? "add" : "remove")|\(postId)|\(emojiName)"] = now
    }

    private func isRecentLocalReactionMutation(adding: Bool, reaction: Reaction) -> Bool {
        guard reaction.userId == currentUserID else { return false }
        let key = "\(adding ? "add" : "remove")|\(reaction.postId)|\(reaction.emojiName)"
        guard let timestamp = lastLocalReactionMutations[key] else { return false }
        return Date().timeIntervalSince(timestamp) < 10
    }

    private func applyReactionMutation(postId: String, adding: Bool, reaction: Reaction) {
        _ = mutatePostEverywhere(id: postId) { post in
            var metadata = post.metadata ?? PostMetadata()
            if adding {
                if !metadata.reactions.contains(where: { $0.userId == reaction.userId && $0.emojiName == reaction.emojiName }) {
                    metadata.reactions.append(reaction)
                }
            } else {
                metadata.reactions.removeAll { $0.userId == reaction.userId && $0.emojiName == reaction.emojiName }
            }
            post.metadata = metadata
        }
    }

    // MARK: - Channel preferences

    public func toggleMute(channelId: String) async {
        guard let api, let me = currentUserID, let original = membersByChannel[channelId] else { return }
        let makeMuted = !original.isMuted
        let props: ChannelNotifyProps = makeMuted ? .muted : .unmuted
        var optimistic = original
        for (key, value) in props.asDictionary { optimistic.notifyProps[key] = value }
        membersByChannel[channelId] = optimistic
        do {
            let serverProps = try await api.updateChannelNotifyProps(channelId: channelId, userId: me, props: props)
            var updated = optimistic
            updated.notifyProps = serverProps
            membersByChannel[channelId] = updated
            scheduleCacheSave()
        } catch {
            membersByChannel[channelId] = original
            lastServerError = errorMessage(error)
        }
    }

    public func toggleFavorite(channelId: String) async {
        guard let api, let me = currentUserID else { return }
        let wasFavorite = isFavorite(channelId: channelId)
        let newValue = wasFavorite ? "false" : "true"
        let preference = Preference(userId: me, category: PreferenceCategory.favoriteChannel, name: channelId, value: newValue)
        let previousPreferences = preferences
        setPreferenceLocally(preference)
        do {
            try await api.savePreferences([preference])
            scheduleCacheSave()
        } catch {
            preferences = previousPreferences
            lastServerError = errorMessage(error)
        }
    }

    private func setPreferenceLocally(_ preference: Preference) {
        var updated = preferences.filter { !($0.category == preference.category && $0.name == preference.name) }
        updated.append(preference)
        preferences = updated
    }

    private func refreshPreferences() async {
        guard let api else { return }
        if let fetched = try? await api.getPreferences(userId: "me") {
            preferences = fetched
            scheduleCacheSave()
        }
    }

    public func setStatus(_ status: PresenceStatus) async {
        guard let api, let me = currentUserID else { return }
        let previous = myStatus
        myStatus = status
        statuses[me] = status
        do {
            let updated = try await api.updateStatus(userId: me, status: status)
            myStatus = updated.status
            statuses[me] = updated.status
            scheduleCacheSave()
        } catch {
            myStatus = previous
            statuses[me] = previous
            lastServerError = errorMessage(error)
        }
    }

    public func setDraft(_ text: String, for channelId: String) {
        let current = drafts[channelId]
        if text.isEmpty {
            guard current != nil else { return }
            drafts[channelId] = nil
        } else {
            guard current != text else { return }
            drafts[channelId] = text
        }
        scheduleCacheSave()
    }

    // MARK: - Threads

    public func openThread(rootId: String) async {
        await loadThread(rootId: rootId, showLoading: true)
    }

    public func closeThread() {
        threadRootID = nil
        threadPosts = []
        isLoadingThread = false
    }

    private func loadThread(rootId: String, showLoading: Bool) async {
        threadRootID = rootId
        if showLoading { isLoadingThread = true }
        defer { isLoadingThread = false }
        guard let api else { return }
        do {
            let list = try await api.getThread(postId: rootId, perPage: pageSize)
            let ordered = Self.sortedNewestFirst(list.orderedPosts)
            threadPosts = ordered
            await ensureUsers(ids: ordered.map(\.userId))
            await refreshStatuses(for: ordered.map(\.userId))
            if let root = ordered.first(where: { $0.id == rootId }) {
                _ = mutatePostEverywhere(id: rootId) { post in post = root }
            }
        } catch {
            lastServerError = errorMessage(error)
        }
    }

    // MARK: - Search

    public func search(teamId: String? = nil, terms: String) async {
        let trimmed = terms.trimmingCharacters(in: .whitespacesAndNewlines)
        searchQuery = trimmed
        guard !trimmed.isEmpty, let api else {
            searchResults = []
            isSearching = false
            return
        }
        isSearching = true
        defer { isSearching = false }
        do {
            let targetTeam = teamId ?? selectedTeamID ?? ""
            let list = try await api.searchPosts(teamId: targetTeam, terms: trimmed, isOrSearch: false)
            let ordered = Self.sortedNewestFirst(list.orderedPosts)
            await ensureUsers(ids: ordered.map(\.userId))
            await refreshStatuses(for: ordered.map(\.userId))
            if searchQuery == trimmed {
                searchResults = ordered
            }
        } catch {
            searchResults = []
            lastServerError = errorMessage(error)
        }
    }

    public func clearSearch() {
        searchResults = []
        searchQuery = ""
        isSearching = false
    }

    // MARK: - Typing & presence

    public func sendTyping(channelId: String, parentId: String = "") {
        guard let realtime else { return }
        Task { await realtime.sendTyping(channelId: channelId, parentId: parentId) }
    }

    private func registerTyping(_ event: TypingEvent) {
        guard event.userId != currentUserID else { return }
        let key = "\(event.channelId)|\(event.userId)|\(event.parentId)"
        typingTasks[key]?.cancel()
        var list = typingByChannel[event.channelId] ?? []
        list.removeAll { $0.userId == event.userId && $0.parentId == event.parentId }
        list.append(event)
        typingByChannel[event.channelId] = list
        typingTasks[key] = Task { [weak self] in
            try? await Task.sleep(for: .seconds(6))
            guard !Task.isCancelled else { return }
            self?.expireTyping(key: key, event: event)
        }
    }

    private func expireTyping(key: String, event: TypingEvent) {
        typingTasks[key] = nil
        var list = typingByChannel[event.channelId] ?? []
        list.removeAll { $0.userId == event.userId && $0.parentId == event.parentId }
        if list.isEmpty {
            typingByChannel[event.channelId] = nil
        } else {
            typingByChannel[event.channelId] = list
        }
    }

    public func setAppActive(_ active: Bool) {
        guard isAppActive != active else { return }
        isAppActive = active
        if active {
            Task { [weak self] in
                await self?.markSelectedChannelRead()
            }
        }
    }

    // MARK: - Realtime

    private func startRealtime() {
        guard realtimeEnabled else { return }
        guard let serverURL, let token else { return }
        realtimeTask?.cancel()
        let client = MattermostRealtimeClient(
            serverURL: serverURL,
            token: token,
            socketFactory: socketFactory,
            policy: realtimePolicy,
            sleep: realtimeSleep
        )
        realtime = client
        let updates = client.updates
        realtimeTask = Task { [weak self] in
            await client.start()
            for await update in updates {
                guard !Task.isCancelled else { break }
                guard let self else { break }
                await self.handle(update)
            }
        }
    }

    private func stopRealtime() async {
        realtimeTask?.cancel()
        realtimeTask = nil
        if let realtime {
            await realtime.stop()
        }
        realtime = nil
        connectionState = .disconnected
    }

    private func handle(_ update: RealtimeUpdate) async {
        switch update {
        case .state(let state):
            connectionState = state
        case .reconnected:
            await catchUpAfterReconnect()
        case .event(let event):
            await handle(event)
        }
    }

    private func handle(_ event: RealtimeEvent) async {
        switch event {
        case .hello(let version):
            if let version, !version.isEmpty { serverVersion = version }
        case .posted(let posted):
            await handlePosted(posted)
        case .postEdited(let post):
            let updated = mutatePostEverywhere(id: post.id) { existing in
                existing = post
            }
            if !updated, post.rootId.isEmpty, postsByChannel[post.channelId] != nil {
                upsertServerPost(post)
            }
            await ensureUsers(ids: [post.userId])
            scheduleCacheSave()
        case .postDeleted(let post):
            applyDeletionOnce(post)
            scheduleCacheSave()
        case .reactionAdded(let reaction):
            guard !isRecentLocalReactionMutation(adding: true, reaction: reaction) else { break }
            applyReactionMutation(postId: reaction.postId, adding: true, reaction: reaction)
            scheduleCacheSave()
        case .reactionRemoved(let reaction):
            guard !isRecentLocalReactionMutation(adding: false, reaction: reaction) else { break }
            applyReactionMutation(postId: reaction.postId, adding: false, reaction: reaction)
            scheduleCacheSave()
        case .typing(let typing):
            registerTyping(typing)
        case .statusChange(let status):
            statuses[status.userId] = status.status
            if status.userId == currentUserID {
                myStatus = status.status
            }
            scheduleCacheSave()
        case .preferencesChanged(let preferences):
            if preferences.isEmpty {
                await refreshPreferences()
            } else {
                for preference in preferences { setPreferenceLocally(preference) }
                scheduleCacheSave()
            }
        case .channelsChanged:
            await handleChannelsChanged()
        case .unknown:
            break
        }
    }

    private func handlePosted(_ event: PostedEvent) async {
        let post = event.post
        let channelId = post.channelId.isEmpty ? event.channelId : post.channelId
        let rootAuthorID = post.isReply ? (rootPost(for: post)?.userId ?? postsByChannel[channelId]?.first(where: { $0.id == post.rootId })?.userId) : nil
        let isOwn = post.userId == currentUserID

        // Reconcile own optimistic placeholders even if the socket beat the HTTP response.
        if !isOwn || post.pendingPostId.isEmpty || !hasPendingPlaceholder(pendingPostId: post.pendingPostId, channelId: channelId, rootId: post.rootId) {
            if !post.isReply, postsByChannel[channelId]?.contains(where: { $0.id == post.id }) ?? false {
                return // Already reconciled (e.g. the HTTP response arrived first).
            }
            if post.isReply, threadRootID == post.rootId, threadPosts.contains(where: { $0.id == post.id }) {
                // The reply is already displayed; still make sure the root count reflects it.
                if postsByChannel[channelId]?.contains(where: { $0.id == post.rootId }) == true, !countedReplyIDs.contains(post.id) {
                    upsertServerPost(post)
                }
                return
            }
        }

        upsertServerPost(post)
        bumpChannelActivity(channelId: channelId, post: post)
        await ensureUsers(ids: [post.userId] + (post.participants?.map(\.id) ?? []))
        await refreshStatuses(for: [post.userId])

        if isOwn || post.isSystemMessage {
            scheduleCacheSave()
            return
        }

        await processIncomingForUnreadAndNotify(event, post: post, channelId: channelId, rootAuthorID: rootAuthorID)
        scheduleCacheSave()
    }

    private func hasPendingPlaceholder(pendingPostId: String, channelId: String, rootId: String) -> Bool {
        if rootId.isEmpty {
            return postsByChannel[channelId]?.contains(where: { $0.isPending && $0.pendingPostId == pendingPostId }) ?? false
        }
        return threadPosts.contains { $0.isPending && $0.pendingPostId == pendingPostId }
    }

    private func processIncomingForUnreadAndNotify(_ event: PostedEvent, post: Post, channelId: String, rootAuthorID: String?) async {
        let isViewingSelected = isAppActive && selectedChannelID == channelId
        if !isViewingSelected {
            if var member = membersByChannel[channelId] {
                member.msgCount += 1
                let parsed = MentionParser.mentions(in: post.message)
                let username = (currentUsername ?? "").lowercased()
                let mentionedByID = !(currentUserID ?? "").isEmpty && event.mentions.contains(currentUserID ?? "")
                let mentionedByName = !username.isEmpty && parsed.contains(username)
                let channelWide = !parsed.isDisjoint(with: MentionParser.channelWideMentions)
                if mentionedByID || mentionedByName || channelWide {
                    member.mentionCount += 1
                }
                membersByChannel[channelId] = member
                let teamChannel = channel(id: channelId)
                if var teamChannels = channelsByTeam[teamChannel?.teamId ?? event.teamId],
                   let index = teamChannels.firstIndex(where: { $0.id == channelId }) {
                    teamChannels[index].lastPostAt = max(teamChannels[index].lastPostAt, post.createAt)
                    channelsByTeam[teamChannel?.teamId ?? event.teamId] = teamChannels
                }
            }
        }

        let channel = channel(id: channelId)
        let policy = notificationPolicySnapshot()
        let decision = policy.decision(for: event, channel: channel, threadRootAuthorID: rootAuthorID)
        guard decision.shouldNotify, notificationDesktopEnabled else { return }
        let notification = makeNotification(for: event, post: post, channel: channel, reason: decision.reason)
        await notifications.deliver(notification)
    }

    private func makeNotification(
        for event: PostedEvent,
        post: Post,
        channel: Channel?,
        reason: NotificationDecision.Reason?
    ) -> LocalNotification {
        let sender = users[post.userId].map { $0.displayName.isEmpty ? $0.username : $0.displayName }
            ?? (event.senderName.isEmpty ? "Someone" : event.senderName)
        var text: String
        if notificationShowPreview {
            text = MessageText.plainText(from: post.message, maxLength: 180)
            if text.isEmpty {
                text = post.files.isEmpty ? "New message" : "Sent an attachment"
            }
        } else {
            text = post.files.isEmpty ? "New message" : "Sent an attachment"
        }
        let isDirect = channel?.isDirect ?? (event.channelType == ChannelType.direct.rawValue)
        let title: String
        if isDirect {
            title = sender
        } else {
            let channelLabel: String
            if let channel {
                channelLabel = channel.isGroup ? displayName(for: channel) : "#\(channel.isOpen ? channel.name : displayName(for: channel))"
            } else if !event.channelDisplayName.isEmpty {
                channelLabel = event.channelDisplayName
            } else if !event.channelName.isEmpty {
                channelLabel = "#\(event.channelName)"
            } else {
                channelLabel = "Mattermost"
            }
            title = "\(sender) in \(channelLabel)"
        }
        return LocalNotification(
            id: post.id,
            postId: post.id,
            channelId: post.channelId.isEmpty ? event.channelId : post.channelId,
            teamId: channel?.teamId ?? event.teamId,
            title: title,
            body: text,
            reason: reason,
            createdAt: post.createAt,
            playsSound: notificationSoundEnabled
        )
    }

    private func handleChannelsChanged() async {
        guard let teamId = selectedTeamID else { return }
        await loadTeamData(teamId: teamId)
        let candidates = channels(for: teamId)
        if let currentID = selectedChannelID, !candidates.contains(where: { $0.id == currentID }) {
            if let next = candidates.first {
                await selectChannel(next.id, forceReload: true)
            } else {
                selectedChannelID = nil
                closeThread()
            }
        }
        scheduleCacheSave()
    }

    private func catchUpAfterReconnect() async {
        guard let api else { return }
        if let teamId = selectedTeamID {
            await loadTeamData(teamId: teamId)
        }
        if let channelId = selectedChannelID, channel(id: channelId) != nil {
            await loadLatestPosts(channelId)
            await markSelectedChannelRead()
        }
        if let rootId = threadRootID {
            await loadThread(rootId: rootId, showLoading: false)
        }
        if let me = currentUserID, let prefs = try? await api.getPreferences(userId: me) {
            preferences = prefs
        }
        if let ids = selectedChannelID.flatMap({ postsByChannel[$0]?.map(\.userId) }) {
            await refreshStatuses(for: ids)
        }
        scheduleCacheSave()
    }

    // MARK: - User & status lookup

    public func ensureUsers(ids: [String]) async {
        guard let api else { return }
        let missing = Set(ids.filter { !$0.isEmpty && users[$0] == nil })
        guard !missing.isEmpty else { return }
        if let fetched = try? await api.getUsers(ids: Array(missing)) {
            for user in fetched { users[user.id] = user }
        }
    }

    public func refreshStatuses(for userIDs: [String]) async {
        guard let api else { return }
        var ids = Set(userIDs.filter { !$0.isEmpty })
        ids.remove(currentUserID ?? "")
        guard !ids.isEmpty else { return }
        let batch = Array(ids.prefix(150))
        if let fetched = try? await api.getStatuses(userIds: batch) {
            for status in fetched { statuses[status.userId] = status.status }
        }
    }

    /// Fetches the full profile for a single user (e.g. after a profile update event).
    public func user(id: String) -> User? { users[id] }

    // MARK: - Cache

    private func scheduleCacheSave() {
        guard cacheKey != nil else { return }
        cacheTask?.cancel()
        cacheTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(400))
            guard !Task.isCancelled, let self else { return }
            await self.persistCache()
        }
    }

    // MARK: - Profile, avatar, sessions & local cache

    @ObservationIgnored private var avatarCache: [String: Data] = [:]

    /// Saves editable profile fields to the server and updates the local user model.
    public func updateProfile(fields: [String: String]) async throws -> User {
        guard let api, let currentUser else { throw MattermostError.notAuthenticated }
        let updated = try await api.updateUserProfile(userId: currentUser.id, fields: fields)
        self.currentUser = updated
        users[updated.id] = updated
        scheduleCacheSave()
        return updated
    }

    public func uploadAvatar(_ data: Data, filename: String = "avatar.png", mimeType: String = "image/png") async throws {
        guard let api, let currentUserID else { throw MattermostError.notAuthenticated }
        try await api.uploadUserAvatar(userId: currentUserID, imageData: data, filename: filename, mimeType: mimeType)
        avatarCache[currentUserID] = data
    }

    public func resetAvatar() async throws {
        guard let api, let currentUserID else { throw MattermostError.notAuthenticated }
        try await api.deleteUserAvatar(userId: currentUserID)
        avatarCache.removeValue(forKey: currentUserID)
    }

    /// Returns cached avatar bytes, fetching from the server on demand when `refresh` is false.
    public func avatarData(for userId: String, refresh: Bool = false) async -> Data? {
        if !refresh, let cached = avatarCache[userId] { return cached }
        guard let api else { return avatarCache[userId] }
        if let data = try? await api.getUserAvatar(userId: userId), !data.isEmpty {
            avatarCache[userId] = data
            return data
        }
        return refresh ? nil : avatarCache[userId]
    }

    public func loadSessions() async throws -> [UserSession] {
        guard let api, let currentUserID else { return [] }
        let sessions = try await api.getUserSessions(userId: currentUserID)
        return sessions.sorted { $0.lastActivityAt > $1.lastActivityAt }
    }

    public func revokeSession(_ sessionId: String) async throws {
        guard let api, let currentUserID else { throw MattermostError.notAuthenticated }
        try await api.revokeUserSession(userId: currentUserID, sessionId: sessionId)
    }

    public func revokeAllSessions() async throws {
        guard let api, let currentUserID else { throw MattermostError.notAuthenticated }
        try await api.revokeAllUserSessions(userId: currentUserID)
    }

    /// Clears the cached workspace snapshot for the signed-in account (offline data).
    public func clearCachedData() async {
        guard let cacheKey else { return }
        await cache.clear(key: cacheKey)
    }

    /// Clears cached offline snapshots for every account stored on this Mac.
    public func clearAllCachedData() async {
        if let fileCache = cache as? FileChatCache {
            await fileCache.clearAll()
        } else if let cacheKey {
            await cache.clear(key: cacheKey)
        }
    }

    /// Immediately writes the current snapshot to the cache. Safe to call on app termination.
    public func persistCache() async {
        guard let cacheKey else { return }
        await cache.save(makeSnapshot(), key: cacheKey)
    }

    private func makeSnapshot() -> CachedState {
        let durablePosts = postsByChannel.mapValues { list in list.filter { !$0.isPending } }
        return CachedState(
            teams: teams,
            channelsByTeam: channelsByTeam,
            membersByChannel: membersByChannel,
            postsByChannel: durablePosts,
            hasMoreHistory: hasMoreHistory,
            users: users,
            statuses: statuses,
            preferences: preferences,
            drafts: drafts,
            selectedTeamID: selectedTeamID,
            selectedChannelID: selectedChannelID,
            lastChannelByTeam: lastChannelByTeam,
            myStatus: myStatus,
            notificationMode: notificationMode,
            notificationSoundEnabled: notificationSoundEnabled,
            notificationShowPreview: notificationShowPreview,
            notificationKeywords: notificationKeywords,
            notificationDesktopEnabled: notificationDesktopEnabled,
            savedAt: Time.milliseconds(Date())
        )
    }
}
