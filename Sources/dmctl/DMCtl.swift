import DarkMatterCore
import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

struct CLIError: Error, CustomStringConvertible {
    let description: String
    init(_ description: String) { self.description = description }
}

actor CollectorNotificationService: NotificationService {
    private(set) var delivered: [LocalNotification] = []
    func deliver(_ notification: LocalNotification) async { delivered.append(notification) }
    func removeNotifications(channelId: String) async {
        delivered.removeAll { $0.channelId == channelId }
    }
    func count() -> Int { delivered.count }
}

@main
struct DMCtl {
    static let usage = """
    dmctl — Dark Matter command line client

    USAGE
      dmctl login --server URL --login EMAIL_OR_USER --password PW [--mfa CODE] [--session PATH]
      dmctl whoami [--session PATH]
      dmctl teams [--session PATH]
      dmctl channels --team TEAM [--session PATH]
      dmctl posts --channel CHANNEL [--limit N] [--session PATH]
      dmctl send --channel CHANNEL MESSAGE... [--session PATH]
      dmctl search --team TEAM TERMS... [--session PATH]
      dmctl watch --channel CHANNEL [--seconds N] [--session PATH]
      dmctl e2e --server URL --login EMAIL_OR_USER --password PW [--team TEAM] [--channel CHANNEL]

    TEAM / CHANNEL accept an id or a name (channel may be written as #name or name).
    The session is read from the same file the desktop app uses unless --session is given.
    """

    static func main() async {
        var args = Array(CommandLine.arguments.dropFirst())
        guard let command = args.first else {
            print(usage)
            return
        }
        args.removeFirst()
        do {
            switch command {
            case "help", "--help", "-h":
                print(usage)
            case "login": try await login(args)
            case "whoami": try await whoami(args)
            case "teams": try await teams(args)
            case "channels": try await channels(args)
            case "posts": try await posts(args)
            case "send": try await send(args)
            case "search": try await search(args)
            case "watch": try await watch(args)
            case "e2e": try await runE2E(args)
            default:
                throw CLIError("Unknown command '\(command)'.\n\n\(usage)")
            }
        } catch {
            FileHandle.standardError.write(Data("error: \(error)\n".utf8))
            exit(1)
        }
    }

    // MARK: - Argument helpers

    struct Options {
        var flags: [String: String] = [:]
        var positionals: [String] = []

        init(_ args: [String], valueFlags: Set<String>) {
            var index = 0
            while index < args.count {
                let arg = args[index]
                if arg.hasPrefix("--") {
                    let key = String(arg.dropFirst(2))
                    if valueFlags.contains(key), index + 1 < args.count {
                        flags[key] = args[index + 1]
                        index += 2
                        continue
                    }
                    flags[key] = "true"
                } else {
                    positionals.append(arg)
                }
                index += 1
            }
        }

        func require(_ key: String) throws -> String {
            guard let value = flags[key], !value.isEmpty else { throw CLIError("Missing required option --\(key)") }
            return value
        }
    }

    static func sessionStore(_ options: Options) -> FileSessionStore {
        if let path = options.flags["session"] {
            return FileSessionStore(fileURL: URL(fileURLWithPath: path))
        }
        return FileSessionStore()
    }

    static func loadClient(_ options: Options) async throws -> (MattermostClient, AuthSession) {
        let store = sessionStore(options)
        guard let session = await store.load() else {
            throw CLIError("Not signed in. Run `dmctl login` first or pass --session.")
        }
        return (MattermostClient(serverURL: session.serverURL, token: session.token), session)
    }

    static func resolveTeam(_ api: MattermostClient, _ query: String) async throws -> Team {
        let teams = try await api.getTeams()
        if let match = teams.first(where: { $0.id == query || $0.name.caseInsensitiveCompare(query) == .orderedSame || $0.displayName.caseInsensitiveCompare(query) == .orderedSame }) {
            return match
        }
        throw CLIError("Team '\(query)' not found. Available: \(teams.map(\.name).joined(separator: ", "))")
    }

    static func resolveChannel(_ api: MattermostClient, team: Team, query: String) async throws -> Channel {
        let channels = try await api.getChannels(teamId: team.id)
        let needle = query.hasPrefix("#") ? String(query.dropFirst()) : query
        if let match = channels.first(where: { $0.id == query || $0.name == needle || $0.displayName.caseInsensitiveCompare(needle) == .orderedSame }) {
            return match
        }
        throw CLIError("Channel '\(query)' not found in team '\(team.name)'.")
    }

    // MARK: - Commands

