import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
@testable import DarkMatterCore

/// A tiny in-memory Mattermost server that speaks the subset of the REST API used by `ChatStore`.
/// Tests can inspect recorded requests and inject failures.
actor FakeServer {
    struct RecordedRequest: Sendable {
        var method: String
        var path: String
        var query: [String: String]
        var body: Data
        var authorization: String?
    }

    struct Failure: Sendable {
        var method: String?
        var pathContains: String
        var status: Int
        var body: String
    }

    let baseURL: URL
    private(set) var users: [User]
    private(set) var teams: [Team]
    private(set) var channels: [Channel]
    private(set) var members: [String: ChannelMember]
    private(set) var posts: [String: [Post]]
    private(set) var preferences: [Preference]
    private(set) var statuses: [String: PresenceStatus]
    private(set) var requests: [RecordedRequest] = []
    private var failures: [Failure] = []
    private var nextPostNumber = 1
    private var clock: Int64 = 1_700_000_000_000
    private let currentUserID: String
    let token = "test-token"

    init(
        baseURL: URL = URL(string: "https://chat.example.test")!,
        users: [User],
        teams: [Team],
        channels: [Channel],
        members: [ChannelMember] = [],
        posts: [Post] = [],
        preferences: [Preference] = [],
        statuses: [UserStatus] = []
    ) {
        self.baseURL = baseURL
        self.users = users
        self.teams = teams
        self.channels = channels
        self.currentUserID = users[0].id
        self.members = Dictionary(uniqueKeysWithValues: members.map { ($0.channelId, $0) })
        self.posts = Dictionary(grouping: posts, by: \.channelId)
        self.preferences = preferences
        self.statuses = Dictionary(uniqueKeysWithValues: statuses.map { ($0.userId, $0.status) })
    }

    func failNext(method: String? = nil, pathContains: String, status: Int = 500, body: String = #"{"message":"boom"}"#) {
        failures.append(Failure(method: method, pathContains: pathContains, status: status, body: body))
    }

    func setStatus(_ status: PresenceStatus, userId: String) {
        statuses[userId] = status
    }

    func addPost(_ post: Post) {
        posts[post.channelId, default: []].append(post)
    }

    func deletePost(id: String) {
        for channelId in posts.keys {
            posts[channelId]?.removeAll { $0.id == id }
        }
    }

    func setMemberUnread(channelId: String, msgCount: Int64, mentionCount: Int64) {
        guard var member = members[channelId] else { return }
        member.msgCount = msgCount
        member.mentionCount = mentionCount
        members[channelId] = member
    }

    func recordedRequests() -> [RecordedRequest] { requests }
    func member(_ channelId: String) -> ChannelMember? { members[channelId] }

    private func encode<T: Encodable>(_ value: T, status: Int = 200, headers: [String: String] = [:]) -> HTTPResponse {
        let encoder = JSONEncoder()
        let data = (try? encoder.encode(value)) ?? Data()
        var allHeaders = ["Content-Type": "application/json"]
        for (key, value) in headers { allHeaders[key] = value }
        return HTTPResponse(statusCode: status, headers: allHeaders, body: data)
    }

    private func object(_ value: Any, status: Int = 200, headers: [String: String] = [:]) -> HTTPResponse {
        let data = (try? JSONSerialization.data(withJSONObject: value)) ?? Data()
        var allHeaders = ["Content-Type": "application/json"]
        for (key, value) in headers { allHeaders[key] = value }
        return HTTPResponse(statusCode: status, headers: allHeaders, body: data)
    }

    private func nextTimestamp() -> Int64 {
        clock += 1_000
        return clock
    }

    func handle(_ request: URLRequest) async throws -> HTTPResponse {
        let url = request.url ?? baseURL
        let fullPath = url.path
        let marker = "/api/v4/"
        let relative: String
        if let range = fullPath.range(of: marker) {
            relative = String(fullPath[range.upperBound...])
        } else {
            relative = fullPath.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        }
        let method = request.httpMethod ?? "GET"
        let body = request.httpBody ?? Data()
        var query: [String: String] = [:]
        if let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems {
            for item in items { query[item.name] = item.value ?? "" }
        }
        requests.append(RecordedRequest(method: method, path: relative, query: query, body: body, authorization: request.value(forHTTPHeaderField: "Authorization")))

        if let index = failures.firstIndex(where: { failure in
            (failure.method == nil || failure.method == method) && ("/" + relative).contains(failure.pathContains)
        }) {
            let failure = failures.remove(at: index)
            return HTTPResponse(statusCode: failure.status, headers: ["Content-Type": "application/json"], body: Data(failure.body.utf8))
        }

        let segments = relative.split(separator: "/").map(String.init)
        let jsonBody = (try? JSONSerialization.jsonObject(with: body)) as? [String: Any]
        let userId = currentUserID

        switch (method, segments.first ?? "") {
        case ("POST", "users") where segments.count == 2 && segments[1] == "login":
            let user = users.first { $0.id == userId } ?? users[0]
            return encode(user, headers: ["Token": token])

        case ("POST", "users") where segments == ["users", "logout"]:
            return object(["status": "OK"])

        case ("GET", "users") where segments == ["users"]:
            return encode(users)

        case ("GET", "users") where segments == ["users", "me"]:
            return encode(users[0])

        case ("GET", "users") where segments == ["users", "me", "teams"]:
            return encode(teams)

        case ("GET", "users") where segments.count == 6 && segments[4] == "channels" && segments[5] == "members":
            return encode(Array(members.values).filter { channel in
                channels.contains { $0.id == channel.channelId && $0.teamId == segments[3] }
            })

        case ("GET", "users") where segments.count == 5 && segments[4] == "channels":
            let teamChannels = channels.filter { $0.teamId == segments[3] }
            return encode(teamChannels)

        case ("GET", "users") where segments.count == 3 && segments[2] == "preferences":
            return encode(preferences.filter { $0.userId == userId || $0.category == PreferenceCategory.favoriteChannel })

        case ("GET", "users") where segments.count == 3 && segments[2] == "image":
            return HTTPResponse(statusCode: 200, headers: ["Content-Type": "image/png"], body: Data([0x89, 0x50, 0x4E, 0x47]))

        case ("PUT", "users") where segments == ["users", "me", "preferences"]:
            let incoming = (try? JSONDecoder().decode([Preference].self, from: body)) ?? []
            for preference in incoming {
                preferences.removeAll { $0.category == preference.category && $0.name == preference.name }
                preferences.append(preference)
            }
            return encode(preferences)

        case ("POST", "users") where segments == ["users", "ids"]:
            let ids = (try? JSONDecoder().decode([String].self, from: body)) ?? []
            return encode(users.filter { ids.contains($0.id) })

        case ("POST", "users") where segments == ["users", "status", "ids"]:
            let ids = (try? JSONDecoder().decode([String].self, from: body)) ?? []
            return encode(ids.map { UserStatus(userId: $0, status: statuses[$0] ?? .offline) })

        case ("PUT", "users") where segments.count == 3 && segments[2] == "status":
            if let status = jsonBody?["status"] as? String {
                statuses[userId] = PresenceStatus(rawValue: status) ?? .online
            }
            return encode(UserStatus(userId: userId, status: statuses[userId] ?? .online, manual: true))

        case ("POST", "channels") where segments == ["channels", "direct"]:
            let ids = (try? JSONDecoder().decode([String].self, from: body)) ?? []
            var seen = Set<String>()
            let uniqueIds = ids.filter { seen.insert($0).inserted }
            let channel = Channel(id: "dm-" + uniqueIds.joined(separator: "-"), teamId: "", type: .direct, displayName: "", name: uniqueIds.joined(separator: "__"))
            if !channels.contains(where: { $0.id == channel.id }) { channels.append(channel) }
            return encode(channel, status: 201)

        case ("GET", "channels") where segments.count == 3 && segments[2] == "posts":
            return postList(for: segments[1], before: query["before"])

        case ("GET", "channels") where segments.count == 2:
            if let channel = channels.first(where: { $0.id == segments[1] }) {
                return encode(channel)
            }
            return object(["message": "not found"], status: 404)

        case ("GET", "channels") where segments == ["channels", "name"]:
            return object(["message": "not found"], status: 404)

        case ("PUT", "channels") where segments.count == 5 && segments[2] == "members":
            var props: [String: Any] = [:]
            if let member = members[segments[1]] {
                for (key, value) in member.notifyProps { props[key] = value }
            }
            if let jsonBody {
                for (key, value) in jsonBody { props[key] = value }
            }
            if var member = members[segments[1]] {
                member.notifyProps = props.mapValues { "\($0)" }
                members[segments[1]] = member
            }
            return object(props)

        case ("POST", "channels") where segments == ["channels", "members", "me", "view"]:
            let channelId = (jsonBody?["channel_id"] as? String) ?? ""
            if var member = members[channelId] {
                member.msgCount = 0
                member.mentionCount = 0
                member.lastViewedAt = nextTimestamp()
                members[channelId] = member
            }
            return object(["status": "OK", "last_viewed_at_times": [channelId: nextTimestamp()]])

        case ("POST", "channels") where segments == ["channels", "members", "me", "mark_read"]:
            let ids = (try? JSONDecoder().decode([String].self, from: body)) ?? []
            var times: [String: Int64] = [:]
            for id in ids {
                if var member = members[id] {
                    member.msgCount = 0
                    member.mentionCount = 0
                    member.lastViewedAt = nextTimestamp()
                    members[id] = member
                    times[id] = member.lastViewedAt
                }
            }
            return object(["status": "OK", "last_viewed_at_times": times])

        case ("POST", "posts"):
            let channelId = (jsonBody?["channel_id"] as? String) ?? ""
            let message = (jsonBody?["message"] as? String) ?? ""
            let rootId = (jsonBody?["root_id"] as? String) ?? ""
            let pendingPostId = (jsonBody?["pending_post_id"] as? String) ?? ""
            let fileIds = (jsonBody?["file_ids"] as? [String]) ?? []
            let now = nextTimestamp()
            let post = Post(
                id: "srv\(nextPostNumber)-\(channelId)",
                createAt: now,
                updateAt: now,
                userId: userId,
                channelId: channelId,
                rootId: rootId,
                message: message,
                pendingPostId: pendingPostId,
                fileIds: fileIds
            )
            nextPostNumber += 1
            posts[channelId, default: []].append(post)
            return encode(post, status: 201)

        case ("GET", "posts") where segments.count == 3 && segments[2] == "thread":
            let rootId = segments[1]
            var all: [Post] = []
            for list in posts.values {
                all.append(contentsOf: list.filter { $0.id == rootId || $0.rootId == rootId })
            }
            all.sort { $0.createAt < $1.createAt }
            if let rootIndex = all.firstIndex(where: { $0.id == rootId }) {
                all[rootIndex].replyCount = all.filter { $0.rootId == rootId }.count
            }
            return encode(PostList(order: all.map(\.id), posts: Dictionary(uniqueKeysWithValues: all.map { ($0.id, $0) })))

        case ("PUT", "posts") where segments.count == 3 && segments[2] == "patch":
            let postId = segments[1]
            let message = (jsonBody?["message"] as? String) ?? ""
            for channelId in posts.keys {
                if let index = posts[channelId]?.firstIndex(where: { $0.id == postId }) {
                    posts[channelId]![index].message = message
                    posts[channelId]![index].editAt = nextTimestamp()
                    return encode(posts[channelId]![index])
                }
            }
            return object(["message": "not found"], status: 404)

        case ("DELETE", "posts") where segments.count == 2:
            deletePost(id: segments[1])
            return object(["status": "OK"])

        case ("POST", "reactions"):
            let postId = (jsonBody?["post_id"] as? String) ?? ""
            let reactionUserId = (jsonBody?["user_id"] as? String) ?? userId
            let emoji = (jsonBody?["emoji_name"] as? String) ?? ""
            let reaction = Reaction(userId: reactionUserId, postId: postId, emojiName: emoji, createAt: nextTimestamp())
            for channelId in posts.keys {
                if let index = posts[channelId]?.firstIndex(where: { $0.id == postId }) {
                    var metadata = posts[channelId]![index].metadata ?? PostMetadata()
                    metadata.reactions.append(reaction)
                    posts[channelId]![index].metadata = metadata
                    break
                }
            }
            return encode(reaction)

        case ("DELETE", "users") where segments.count == 6 && segments[2] == "posts" && segments[4] == "reactions":
            let postId = segments[3]
            let emoji = segments[5].removingPercentEncoding ?? segments[5]
            for channelId in posts.keys {
                if let index = posts[channelId]?.firstIndex(where: { $0.id == postId }) {
                    var metadata = posts[channelId]![index].metadata ?? PostMetadata()
                    metadata.reactions.removeAll { $0.emojiName == emoji && $0.userId == segments[1] }
                    posts[channelId]![index].metadata = metadata
                    break
                }
            }
            return object(["status": "OK"])

        case ("POST", "teams") where segments.count == 3 && segments[2] == "search":
            fallthrough

        case ("POST", "teams") where segments.count == 4 && segments[3] == "search":
            let terms = ((jsonBody?["terms"] as? String) ?? "").lowercased()
            var matches: [String: Post] = [:]
            for list in posts.values {
                for post in list where post.rootId.isEmpty && post.message.lowercased().contains(terms) {
                    matches[post.id] = post
                }
            }
            let order = matches.values.sorted { $0.createAt > $1.createAt }.map(\.id)
            return encode(PostList(order: order, posts: matches))

        default:
            return object(["message": "unhandled \(method) \(relative)", "id": "unknown.route"], status: 404)
        }
    }

    private func postList(for channelId: String, before: String?) -> HTTPResponse {
        let all = posts[channelId] ?? []
        let roots = all.filter { $0.rootId.isEmpty }.sorted { $0.createAt > $1.createAt }
        let selected: [Post]
        if let before, let cutoff = all.first(where: { $0.id == before })?.createAt {
            selected = roots.filter { $0.createAt < cutoff }
        } else {
            selected = roots
        }
        var map: [String: Post] = [:]
        for root in selected {
            let replyCount = all.filter { $0.rootId == root.id }.count
            var copy = root
            copy.replyCount = max(copy.replyCount, replyCount)
            map[root.id] = copy
        }
        return encode(PostList(
            order: selected.map(\.id),
            posts: map,
            nextPostId: "",
            prevPostId: selected.last?.id ?? ""
        ))
    }
}

