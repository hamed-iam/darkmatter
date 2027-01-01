import XCTest
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
@testable import DarkMatterCore

@MainActor
final class ChatStoreTests: XCTestCase {
    // MARK: - Fixture

    fileprivate func makeUsers() -> [User] {
        [
            User(id: "u1", username: "alice", firstName: "Alice", lastName: "Example"),
            User(id: "u2", username: "bob", firstName: "Bob", lastName: "Builder"),
        ]
    }

    fileprivate func makeChannels() -> [Channel] {
        [
            Channel(id: "c1", teamId: "t1", type: .open, displayName: "Engineering", name: "engineering"),
            Channel(id: "c2", teamId: "t1", type: .open, displayName: "Random", name: "random"),
        ]
    }

    fileprivate func makeStore(
        server: FakeServer,
        cache: any ChatCache = InMemoryChatCache(),
        sessionStore: any SessionStore = InMemorySessionStore(),
        notifications: any NotificationService = NoopNotificationService(),
        factory: any RealtimeSocketFactory = NoopSocketFactory(),
        transport: (any HTTPTransport)? = nil
    ) -> ChatStore {
        ChatStore(
            cache: cache,
            sessionStore: sessionStore,
            notifications: notifications,
            transport: transport ?? FakeTransport(server: server),
            socketFactory: factory,
            realtimePolicy: ReconnectPolicy(initialDelay: 0.01, multiplier: 1, maxDelay: 0.02, jitterFraction: 0),
            realtimeSleep: { _ in try await Task.sleep(for: .milliseconds(5)) }
        )
    }