    static func login(_ args: [String]) async throws {
        let options = Options(args, valueFlags: ["server", "login", "password", "mfa", "session"])
        let server = try options.require("server")
        let loginId = try options.require("login")
        let password = try options.require("password")
        guard let url = ServerURL.normalize(server) else { throw CLIError("Invalid server URL '\(server)'") }
        let api = MattermostClient(serverURL: url)
        let result = try await api.login(loginId: loginId, password: password, mfaToken: options.flags["mfa"])
        let session = AuthSession(serverURL: url, token: result.token, user: result.user)
        await sessionStore(options).save(session)
        print("Signed in as \(result.user.displayName.isEmpty ? result.user.username : result.user.displayName) (@\(result.user.username)) on \(url.absoluteString)")
    }

    static func whoami(_ args: [String]) async throws {
        let options = Options(args, valueFlags: ["session"])
        let (api, _) = try await loadClient(options)
        let me = try await api.getMe()
        print("\(me.displayName.isEmpty ? me.username : me.displayName) (@\(me.username)) id=\(me.id) roles=\(me.roles)")
    }

    static func teams(_ args: [String]) async throws {
        let options = Options(args, valueFlags: ["session"])
        let (api, _) = try await loadClient(options)
        for team in try await api.getTeams() {
            print("\(team.id)\t\(team.name)\t\(team.displayName)")
        }
    }

    static func channels(_ args: [String]) async throws {
        let options = Options(args, valueFlags: ["team", "session"])
        let (api, _) = try await loadClient(options)
        let team = try await resolveTeam(api, try options.require("team"))
        for channel in try await api.getChannels(teamId: team.id).sorted(by: { ($0.displayName).lowercased() < ($1.displayName).lowercased() }) {
            let kind: String
            switch channel.type {
            case .open: kind = "public"
            case .privateChannel: kind = "private"
            case .direct: kind = "dm"
            case .group: kind = "group"
            }
            print("\(channel.id)\t\(kind)\t\(channel.displayName.isEmpty ? channel.name : channel.displayName)")
        }
    }

    static func posts(_ args: [String]) async throws {
        let options = Options(args, valueFlags: ["channel", "team", "limit", "session"])
        let (api, _) = try await loadClient(options)
        let channel = try await resolveChannelForCommand(api, options: options)
        let limit = Int(options.flags["limit"] ?? "") ?? 30
        let list = try await api.getPosts(channelId: channel.id, page: 0, perPage: limit)
        for post in list.orderedPosts.reversed() {
            let text = MessageText.plainText(from: post.message, maxLength: 200).replacingOccurrences(of: "\n", with: " ⏎ ")
            let flag = post.isReply ? "↳ " : "  "
            print("\(flag)\(post.id) [\(DMFormat.timestamp(post.createAt))] \(post.userId): \(text)")
        }
    }

    static func resolveChannelForCommand(_ api: MattermostClient, options: Options) async throws -> Channel {
        let query = try options.require("channel")
        if let teamQuery = options.flags["team"] {
            return try await resolveChannel(api, team: try await resolveTeam(api, teamQuery), query: query)
        }
        let teams = try await api.getTeams()
        for team in teams {
            if let channel = try? await resolveChannel(api, team: team, query: query) { return channel }
        }
        throw CLIError("Channel '\(query)' not found in any team.")
    }

    static func send(_ args: [String]) async throws {
        let options = Options(args, valueFlags: ["channel", "team", "session", "root"])
        let (api, session) = try await loadClient(options)
        let message = options.positionals.joined(separator: " ")
        guard !message.isEmpty else { throw CLIError("Message text is required") }
        let channel = try await resolveChannelForCommand(api, options: options)
        let post = try await api.createPost(
            channelId: channel.id,
            message: message,
            rootId: options.flags["root"] ?? "",
            pendingPostId: "pending-\(session.user.id):\(Time.milliseconds(Date()))"
        )
        print("\(post.id) \(post.channelId)")
    }

    static func search(_ args: [String]) async throws {
        let options = Options(args, valueFlags: ["team", "session"])
        let (api, _) = try await loadClient(options)
        let terms = options.positionals.joined(separator: " ")
        guard !terms.isEmpty else { throw CLIError("Search terms are required") }
        let team = try await resolveTeam(api, try options.require("team"))
        let list = try await api.searchPosts(teamId: team.id, terms: terms)
        for post in list.orderedPosts {
            let text = MessageText.plainText(from: post.message, maxLength: 200).replacingOccurrences(of: "\n", with: " ⏎ ")
            print("\(post.id) \(post.channelId) \(post.userId): \(text)")
        }
        if list.orderedPosts.isEmpty { print("No results.") }
    }