/// `HTTPTransport` that forwards requests to a `FakeServer`.
struct FakeTransport: HTTPTransport {
    let server: FakeServer

    func send(_ request: URLRequest) async throws -> HTTPResponse {
        try await server.handle(request)
    }
}

/// In-memory notification sink.
actor RecordingNotificationService: NotificationService {
    private(set) var delivered: [LocalNotification] = []
    private(set) var removedChannels: [String] = []

    func deliver(_ notification: LocalNotification) async {
        delivered.append(notification)
    }

    func removeNotifications(channelId: String) async {
        removedChannels.append(channelId)
        delivered.removeAll { $0.channelId == channelId }
    }

    func notifications() -> [LocalNotification] { delivered }
    func reset() { delivered.removeAll(); removedChannels.removeAll() }
}

/// Scriptable websocket used by realtime tests.
final class FakeSocket: RealtimeSocket, @unchecked Sendable {
    private let lock = NSLock()
    private var queue: [Result<String, Error>] = []
    private var waiter: CheckedContinuation<String, Error>?
    private var cancelled = false
    private(set) var sent: [String] = []
    var onSend: (@Sendable (FakeSocket, String) -> Void)?

    func resume() {}

    func cancel() {
        lock.lock()
        cancelled = true
        let pending = waiter
        waiter = nil
        lock.unlock()
        pending?.resume(throwing: CancellationError())
    }