    private func waitUntil(timeout: TimeInterval = 3, _ condition: @MainActor () -> Bool) async -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if condition() { return true }
            try? await Task.sleep(for: .milliseconds(5))
        }
        return condition()
    }

    private func waitUntilAsync(timeout: TimeInterval = 3, _ condition: @escaping () async -> Bool) async -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if await condition() { return true }
            try? await Task.sleep(for: .milliseconds(5))
        }
        return await condition()
    }

    // MARK: - Tests

    func testSignInLoadsWorkspaceAndMarksSelectedChannelRead() async throws {
        let server = FakeServer(
            users: makeUsers(),
            teams: [Team(id: "t1", displayName: "Acme", name: "acme")],
            channels: makeChannels(),
            members: [
                ChannelMember(channelId: "c1", userId: "u1", msgCount: 2, mentionCount: 1, notifyProps: ["desktop": "default"]),
                ChannelMember(channelId: "c2", userId: "u1", msgCount: 3, mentionCount: 0, notifyProps: ["desktop": "default"]),
            ],
            posts: [
                Post(id: "p1", createAt: 1_000, userId: "u2", channelId: "c1", message: "Hello team"),
                Post(id: "p2", createAt: 2_000, userId: "u2", channelId: "c1", message: "Second message"),
                Post(id: "p3", createAt: 3_000, userId: "u2", channelId: "c2", message: "In random"),
            ],
            statuses: [UserStatus(userId: "u2", status: .online)]
        )
        let store = makeStore(server: server)
        let ok = await store.signIn(serverURL: "chat.example.test", loginId: "alice", password: "pw")
        XCTAssertTrue(ok)
        XCTAssertEqual(store.phase, .ready)
        XCTAssertEqual(store.currentUser?.id, "u1")
        XCTAssertEqual(store.serverURL?.absoluteString, "https://chat.example.test")
        XCTAssertEqual(store.teams.map(\.id), ["t1"])
        XCTAssertEqual(store.selectedTeamID, "t1")
        // The first channel returned by the server is selected.
        XCTAssertEqual(store.selectedChannelID, "c1")
        XCTAssertEqual(store.posts(for: "c1").map(\.id), ["p2", "p1"])
        // Viewing the selected channel clears its unread locally and on the server.
        XCTAssertEqual(store.unreadCount(for: "c1"), 0)
        XCTAssertEqual(store.unreadCount(for: "c2"), 3)
        XCTAssertEqual(store.totalUnreadChannels, 1)

        let requests = await server.recordedRequests()
        XCTAssertTrue(requests.contains { $0.method == "POST" && $0.path == "posts" } == false)
        XCTAssertTrue(requests.contains { $0.method == "POST" && $0.path == "channels/members/me/view" })
        XCTAssertTrue(requests.contains { $0.method == "POST" && $0.path == "channels/members/me/mark_read" })
        XCTAssertTrue(requests.contains { $0.path == "channels/c1/posts" && $0.query["collapsedThreads"] == "true" && $0.query["skipFetchThreads"] == "true" })
        XCTAssertTrue(requests.contains { $0.path == "users/me/teams/t1/channels/members" })
        XCTAssertTrue(requests.contains { $0.authorization == "Bearer test-token" })
    }

    func testSignInRejectsInvalidServerURL() async {
        let server = FakeServer(users: makeUsers(), teams: [], channels: [])
        let store = makeStore(server: server)
        let ok = await store.signIn(serverURL: "not a url at all", loginId: "alice", password: "pw")
        XCTAssertFalse(ok)
        XCTAssertNotNil(store.authError)
    }

    func testSignInShowsServerMessageForInvalidCredentials() async {
        let server = FakeServer(users: makeUsers(), teams: [], channels: [])
        await server.failNext(
            method: "POST",
            pathContains: "users/login",
            status: 401,
            body: #"{"id":"api.user.login.invalid_credentials_email_username","message":"Enter a valid email or username and/or password.","status_code":401}"#
        )
        let store = makeStore(server: server)
        let ok = await store.signIn(serverURL: "https://chat.example.test", loginId: "alice", password: "wrong")
        XCTAssertFalse(ok)
        XCTAssertEqual(store.authError, "Enter a valid email or username and/or password.")
        XCTAssertEqual(store.phase, .idle)
        XCTAssertNil(store.currentUser)
    }

    func testIncomingMessageUpdatesUnreadAndNotifies() async throws {
        let server = FakeServer(
            users: makeUsers(),
            teams: [Team(id: "t1", displayName: "Acme", name: "acme")],
            channels: makeChannels(),
            members: [
                ChannelMember(channelId: "c1", userId: "u1", msgCount: 0, mentionCount: 0, notifyProps: ["desktop": "default"]),
                ChannelMember(channelId: "c2", userId: "u1", msgCount: 0, mentionCount: 0, notifyProps: ["desktop": "default"]),
            ],
            posts: []
        )
        let notifications = RecordingNotificationService()
        let factory = FakeSocketFactory()
        factory.onSocket = { socket in
            socket.onSend = { sock, text in
                if text.contains("authentication_challenge") {
                    sock.push(#"{"event":"hello","data":{"server_version":"11.7.18"}}"#)
                }
            }
        }
        let store = makeStore(server: server, notifications: notifications, factory: factory)
        let ok = await store.signIn(serverURL: "https://chat.example.test", loginId: "alice", password: "pw")
        XCTAssertTrue(ok)
        let connected = await waitUntil { store.connectionState == .connected }
        XCTAssertTrue(connected)
        XCTAssertEqual(store.serverVersion, "11.7.18")

        let socket = try XCTUnwrap(factory.sockets().first)
        let post = Post(id: "rt1", createAt: 10_000, userId: "u2", channelId: "c2", message: "Hey @alice please review")
        let postJSON = String(decoding: try JSONEncoder().encode(post), as: UTF8.self)
        let envelope = """
        {"event":"posted","data":{"post":\(quoted(postJSON)),"mentions":"[\\"u1\\"]","channel_type":"O","sender_name":"@bob"},"broadcast":{"channel_id":"c2","team_id":"t1","user_id":"u2"},"seq":2}
        """
        socket.push(envelope)

        let updated = await waitUntil { store.unreadCount(for: "c2") == 1 }
        XCTAssertTrue(updated)
        XCTAssertEqual(store.mentionCount(for: "c2"), 1)
        XCTAssertEqual(store.posts(for: "c2").first?.id, "rt1")
        let delivered = await waitUntilAsync { await notifications.notifications().count == 1 }
        XCTAssertTrue(delivered)
        let deliveredNotes = await notifications.notifications()
        let note = try XCTUnwrap(deliveredNotes.first)
        XCTAssertEqual(note.postId, "rt1")
        XCTAssertEqual(note.channelId, "c2")
        XCTAssertEqual(note.reason, .mention)
        XCTAssertTrue(note.title.contains("Bob Builder"))
        XCTAssertTrue(note.title.contains("#random"))
        XCTAssertTrue(note.body.contains("@alice"))

        // A message in the channel the user is actively viewing neither increments unread nor notifies.
        let viewed = Post(id: "rt2", createAt: 11_000, userId: "u2", channelId: "c1", message: "live in c1")
        let viewedJSON = String(decoding: try JSONEncoder().encode(viewed), as: UTF8.self)
        socket.push("""
        {"event":"posted","data":{"post":\(quoted(viewedJSON)),"mentions":"[]"},"broadcast":{"channel_id":"c1","team_id":"t1"},"seq":3}
        """)
        let arrived = await waitUntil { store.posts(for: "c1").first?.id == "rt2" }
        XCTAssertTrue(arrived)
        XCTAssertEqual(store.unreadCount(for: "c1"), 0)
        let noteCount = await notifications.notifications().count
        XCTAssertEqual(noteCount, 1)
    }

    func testDirectMessageFromOtherUserNotifiesEvenWithoutMention() async throws {
        let dm = Channel(id: "c3", teamId: "t1", type: .direct, displayName: "", name: "u1__u2")
        let server = FakeServer(
            users: makeUsers(),
            teams: [Team(id: "t1", displayName: "Acme", name: "acme")],
            channels: makeChannels() + [dm],
            members: [
                ChannelMember(channelId: "c1", userId: "u1", notifyProps: ["desktop": "default"]),
                ChannelMember(channelId: "c2", userId: "u1", notifyProps: ["desktop": "default"]),
                ChannelMember(channelId: "c3", userId: "u1", notifyProps: ["desktop": "default"]),
            ]
        )
        let notifications = RecordingNotificationService()
        let factory = FakeSocketFactory()
        factory.onSocket = { socket in
            socket.onSend = { sock, text in
                if text.contains("authentication_challenge") { sock.push(#"{"event":"hello"}"#) }
            }
        }
        let store = makeStore(server: server, notifications: notifications, factory: factory)
        let ok = await store.signIn(serverURL: "https://chat.example.test", loginId: "alice", password: "pw")
        XCTAssertTrue(ok)
        _ = await waitUntil { store.connectionState == .connected }
        let socket = try XCTUnwrap(factory.sockets().first)

        // Outgoing message from the current user must never notify.
        let own = Post(id: "own1", createAt: 20_000, userId: "u1", channelId: "c3", message: "hi bob")
        socket.push("""
        {"event":"posted","data":{"post":\(quoted(String(decoding: try JSONEncoder().encode(own), as: UTF8.self))),"mentions":"[]"},"broadcast":{"channel_id":"c3","team_id":"t1"}}
        """)
        _ = await waitUntil { store.posts(for: "c3").contains(where: { $0.id == "own1" }) }
        let afterOwn = await notifications.notifications()
        XCTAssertTrue(afterOwn.isEmpty)

        let incoming = Post(id: "dm1", createAt: 21_000, userId: "u2", channelId: "c3", message: "hey there")
        socket.push("""
        {"event":"posted","data":{"post":\(quoted(String(decoding: try JSONEncoder().encode(incoming), as: UTF8.self))),"mentions":"[]"},"broadcast":{"channel_id":"c3","team_id":"t1"}}
        """)
        let got = await waitUntilAsync { await notifications.notifications().count == 1 }
        XCTAssertTrue(got)
        let dmNotes = await notifications.notifications()
        let note = try XCTUnwrap(dmNotes.first)
        XCTAssertEqual(note.reason, .directMessage)
        XCTAssertEqual(note.title, "Bob Builder")
        // DM channels still count as unread when not selected.
        XCTAssertEqual(store.unreadCount(for: "c3"), 1)
    }

    func testMutedChannelSuppressesNotifications() async throws {
        let server = FakeServer(
            users: makeUsers(),
            teams: [Team(id: "t1", displayName: "Acme", name: "acme")],
            channels: makeChannels(),
            members: [
                ChannelMember(channelId: "c1", userId: "u1", notifyProps: ["desktop": "default"]),
                ChannelMember(channelId: "c2", userId: "u1", notifyProps: ["desktop": "none", "push": "none", "email": "false", "mark_unread": "mention"]),
            ]
        )
        let notifications = RecordingNotificationService()
        let factory = FakeSocketFactory()
        factory.onSocket = { socket in
            socket.onSend = { sock, text in
                if text.contains("authentication_challenge") { sock.push(#"{"event":"hello"}"#) }
            }
        }
        let store = makeStore(server: server, notifications: notifications, factory: factory)
        _ = await store.signIn(serverURL: "https://chat.example.test", loginId: "alice", password: "pw")
        _ = await waitUntil { store.connectionState == .connected }
        XCTAssertTrue(store.isMuted(channelId: "c2"))
        XCTAssertEqual(store.totalUnreadChannels, 0, "Muted channels are excluded from the unread badge")
        let socket = try XCTUnwrap(factory.sockets().first)
        let post = Post(id: "m1", createAt: 30_000, userId: "u2", channelId: "c2", message: "@alice muted ping")
        socket.push("""
        {"event":"posted","data":{"post":\(quoted(String(decoding: try JSONEncoder().encode(post), as: UTF8.self))),"mentions":"[\\"u1\\"]"},"broadcast":{"channel_id":"c2","team_id":"t1"}}
        """)
        let arrived = await waitUntil { store.posts(for: "c2").first?.id == "m1" }
        XCTAssertTrue(arrived)
        try? await Task.sleep(for: .milliseconds(50))
        let notes = await notifications.notifications()
        XCTAssertTrue(notes.isEmpty)
        XCTAssertEqual(store.unreadCount(for: "c2"), 1)
    }

    func testOptimisticSendIsReplacedByServerPost() async throws {
        let server = FakeServer(
            users: makeUsers(),
            teams: [Team(id: "t1", displayName: "Acme", name: "acme")],
            channels: makeChannels(),
            members: [
                ChannelMember(channelId: "c1", userId: "u1", notifyProps: ["desktop": "default"]),
                ChannelMember(channelId: "c2", userId: "u1", notifyProps: ["desktop": "default"]),
            ]
        )
        let gate = Gate()
        let transport = GatedTransport(inner: FakeTransport(server: server), gate: gate, method: "POST", pathContains: "/posts")
        let store = makeStore(server: server, transport: transport)
        _ = await store.signIn(serverURL: "https://chat.example.test", loginId: "alice", password: "pw")
        XCTAssertEqual(store.selectedChannelID, "c1")

        let task = Task { await store.sendMessage(channelId: "c1", message: "optimistic hello") }
        let sawPending = await waitUntil { store.posts(for: "c1").first?.isPending == true }
        XCTAssertTrue(sawPending)
        let pending = try XCTUnwrap(store.posts(for: "c1").first)
        XCTAssertTrue(pending.id.hasPrefix("pending-"))
        XCTAssertEqual(pending.message, "optimistic hello")

        await gate.open()
        let sent = await task.value
        let serverPost = try XCTUnwrap(sent)
        XCTAssertEqual(store.posts(for: "c1").map(\.id), ["srv1-c1"])
        XCTAssertEqual(store.posts(for: "c1").first?.message, "optimistic hello")
        XCTAssertEqual(store.posts(for: "c1").first?.pendingPostId, pending.pendingPostId)
        XCTAssertFalse(store.posts(for: "c1").first?.isPending ?? true)
        XCTAssertEqual(serverPost.pendingPostId, pending.pendingPostId)
    }

    func testFailedSendMarksPendingAndRetrySucceeds() async throws {
        let server = FakeServer(
            users: makeUsers(),
            teams: [Team(id: "t1", displayName: "Acme", name: "acme")],
            channels: makeChannels(),
            members: [
                ChannelMember(channelId: "c1", userId: "u1", notifyProps: ["desktop": "default"]),
                ChannelMember(channelId: "c2", userId: "u1", notifyProps: ["desktop": "default"]),
            ]
        )
        let store = makeStore(server: server)
        _ = await store.signIn(serverURL: "https://chat.example.test", loginId: "alice", password: "pw")
        await server.failNext(method: "POST", pathContains: "/posts", status: 500)
        let failed = await store.sendMessage(channelId: "c1", message: "will retry")
        XCTAssertNil(failed)
        let pending = try XCTUnwrap(store.posts(for: "c1").first)
        XCTAssertTrue(pending.isPending)
        XCTAssertTrue(pending.didFailToSend)
        XCTAssertNotNil(store.lastServerError)

        await store.retrySend(postId: pending.id)
        let posts = store.posts(for: "c1")
        XCTAssertEqual(posts.count, 1)
        XCTAssertFalse(posts[0].isPending)
        XCTAssertEqual(posts[0].message, "will retry")
    }

    func testDiscardPendingRemovesPlaceholder() async throws {
        let server = FakeServer(
            users: makeUsers(),
            teams: [Team(id: "t1", displayName: "Acme", name: "acme")],
            channels: makeChannels(),
            members: [
                ChannelMember(channelId: "c1", userId: "u1", notifyProps: ["desktop": "default"]),
                ChannelMember(channelId: "c2", userId: "u1", notifyProps: ["desktop": "default"]),
            ]
        )
        let store = makeStore(server: server)
        _ = await store.signIn(serverURL: "https://chat.example.test", loginId: "alice", password: "pw")
        await server.failNext(method: "POST", pathContains: "/posts", status: 500)
        _ = await store.sendMessage(channelId: "c1", message: "bye")
        let pending = try XCTUnwrap(store.posts(for: "c1").first)
        store.discardPending(postId: pending.id)
        XCTAssertTrue(store.posts(for: "c1").isEmpty)
    }

    func testReactionsMuteFavoriteAndStatus() async throws {
        let server = FakeServer(
            users: makeUsers(),
            teams: [Team(id: "t1", displayName: "Acme", name: "acme")],
            channels: makeChannels(),
            members: [
                ChannelMember(channelId: "c1", userId: "u1", notifyProps: ["desktop": "default"]),
                ChannelMember(channelId: "c2", userId: "u1", notifyProps: ["desktop": "default"]),
            ],
            posts: [Post(id: "p1", createAt: 1_000, userId: "u2", channelId: "c1", message: "React to me")]
        )
        let store = makeStore(server: server)
        _ = await store.signIn(serverURL: "https://chat.example.test", loginId: "alice", password: "pw")

        await store.toggleReaction(postId: "p1", emojiName: "+1")
        XCTAssertTrue(store.posts(for: "c1").first?.hasReacted("+1", userId: "u1") ?? false)
        await store.toggleReaction(postId: "p1", emojiName: "+1")
        XCTAssertFalse(store.posts(for: "c1").first?.hasReacted("+1", userId: "u1") ?? true)

        await store.toggleMute(channelId: "c2")
        XCTAssertTrue(store.isMuted(channelId: "c2"))
        var requests = await server.recordedRequests()
        let muteRequest = try XCTUnwrap(requests.last { $0.method == "PUT" && $0.path == "channels/c2/members/u1/notify_props" })
        let muteBody = try XCTUnwrap(JSONSerialization.jsonObject(with: muteRequest.body) as? [String: Any])
        XCTAssertEqual(muteBody["desktop"] as? String, "none")
        XCTAssertEqual(muteBody["mark_unread"] as? String, "mention")
        await store.toggleMute(channelId: "c2")
        XCTAssertFalse(store.isMuted(channelId: "c2"))

        await store.toggleFavorite(channelId: "c1")
        XCTAssertTrue(store.isFavorite(channelId: "c1"))
        await store.toggleFavorite(channelId: "c1")
        XCTAssertFalse(store.isFavorite(channelId: "c1"))
        XCTAssertEqual(store.notificationPolicySnapshot().isDoNotDisturb, false)

        await store.setStatus(.dnd)
        XCTAssertEqual(store.myStatus, .dnd)
        XCTAssertEqual(store.notificationPolicySnapshot().isDoNotDisturb, true)
        requests = await server.recordedRequests()
        XCTAssertTrue(requests.contains { $0.method == "POST" && $0.path == "reactions" })
        XCTAssertTrue(requests.contains { $0.method == "DELETE" && $0.path.hasPrefix("users/u1/posts/p1/reactions/") })
        XCTAssertTrue(requests.contains { $0.method == "PUT" && $0.path == "users/me/preferences" })
        XCTAssertTrue(requests.contains { $0.method == "PUT" && $0.path == "users/u1/status" })
        let statusRequest = try XCTUnwrap(requests.last { $0.method == "PUT" && $0.path == "users/u1/status" })
        let statusBody = try XCTUnwrap(JSONSerialization.jsonObject(with: statusRequest.body) as? [String: Any])
        XCTAssertEqual(statusBody["status"] as? String, "dnd")
        XCTAssertEqual(statusBody["user_id"] as? String, "u1")
    }

    func testEditAndDeletePost() async throws {
        let server = FakeServer(
            users: makeUsers(),
            teams: [Team(id: "t1", displayName: "Acme", name: "acme")],
            channels: makeChannels(),
            members: [
                ChannelMember(channelId: "c1", userId: "u1", notifyProps: ["desktop": "default"]),
                ChannelMember(channelId: "c2", userId: "u1", notifyProps: ["desktop": "default"]),
            ],
            posts: [
                Post(id: "p1", createAt: 1_000, userId: "u1", channelId: "c1", message: "original"),
                Post(id: "p2", createAt: 2_000, userId: "u1", channelId: "c1", message: "delete me"),
            ]
        )
        let store = makeStore(server: server)
        _ = await store.signIn(serverURL: "https://chat.example.test", loginId: "alice", password: "pw")
        await store.editPost(postId: "p1", message: "edited")
        let edited = try XCTUnwrap(store.posts(for: "c1").first { $0.id == "p1" })
        XCTAssertEqual(edited.message, "edited")
        XCTAssertGreaterThan(edited.editAt, 0)

        await store.deletePost(postId: "p2")
        XCTAssertNil(store.posts(for: "c1").first { $0.id == "p2" })
        let requests = await server.recordedRequests()
        XCTAssertTrue(requests.contains { $0.method == "PUT" && $0.path == "posts/p1/patch" })
        XCTAssertTrue(requests.contains { $0.method == "DELETE" && $0.path == "posts/p2" })
    }

    func testThreadsFoldReplyCountAndOpenThread() async throws {
        let root = Post(id: "p1", createAt: 1_000, userId: "u2", channelId: "c1", message: "root")
        let reply = Post(id: "r1", createAt: 2_000, userId: "u2", channelId: "c1", rootId: "p1", message: "reply")
        let server = FakeServer(
            users: makeUsers(),
            teams: [Team(id: "t1", displayName: "Acme", name: "acme")],
            channels: makeChannels(),
            members: [
                ChannelMember(channelId: "c1", userId: "u1", notifyProps: ["desktop": "default"]),
                ChannelMember(channelId: "c2", userId: "u1", notifyProps: ["desktop": "default"]),
            ],
            posts: [root, reply]
        )
        let factory = FakeSocketFactory()
        factory.onSocket = { socket in
            socket.onSend = { sock, text in
                if text.contains("authentication_challenge") { sock.push(#"{"event":"hello"}"#) }
            }
        }
        let store = makeStore(server: server, factory: factory)
        _ = await store.signIn(serverURL: "https://chat.example.test", loginId: "alice", password: "pw")
        _ = await waitUntil { store.connectionState == .connected }
        XCTAssertEqual(store.posts(for: "c1").map(\.id), ["p1"], "Replies are not top-level posts")
        XCTAssertEqual(store.posts(for: "c1").first?.replyCount, 1)

        await store.openThread(rootId: "p1")
        XCTAssertEqual(store.threadRootID, "p1")
        XCTAssertEqual(Set(store.threadPosts.map(\.id)), ["p1", "r1"])

        // A realtime reply increments the root count exactly once.
        let socket = try XCTUnwrap(factory.sockets().first)
        let liveReply = Post(id: "r2", createAt: 3_000, userId: "u2", channelId: "c1", rootId: "p1", message: "another reply")
        socket.push("""
        {"event":"posted","data":{"post":\(quoted(String(decoding: try JSONEncoder().encode(liveReply), as: UTF8.self))),"mentions":"[]"},"broadcast":{"channel_id":"c1","team_id":"t1"}}
        """)
        let updated = await waitUntil { store.posts(for: "c1").first?.replyCount == 2 }
        XCTAssertTrue(updated)
        XCTAssertTrue(store.threadPosts.contains { $0.id == "r2" })
        // Re-delivery of the same event must not double count.
        socket.push("""
        {"event":"posted","data":{"post":\(quoted(String(decoding: try JSONEncoder().encode(liveReply), as: UTF8.self))),"mentions":"[]"},"broadcast":{"channel_id":"c1","team_id":"t1"}}
        """)
        try? await Task.sleep(for: .milliseconds(50))
        XCTAssertEqual(store.posts(for: "c1").first?.replyCount, 2)

        store.closeThread()
        XCTAssertNil(store.threadRootID)
        XCTAssertTrue(store.threadPosts.isEmpty)
    }

    func testSelectChannelClearsUnreadAndPostsDraftIsPerChannel() async throws {
        let server = FakeServer(
            users: makeUsers(),
            teams: [Team(id: "t1", displayName: "Acme", name: "acme")],
            channels: makeChannels(),
            members: [
                ChannelMember(channelId: "c1", userId: "u1", notifyProps: ["desktop": "default"]),
                ChannelMember(channelId: "c2", userId: "u1", msgCount: 4, mentionCount: 2, notifyProps: ["desktop": "default"]),
            ]
        )
        let store = makeStore(server: server)
        _ = await store.signIn(serverURL: "https://chat.example.test", loginId: "alice", password: "pw")
        store.setDraft("hello draft", for: "c2")
        await store.selectChannel("c2")
        XCTAssertEqual(store.selectedChannelID, "c2")
        XCTAssertEqual(store.unreadCount(for: "c2"), 0)
        XCTAssertEqual(store.mentionCount(for: "c2"), 0)
        XCTAssertEqual(store.draft(for: "c2"), "hello draft")
        XCTAssertEqual(store.draft(for: "c1"), "")
        XCTAssertEqual(store.lastChannelByTeam["t1"], "c2")
        let refreshedMember = await server.member("c2")
        XCTAssertEqual(refreshedMember?.msgCount, 0)
    }

    func testSearchReturnsMatchingPosts() async throws {
        let server = FakeServer(
            users: makeUsers(),
            teams: [Team(id: "t1", displayName: "Acme", name: "acme")],
            channels: makeChannels(),
            members: [
                ChannelMember(channelId: "c1", userId: "u1", notifyProps: ["desktop": "default"]),
                ChannelMember(channelId: "c2", userId: "u1", notifyProps: ["desktop": "default"]),
            ],
            posts: [
                Post(id: "p1", createAt: 1_000, userId: "u2", channelId: "c1", message: "deploy succeeded"),
                Post(id: "p2", createAt: 2_000, userId: "u2", channelId: "c2", message: "lunch plans"),
            ]
        )
        let store = makeStore(server: server)
        _ = await store.signIn(serverURL: "https://chat.example.test", loginId: "alice", password: "pw")
        await store.search(terms: "deploy")
        XCTAssertEqual(store.searchResults.map(\.id), ["p1"])
        XCTAssertEqual(store.searchQuery, "deploy")
        store.clearSearch()
        XCTAssertTrue(store.searchResults.isEmpty)
        XCTAssertEqual(store.searchQuery, "")
    }

    func testCachePersistsAndRestoresOffline() async throws {
        let server = FakeServer(
            users: makeUsers(),
            teams: [Team(id: "t1", displayName: "Acme", name: "acme")],
            channels: makeChannels(),
            members: [
                ChannelMember(channelId: "c1", userId: "u1", notifyProps: ["desktop": "default"]),
                ChannelMember(channelId: "c2", userId: "u1", notifyProps: ["desktop": "default"]),
            ],
            posts: [Post(id: "p1", createAt: 1_000, userId: "u2", channelId: "c1", message: "cached message")]
        )
        let cache = InMemoryChatCache()
        let first = makeStore(server: server, cache: cache)
        _ = await first.signIn(serverURL: "https://chat.example.test", loginId: "alice", password: "pw")
        first.setDraft("unsent", for: "c2")
        await first.persistCache()
        let session = AuthSession(serverURL: URL(string: "https://chat.example.test")!, token: "test-token", user: makeUsers()[0])
        let cachedSnapshot = await cache.load(key: ServerURL.cacheKey(serverURL: session.serverURL, userID: session.user.id))
        XCTAssertNotNil(cachedSnapshot, "first store must have written the cache under the session key")
        XCTAssertEqual(cachedSnapshot?.teams.map(\.id), ["t1"])

        let offline = makeStore(
            server: server,
            cache: cache,
            sessionStore: InMemorySessionStore(session: session),
            transport: OfflineTransport()
        )
        await offline.start()
        XCTAssertEqual(offline.phase, .ready)
        XCTAssertEqual(offline.currentUser?.id, "u1")
        XCTAssertEqual(offline.teams.map(\.id), ["t1"])
        XCTAssertEqual(offline.posts(for: "c1").map(\.id), ["p1"])
        XCTAssertEqual(offline.selectedChannelID, "c1")
        XCTAssertEqual(offline.draft(for: "c2"), "unsent")
        XCTAssertNotNil(offline.lastServerError)
    }

    func testExpiredSessionSignsOutAndClearsState() async throws {
        let server = FakeServer(
            users: makeUsers(),
            teams: [Team(id: "t1", displayName: "Acme", name: "acme")],
            channels: makeChannels(),
            members: [
                ChannelMember(channelId: "c1", userId: "u1", notifyProps: ["desktop": "default"]),
                ChannelMember(channelId: "c2", userId: "u1", notifyProps: ["desktop": "default"]),
            ]
        )
        let cache = InMemoryChatCache()
        let first = makeStore(server: server, cache: cache)
        _ = await first.signIn(serverURL: "https://chat.example.test", loginId: "alice", password: "pw")
        await first.persistCache()
        let session = AuthSession(serverURL: URL(string: "https://chat.example.test")!, token: "test-token", user: makeUsers()[0])

        await server.failNext(method: "GET", pathContains: "users/me", status: 401, body: #"{"id":"api.context.session_expired.app_error","message":"Invalid or expired session, please login again."}"#)
        let sessionStore = InMemorySessionStore(session: session)
        let second = makeStore(server: server, cache: cache, sessionStore: sessionStore)
        await second.start()
        XCTAssertEqual(second.phase, .idle)
        XCTAssertNil(second.currentUser)
        XCTAssertTrue(second.teams.isEmpty)
        XCTAssertEqual(second.authError, "Your session has expired. Please sign in again.")
        let remaining = await sessionStore.load()
        XCTAssertNil(remaining)
        let cached = await cache.load(key: ServerURL.cacheKey(serverURL: session.serverURL, userID: session.user.id))
        XCTAssertNil(cached)
    }

    func testSignOutClearsEverything() async throws {
        let server = FakeServer(
            users: makeUsers(),
            teams: [Team(id: "t1", displayName: "Acme", name: "acme")],
            channels: makeChannels(),
            members: [
                ChannelMember(channelId: "c1", userId: "u1", notifyProps: ["desktop": "default"]),
                ChannelMember(channelId: "c2", userId: "u1", notifyProps: ["desktop": "default"]),
            ]
        )
        let sessionStore = InMemorySessionStore()
        let store = makeStore(server: server, sessionStore: sessionStore)
        _ = await store.signIn(serverURL: "https://chat.example.test", loginId: "alice", password: "pw")
        await store.signOut()
        XCTAssertEqual(store.phase, .idle)
        XCTAssertNil(store.currentUser)
        let session = await sessionStore.load()
        XCTAssertNil(session)
        let requests = await server.recordedRequests()
        XCTAssertTrue(requests.contains { $0.method == "POST" && $0.path == "users/logout" })
    }
    func testOpenDirectMessageCreatesAndReusesDirectChannel() async throws {
        let users = makeUsers() + [User(id: "u3", username: "carol", firstName: "Carol", lastName: "Customer")]
        let existing = Channel(id: "dm-u1-u2", teamId: "t1", type: .direct, displayName: "", name: "u1__u2")
        let server = FakeServer(
            users: users,
            teams: [Team(id: "t1", displayName: "Acme", name: "acme")],
            channels: makeChannels() + [existing]
        )
        let store = makeStore(server: server)
        let ok = await store.signIn(serverURL: "chat.example.test", loginId: "alice", password: "pw")
        XCTAssertTrue(ok)
        let reused = try await store.openDirectMessage(with: "u2")
        XCTAssertEqual(reused.id, "dm-u1-u2")
        let created = try await store.openDirectMessage(with: "u3")
        XCTAssertEqual(created.id, "dm-u1-u3")
        XCTAssertTrue(store.channels(for: "t1").contains { $0.id == "dm-u1-u3" })
        let again = try await store.openDirectMessage(with: "u3")
        XCTAssertEqual(again.id, "dm-u1-u3")
        let requests = await server.recordedRequests()
        XCTAssertTrue(requests.contains { $0.method == "POST" && $0.path == "channels/direct" })
    }
}

// MARK: - Helpers

private func quoted(_ text: String) -> String {
    let data = try! JSONSerialization.data(withJSONObject: [text], options: [])
    let array = String(decoding: data, as: UTF8.self)
    return String(array.dropFirst().dropLast())
}

private struct NoopSocketFactory: RealtimeSocketFactory {
    func makeSocket(url: URL) -> any RealtimeSocket { OfflineSocket() }
}

private final class OfflineSocket: RealtimeSocket, @unchecked Sendable {
    func resume() {}
    func cancel() {}
    func send(text: String) async throws { throw CancellationError() }
    func receive() async throws -> String { throw CancellationError() }
}

private struct OfflineTransport: HTTPTransport {
    func send(_ request: URLRequest) async throws -> HTTPResponse {
        throw MattermostError.network("The Internet connection appears to be offline.")
    }
}

private actor Gate {
    private var isOpen = false
    private var waiters: [CheckedContinuation<Void, Never>] = []

    func wait() async {
        if isOpen { return }
        await withCheckedContinuation { continuation in
            if isOpen { continuation.resume() } else { waiters.append(continuation) }
        }
    }

    func open() {
        isOpen = true
        let pending = waiters
        waiters.removeAll()
        for waiter in pending { waiter.resume() }
    }
}

private struct GatedTransport: HTTPTransport {
    let inner: FakeTransport
    let gate: Gate
    let method: String
    let pathContains: String

    func send(_ request: URLRequest) async throws -> HTTPResponse {
        if request.httpMethod == method, let path = request.url?.path, path.contains(pathContains) {
            await gate.wait()
        }
        return try await inner.send(request)
    }
}