    static func watch(_ args: [String]) async throws {
        let options = Options(args, valueFlags: ["channel", "team", "seconds", "session"])
        let (api, session) = try await loadClient(options)
        let channel = try await resolveChannelForCommand(api, options: options)
        let seconds = Double(options.flags["seconds"] ?? "") ?? 10
        let socketFactory = URLSessionRealtimeSocketFactory()
        let client = MattermostRealtimeClient(serverURL: session.serverURL, token: session.token, socketFactory: socketFactory)
        let updates = client.updates
        await client.start()
        let deadline = Date().addingTimeInterval(seconds)
        await withTaskGroup(of: Void.self) { group in
            group.addTask {
                for await update in updates {
                    switch update {
                    case .state(let state):
                        FileHandle.standardError.write(Data("[state] \(state)\n".utf8))
                    case .reconnected:
                        FileHandle.standardError.write(Data("[reconnected]\n".utf8))
                    case .event(.posted(let posted)) where posted.post.channelId == channel.id || channel.id.isEmpty:
                        print("\(posted.post.id) \(posted.post.userId): \(posted.post.message)")
                        fflush(stdout)
                    case .event(let event):
                        FileHandle.standardError.write(Data("[event] \(event)\n".utf8))
                    }
                }
            }
            group.addTask {
                try? await Task.sleep(for: .seconds(seconds))
                await client.stop()
            }
        }
        _ = deadline
    }

    // MARK: - End-to-end live verification