    func send(text: String) async throws {
        lock.lock()
        sent.append(text)
        let handler = onSend
        lock.unlock()
        handler?(self, text)
    }

    func receive() async throws -> String {
        try await withCheckedThrowingContinuation { continuation in
            lock.lock()
            if !queue.isEmpty {
                let first = queue.removeFirst()
                lock.unlock()
                continuation.resume(with: first)
            } else if cancelled {
                lock.unlock()
                continuation.resume(throwing: CancellationError())
            } else {
                waiter = continuation
                lock.unlock()
            }
        }
    }

    func push(_ text: String) {
        lock.lock()
        if let pending = waiter {
            waiter = nil
            lock.unlock()
            pending.resume(returning: text)
        } else {
            queue.append(.success(text))
            lock.unlock()
        }
    }

    func close() {
        lock.lock()
        let pending = waiter
        waiter = nil
        cancelled = true
        lock.unlock()
        pending?.resume(throwing: CancellationError())
    }
}

final class FakeSocketFactory: RealtimeSocketFactory, @unchecked Sendable {
    private let lock = NSLock()
    private var created: [FakeSocket] = []
    var onSocket: (@Sendable (FakeSocket) -> Void)?

    func makeSocket(url: URL) -> any RealtimeSocket {
        let socket = FakeSocket()
        lock.lock()
        created.append(socket)
        let handler = onSocket
        lock.unlock()
        handler?(socket)
        return socket
    }

    func sockets() -> [FakeSocket] {
        lock.lock()
        defer { lock.unlock() }
        return created
    }
}