    static func runE2E(_ args: [String]) async throws {
        let options = Options(args, valueFlags: ["server", "login", "password", "team", "channel", "mfa"])
        let server = try options.require("server")
        let loginId = try options.require("login")
        let password = try options.require("password")
        guard let url = ServerURL.normalize(server) else { throw CLIError("Invalid server URL '\(server)'") }
        // Linux/Windows Swift toolchains ship libcurl without WebSocket support, so live realtime
        // assertions are opt-out there; REST flows, store behaviour and cleanup still run in full.
        let skipRealtime = options.flags["skip-realtime"] != nil || ProcessInfo.processInfo.environment["DM_SKIP_REALTIME"] == "1"

        let notifications = CollectorNotificationService()
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("dmctl-e2e-\(UUID().uuidString)")
        let store = await ChatStore(
            cache: FileChatCache(directory: tmp.appendingPathComponent("cache")),
            sessionStore: FileSessionStore(fileURL: tmp.appendingPathComponent("session.json")),
            notifications: notifications,
            pageSize: 30,
            enableRealtime: !skipRealtime
        )

        var passed = 0
        func check(_ name: String, _ condition: Bool, _ detail: String = "") throws {
            if condition {
                passed += 1
                print("  ✓ \(name)")
            } else {
                throw CLIError("E2E failed at '\(name)' \(detail)")
            }
        }

        print("1. Sign in via ChatStore and load workspace")
        let signedIn = await store.signIn(serverURL: url.absoluteString, loginId: loginId, password: password, mfaToken: options.flags["mfa"])
        let signInError = await store.authError ?? "nil"
        try check("signIn succeeds", signedIn, "authError=\(signInError)")
        let me = await store.currentUser
        try check("current user loaded", me?.id.isEmpty == false)
        let teamList = await store.teams
        try check("at least one team", !teamList.isEmpty)
        let team: Team
        if let query = options.flags["team"] {
            guard let match = teamList.first(where: { $0.id == query || $0.name == query }) else { throw CLIError("Team '\(query)' not found") }
            team = match
        } else {
            team = teamList[0]
        }
        if await store.selectedTeamID != team.id {
            await store.selectTeam(team.id)
        }
        let channelList = await store.channels(for: team.id)
        try check("at least one channel", !channelList.isEmpty)
        let channel: Channel
        if let query = options.flags["channel"] {
            let needle = query.hasPrefix("#") ? String(query.dropFirst()) : query
            guard let match = channelList.first(where: { $0.id == query || $0.name == needle }) else { throw CLIError("Channel '\(query)' not found") }
            channel = match
        } else if let first = channelList.first(where: { !$0.isDirectOrGroup }) ?? channelList.first {
            channel = first
        } else {
            throw CLIError("No channels available")
        }
        await store.selectChannel(channel.id, forceReload: true)
        try check("selected channel", await store.selectedChannelID == channel.id)
        if await store.isMuted(channelId: channel.id) {
            await store.toggleMute(channelId: channel.id)
        }
        try check("precondition: channel not muted", await !store.isMuted(channelId: channel.id))

        print("2. Realtime socket connects")
        if skipRealtime {
            print("  • skipped live websocket checks (--skip-realtime)")
        } else {
            let connected = await waitUntil(timeout: 15) { await MainActor.run { store.connectionState.isConnected } }
            let connection = await store.connectionState
            try check("websocket connected", connected, "state=\(String(describing: connection))")
        }

        print("3. Send, edit and react via the store")
        let marker = "dm-e2e-\(UUID().uuidString.prefix(8))"
        let sent = await store.sendMessage(channelId: channel.id, message: "\(marker) hello from Dark Matter")
        let sendError = await store.lastServerError ?? "nil"
        try check("sendMessage returns server post", sent != nil && sent?.isPending == false, "error=\(sendError)")
        guard let sentPost = sent else { throw CLIError("send failed") }
        let sentID = sentPost.id
        _ = await waitUntil(timeout: 8) {
            await MainActor.run { store.posts(for: channel.id).first(where: { $0.id == sentID }).map { !$0.isPending } ?? false }
        }
        try check("post present and reconciled", await store.posts(for: channel.id).contains(where: { $0.id == sentID }))

        await store.editPost(postId: sentID, message: "\(marker) edited")
        let edited = await waitUntil(timeout: 8) {
            await MainActor.run { store.posts(for: channel.id).first(where: { $0.id == sentID })?.message == "\(marker) edited" && store.posts(for: channel.id).first(where: { $0.id == sentID })?.editAt ?? 0 > 0 }
        }
        try check("edit persisted", edited)

        await store.toggleReaction(postId: sentID, emojiName: "tada")
        let reacted = await MainActor.run {
            store.posts(for: channel.id).first(where: { $0.id == sentID })?.hasReacted("tada", userId: me?.id ?? "") ?? false
        }
        try check("reaction added", reacted)
        await store.toggleReaction(postId: sentID, emojiName: "tada")
        let unreacted = await MainActor.run {
            !(store.posts(for: channel.id).first(where: { $0.id == sentID })?.hasReacted("tada", userId: me?.id ?? "") ?? true)
        }
        try check("reaction removed", unreacted)

        print("4. Threads")
        let reply = await store.sendMessage(channelId: channel.id, message: "\(marker) thread reply", rootId: sentID)
        try check("thread reply sent", reply != nil)
        await store.openThread(rootId: sentID)
        let threadLoaded = await waitUntil(timeout: 10) {
            await MainActor.run { store.threadPosts.contains(where: { $0.id == sentID }) && store.threadPosts.contains(where: { $0.rootId == sentID }) }
        }
        try check("thread loaded with root and reply", threadLoaded)
        let folded = await MainActor.run {
            (store.posts(for: channel.id).first(where: { $0.id == sentID })?.replyCount ?? 0) >= 1
        }
        try check("root reply count folded", folded)
        await store.closeThread()

        print("5. Search")
        await store.search(teamId: team.id, terms: marker)
        let found = await waitUntil(timeout: 10) {
            await MainActor.run { store.searchResults.contains(where: { $0.id == sentID }) }
        }
        try check("search finds the message", found)
        await store.clearSearch()

        print("6. Second user, realtime delivery, unread and native notification policy")
        let suffix = String(UUID().uuidString.prefix(6)).lowercased()
        let username2 = "dm-e2e-\(suffix)"
        let email2 = "\(username2)@example.com"
        let password2 = "DarkMatter-E2E-\(suffix)!9"
        let transport = URLSessionTransport()
        var currentToken = ""
        struct CreatedUser: Decodable { let id: String }
        struct AnyResponse: Decodable {
            init(from decoder: Decoder) throws {}
        }
        func adminPost<T: Decodable>(_ path: String, _ body: [String: JSONValue], as type: T.Type) async throws -> T {
            let request = try makeRawRequest(base: url, path: path, method: "POST", body: body, token: currentToken)
            let response = try await transport.send(request)
            guard (200..<300).contains(response.statusCode) else {
                throw CLIError("Admin setup POST \(path) failed: \(response.statusCode) \(String(data: response.body, encoding: .utf8) ?? "")")
            }
            return try JSONDecoder().decode(T.self, from: response.body)
        }
        // Log in again to capture the admin token for raw setup calls (the store does not expose it).
        let adminLogin = try await MattermostClient(serverURL: url).login(loginId: loginId, password: password, mfaToken: options.flags["mfa"])
        currentToken = adminLogin.token
        let created = try await adminPost("users", [
            "email": .string(email2), "username": .string(username2), "password": .string(password2),
        ], as: CreatedUser.self)
        _ = try await adminPost("teams/\(team.id)/members", ["team_id": .string(team.id), "user_id": .string(created.id)], as: AnyResponse.self)
        _ = try await adminPost("channels/\(channel.id)/members", ["user_id": .string(created.id)], as: AnyResponse.self)

        let secondClient = MattermostClient(serverURL: url)
        let secondLogin = try await secondClient.login(loginId: email2, password: password2)
        let secondAPI = MattermostClient(serverURL: url, token: secondLogin.token)

        var mentionPost: Post?
        if skipRealtime {
            print("  • skipped live realtime delivery, unread and notification checks (--skip-realtime)")
        } else {
            await MainActor.run { store.setAppActive(false) }
            try? await Task.sleep(for: .milliseconds(150))
            let ping = try await secondAPI.createPost(channelId: channel.id, message: "@\(me?.username ?? "") \(marker) ping from second user")
            mentionPost = ping
            let arrived = await waitUntil(timeout: 12) {
                await MainActor.run { store.posts(for: channel.id).contains(where: { $0.id == ping.id }) }
            }
            try check("realtime post arrives from another user", arrived)
            let notified = await waitUntilAsync(timeout: 8) { await notifications.count() > 0 }
            try check("notification policy delivers for mention", notified)
            let delivered = await notifications.delivered
            try check("notification targets the channel", delivered.last?.channelId == channel.id, "delivered=\(delivered.count)")
            let unread = await MainActor.run { store.mentionCount(for: channel.id) }
            try check("mention count incremented while inactive", unread >= 1, "mentionCount=\(unread)")

            await MainActor.run { store.setAppActive(true) }
            try? await Task.sleep(for: .milliseconds(200))
        }

        print("7. Mute, favorite, status and preferences")
        await store.toggleMute(channelId: channel.id)
        try check("channel muted", await MainActor.run { store.isMuted(channelId: channel.id) })
        await store.toggleMute(channelId: channel.id)
        try check("channel unmuted", await MainActor.run { !store.isMuted(channelId: channel.id) })
        await store.toggleFavorite(channelId: channel.id)
        try check("channel favorited", await MainActor.run { store.isFavorite(channelId: channel.id) })
        await store.toggleFavorite(channelId: channel.id)
        await store.setStatus(.away)
        try check("status updated", await MainActor.run { store.myStatus == .away })
        await store.setStatus(.online)

        print("8. Mark read, delete and sign out")
        let secondPost = try await secondAPI.createPost(channelId: channel.id, message: "\(marker) cleanup me")
        if !skipRealtime {
            _ = await waitUntil(timeout: 10) {
                await MainActor.run { store.posts(for: channel.id).contains(where: { $0.id == secondPost.id }) }
            }
        }
        await store.markSelectedChannelRead()
        let cleared = await waitUntil(timeout: 8) {
            await MainActor.run { store.unreadCount(for: channel.id) == 0 && store.mentionCount(for: channel.id) == 0 }
        }
        try check("unread state cleared locally", cleared)

        if let reply { try? await secondAPI.deletePost(postId: reply.id) }
        try? await secondAPI.deletePost(postId: secondPost.id)
        if let mentionPost { try? await secondAPI.deletePost(postId: mentionPost.id) }
        await store.deletePost(postId: sentID)
        let deleted = await waitUntil(timeout: 8) {
            await MainActor.run { !store.posts(for: channel.id).contains(where: { $0.id == sentID }) }
        }
        try check("post deleted", deleted)

        await store.signOut()
        try check("sign out clears user", await store.currentUser == nil)
        try? FileManager.default.removeItem(at: tmp)

        print("\nE2E PASSED — \(passed) checks")
    }

    static func storeToken(_ store: ChatStore) async -> String {
        // The store intentionally keeps its token private; tests needing raw admin calls log in separately.
        return ""
    }

    static func makeRawRequest(base: URL, path: String, method: String, body: [String: JSONValue], token: String) throws -> URLRequest {
        guard let url = URL(string: "\(base.absoluteString)/api/v4/\(path)") else { throw CLIError("Bad URL for \(path)") }
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.httpBody = try JSONEncoder().encode(body)
        return request
    }

    // MARK: - Polling

    static func waitUntil(timeout: Double, _ predicate: @escaping @Sendable () async -> Bool) async -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if await predicate() { return true }
            try? await Task.sleep(for: .milliseconds(80))
        }
        return await predicate()
    }

    static func waitUntilAsync(timeout: Double, _ predicate: @escaping @Sendable () async -> Bool) async -> Bool {
        await waitUntil(timeout: timeout, predicate)
    }
}

enum DMFormat {
    private static let formatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm:ss"
        return f
    }()

    static func timestamp(_ ms: Int64) -> String {
        formatter.string(from: Date(timeIntervalSince1970: Double(ms) / 1000))
    }
}
