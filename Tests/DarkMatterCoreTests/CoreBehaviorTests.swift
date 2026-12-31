import XCTest
@testable import DarkMatterCore

final class ServerURLTests: XCTestCase {
    func testNormalizesInput() {
        XCTAssertEqual(ServerURL.normalize("chat.example.com")?.absoluteString, "https://chat.example.com")
        XCTAssertEqual(ServerURL.normalize("https://chat.example.com/")?.absoluteString, "https://chat.example.com")
        XCTAssertEqual(ServerURL.normalize("https://chat.example.com/api/v4")?.absoluteString, "https://chat.example.com")
        XCTAssertEqual(ServerURL.normalize("https://chat.example.com/subpath/api/v4/")?.absoluteString, "https://chat.example.com/subpath")
        XCTAssertEqual(ServerURL.normalize("http://localhost:8065")?.absoluteString, "http://localhost:8065")
        XCTAssertEqual(ServerURL.normalize("http://127.0.0.1:8065/")?.absoluteString, "http://127.0.0.1:8065")
        XCTAssertEqual(ServerURL.normalize("chat.example.com/?foo=bar#frag")?.absoluteString, "https://chat.example.com")
        XCTAssertNil(ServerURL.normalize(""))
        XCTAssertNil(ServerURL.normalize("   "))
    }

    func testDerivesAPIAndWebSocketURLs() throws {
        let url = try XCTUnwrap(ServerURL.normalize("https://chat.example.com/sub"))
        XCTAssertEqual(ServerURL.apiBaseURL(for: url).absoluteString, "https://chat.example.com/sub/api/v4")
        XCTAssertEqual(ServerURL.webSocketURL(for: url)?.absoluteString, "wss://chat.example.com/sub/api/v4/websocket")
        let local = try XCTUnwrap(ServerURL.normalize("http://localhost:8065"))
        XCTAssertEqual(ServerURL.webSocketURL(for: local)?.absoluteString, "ws://localhost:8065/api/v4/websocket")
    }

    func testCacheKeyIsStableAndDistinct() throws {
        let a = try XCTUnwrap(ServerURL.normalize("https://chat.example.com"))
        let b = try XCTUnwrap(ServerURL.normalize("https://chat.example.com/"))
        let other = try XCTUnwrap(ServerURL.normalize("https://other.example.com"))
        XCTAssertEqual(ServerURL.cacheKey(serverURL: a, userID: "u1"), ServerURL.cacheKey(serverURL: b, userID: "u1"))
        XCTAssertNotEqual(ServerURL.cacheKey(serverURL: a, userID: "u1"), ServerURL.cacheKey(serverURL: other, userID: "u1"))
        XCTAssertNotEqual(ServerURL.cacheKey(serverURL: a, userID: "u1"), ServerURL.cacheKey(serverURL: a, userID: "u2"))
    }
}

final class ModelDecodingTests: XCTestCase {
    func testUserDisplayNameAndRoles() throws {
        let json = #"{"id":"u1","username":"alice","first_name":"Alice","last_name":"Example","roles":"system_user system_admin","email":null}"#
        let user = try JSONDecoder().decode(User.self, from: Data(json.utf8))
        XCTAssertEqual(user.displayName, "Alice Example")
        XCTAssertTrue(user.isSystemAdmin)
        XCTAssertFalse(user.isGuest)
        XCTAssertEqual(user.initials, "AE")
    }

    func testPostTolerantDecodingAndFlags() throws {
        let json = #"{"id":"p1","create_at":1000,"user_id":"u1","channel_id":"c1","message":"hi","reply_count":2,"metadata":{"reactions":[{"user_id":"u2","post_id":"p1","emoji_name":"+1","create_at":5}]}}"#
        let post = try JSONDecoder().decode(Post.self, from: Data(json.utf8))
        XCTAssertEqual(post.replyCount, 2)
        XCTAssertEqual(post.reactions.count, 1)
        XCTAssertTrue(post.hasReacted("+1", userId: "u2"))
        XCTAssertFalse(post.wasEdited)
        XCTAssertFalse(post.isPending)
        XCTAssertEqual(post.props, [:])
    }

    func testChannelMemberMuteDetection() {
        var member = ChannelMember(channelId: "c1", userId: "u1", msgCount: 0, mentionCount: 0, notifyProps: [:])
        XCTAssertFalse(member.isMuted)
        member.notifyProps = ["desktop": "none", "push": "none", "email": "false", "mark_unread": "mention"]
        XCTAssertTrue(member.isMuted)
        member.notifyProps = ["desktop": "mention", "push": "mention", "email": "true", "mark_unread": "all"]
        XCTAssertFalse(member.isMuted)
        XCTAssertEqual(ChannelNotifyProps.muted.desktop, "none")
        XCTAssertEqual(ChannelNotifyProps.unmuted.desktop, "mention")
    }

    func testPostListOrdersPostsAsGivenAndSkipsMissing() {
        let a = Post(id: "a", createAt: 100, userId: "u1", channelId: "c1", message: "a")
        let b = Post(id: "b", createAt: 300, userId: "u1", channelId: "c1", message: "b")
        let c = Post(id: "c", createAt: 200, userId: "u1", channelId: "c1", message: "c")
        let list = PostList(order: ["a", "missing", "b", "c"], posts: ["a": a, "b": b, "c": c])
        XCTAssertEqual(list.orderedPosts.map(\.id), ["a", "b", "c"])
    }

    func testRealtimeEventParser() throws {
        let hello = try XCTUnwrap(RealtimeEventParser.parse(Data(#"{"event":"hello","data":{"server_version":"11.7.18"}}"#.utf8)))
        XCTAssertEqual(hello, .hello(serverVersion: "11.7.18"))

        let postJSON = #"{\"id\":\"p1\",\"create_at\":1000,\"user_id\":\"u2\",\"channel_id\":\"c1\",\"message\":\"hello @alice\"}"#
        let postedRaw = "{\"event\":\"posted\",\"data\":{\"post\":\"\(postJSON)\",\"mentions\":\"[\\\"u1\\\"]\",\"channel_type\":\"D\"},\"broadcast\":{\"channel_id\":\"c1\",\"team_id\":\"t1\",\"user_id\":\"u2\"}}"
        let posted = try XCTUnwrap(RealtimeEventParser.parse(Data(postedRaw.utf8)))
        guard case .posted(let event) = posted else { return XCTFail("Expected posted event") }
        XCTAssertEqual(event.post.id, "p1")
        XCTAssertEqual(event.channelId, "c1")
        XCTAssertEqual(event.teamId, "t1")
        XCTAssertEqual(event.mentions, ["u1"])
        XCTAssertEqual(event.channelType, "D")

        let typing = try XCTUnwrap(RealtimeEventParser.parse(Data(#"{"event":"typing","data":{"channel_id":"c1","user_id":"u2","parent_id":"p1"}}"#.utf8)))
        XCTAssertEqual(typing, .typing(TypingEvent(userId: "u2", channelId: "c1", parentId: "p1")))

        let status = try XCTUnwrap(RealtimeEventParser.parse(Data(#"{"event":"status_change","data":{"status":"dnd"},"broadcast":{"user_id":"u2"}}"#.utf8)))
        guard case .statusChange(let userStatus) = status else { return XCTFail("Expected status change") }
        XCTAssertEqual(userStatus.userId, "u2")
        XCTAssertEqual(userStatus.status, .dnd)

        let channel = try XCTUnwrap(RealtimeEventParser.parse(Data(#"{"event":"channel_created","data":{}}"#.utf8)))
        XCTAssertEqual(channel, .channelsChanged(reason: "channel_created"))

        let reactionRaw = #"{"event":"reaction_added","data":{"reaction":"{\"user_id\":\"u2\",\"post_id\":\"p1\",\"emoji_name\":\"tada\",\"create_at\":5}"}}"#
        let reaction = try XCTUnwrap(RealtimeEventParser.parse(Data(reactionRaw.utf8)))
        XCTAssertEqual(reaction, .reactionAdded(Reaction(userId: "u2", postId: "p1", emojiName: "tada", createAt: 5)))

        let unknown = try XCTUnwrap(RealtimeEventParser.parse(Data(#"{"event":"something_new","data":{}}"#.utf8)))
        XCTAssertEqual(unknown, .unknown(name: "something_new"))

        XCTAssertNil(RealtimeEventParser.parse(Data(#"{"data":{}}"#.utf8)))
        XCTAssertNil(RealtimeEventParser.parse(Data("not json".utf8)))
        XCTAssertNil(RealtimeEventParser.parse(Data(#"{"event":"channel_viewed","data":{}}"#.utf8)))
    }
}

final class MentionParserTests: XCTestCase {
    func testExtractsMentionsIgnoringCodeAndLinks() {
        let text = "Hey @Alice and @bob, ping @channel. `@incode` ```@fenced``` [@link](https://example.com/@url) @here"
        let mentions = MentionParser.mentions(in: text)
        XCTAssertTrue(mentions.contains("alice"))
        XCTAssertTrue(mentions.contains("bob"))
        XCTAssertTrue(mentions.contains("channel"))
        XCTAssertTrue(mentions.contains("here"))
        XCTAssertFalse(mentions.contains("incode"))
        XCTAssertFalse(mentions.contains("fenced"))
        XCTAssertFalse(mentions.contains("url"))
        XCTAssertFalse(mentions.contains("link"))
    }

    func testEmailIsNotAMention() {
        let mentions = MentionParser.mentions(in: "contact support@example.com for help")
        XCTAssertTrue(mentions.isEmpty)
    }

    func testChannelWideMentionHelpers() {
        XCTAssertTrue(MentionParser.hasChannelWideMention("hello @all"))
        XCTAssertTrue(MentionParser.hasChannelWideMention("hello @HERE"))
        XCTAssertFalse(MentionParser.hasChannelWideMention("hello @alice"))
        XCTAssertTrue(MentionParser.mentions("hi @alice", username: "Alice"))
        XCTAssertFalse(MentionParser.mentions("hi @alice", username: "bob"))
    }
}

final class NotificationPolicyTests: XCTestCase {
    private let channel = Channel(id: "c1", teamId: "t1", type: .open, displayName: "General", name: "general")
    private let dm = Channel(id: "d1", teamId: "t1", type: .direct, displayName: "", name: "u1__u2")

    private func event(
        message: String,
        channelId: String = "c1",
        userId: String = "u2",
        mentions: [String] = [],
        rootId: String = "",
        channelType: String = "O"
    ) -> PostedEvent {
        let post = Post(id: "p1", createAt: 1, userId: userId, channelId: channelId, rootId: rootId, message: message)
        return PostedEvent(
            post: post,
            channelId: channelId,
            teamId: "t1",
            senderName: "@bob",
            channelType: channelType,
            channelName: "general",
            channelDisplayName: "General",
            mentions: mentions
        )
    }

    private func policy(
        mode: NotificationMode = .mentionsAndDirectMessages,
        active: Bool = false,
        selected: String? = nil,
        muted: Set<String> = [],
        dnd: Bool = false
    ) -> NotificationPolicy {
        NotificationPolicy(mode: mode, isAppActive: active, selectedChannelID: selected, currentUserID: "u1", currentUsername: "alice", mutedChannelIDs: muted, isDoNotDisturb: dnd)
    }

    func testMentionNotifies() {
        let decision = policy().decision(for: event(message: "hey @alice", mentions: ["u1"]), channel: channel)
        XCTAssertEqual(decision, .notify(.mention))
    }

    func testMentionByUsernameWithoutMentionIDs() {
        let decision = policy().decision(for: event(message: "hey @alice"), channel: channel)
        XCTAssertEqual(decision, .notify(.mention))
    }

    func testChannelWideMentionNotifies() {
        let decision = policy().decision(for: event(message: "announcement @channel"), channel: channel)
        XCTAssertEqual(decision, .notify(.channelWideMention))
    }

    func testPlainMessageInChannelSuppressedByDefault() {
        let decision = policy().decision(for: event(message: "just chatting"), channel: channel)
        XCTAssertEqual(decision, .suppress(.notMentioned))
    }

    func testAllMessagesModeNotifies() {
        let decision = policy(mode: .allMessages).decision(for: event(message: "just chatting"), channel: channel)
        XCTAssertEqual(decision, .notify(.allMessages))
    }

    func testOffModeSuppressesEverything() {
        let decision = policy(mode: .off).decision(for: event(message: "@alice", channelId: "d1", mentions: ["u1"], channelType: "D"), channel: dm)
        XCTAssertEqual(decision, .suppress(.disabled))
    }

    func testOwnPostSuppressed() {
        let decision = policy(mode: .allMessages).decision(for: event(message: "@alice @channel", userId: "u1", mentions: ["u1"]), channel: channel)
        XCTAssertEqual(decision, .suppress(.ownPost))
    }

    func testMutedChannelSuppressed() {
        let decision = policy(muted: ["c1"]).decision(for: event(message: "@alice", mentions: ["u1"]), channel: channel)
        XCTAssertEqual(decision, .suppress(.mutedChannel))
    }

    func testViewingSelectedChannelWhileActiveSuppressed() {
        let decision = policy(mode: .allMessages, active: true, selected: "c1").decision(for: event(message: "hi"), channel: channel)
        XCTAssertEqual(decision, .suppress(.viewingChannel))
        let inactive = policy(mode: .allMessages, active: false, selected: "c1").decision(for: event(message: "hi"), channel: channel)
        XCTAssertEqual(inactive, .notify(.allMessages))
    }

    func testDoNotDisturbSuppressesNonMentionsAndAllowsDirectMentions() {
        let plain = policy(mode: .allMessages, dnd: true).decision(for: event(message: "hi"), channel: channel)
        XCTAssertEqual(plain, .suppress(.doNotDisturb))
        let mention = policy(dnd: true).decision(for: event(message: "@alice", mentions: ["u1"]), channel: channel)
        XCTAssertEqual(mention, .notify(.mention))
    }

    func testDirectMessageNotifiesWithoutMention() {
        let decision = policy().decision(for: event(message: "hi", channelId: "d1", channelType: "D"), channel: dm)
        XCTAssertEqual(decision, .notify(.directMessage))
    }

    func testGroupDirectMessageNotifiesOnlyOnMention() {
        let group = Channel(id: "g1", teamId: "t1", type: .group, displayName: "", name: "")
        let plain = policy().decision(for: event(message: "hi", channelId: "g1", channelType: "G"), channel: group)
        XCTAssertEqual(plain, .suppress(.notMentioned))
        let all = policy(mode: .allMessages).decision(for: event(message: "hi", channelId: "g1", channelType: "G"), channel: group)
        XCTAssertEqual(all, .notify(.allMessages))
    }

    func testThreadReplyNotifiesOnlyRootAuthor() {
        let reply = event(message: "replying", rootId: "root")
        let mine = policy().decision(for: reply, channel: channel, threadRootAuthorID: "u1")
        XCTAssertEqual(mine, .notify(.threadReply))
        let theirs = policy().decision(for: reply, channel: channel, threadRootAuthorID: "u3")
        XCTAssertEqual(theirs, .suppress(.notMentioned))
        let mentioned = policy().decision(for: event(message: "@alice", mentions: ["u1"], rootId: "root"), channel: channel, threadRootAuthorID: "u3")
        XCTAssertEqual(mentioned, .notify(.mention))
    }
}

final class MessageTextTests: XCTestCase {
    func testPlainTextStripsMarkdown() {
        let markdown = "**bold** and _italic_ with `code` and [link](https://example.com) plus\n> quote"
        let plain = MessageText.plainText(from: markdown, maxLength: 200)
        XCTAssertFalse(plain.contains("**"))
        XCTAssertFalse(plain.contains("_italic_"))
        XCTAssertFalse(plain.contains("`code`"))
        XCTAssertFalse(plain.contains("https://example.com"))
        XCTAssertFalse(plain.contains("> quote"))
        XCTAssertTrue(plain.contains("quote"))
        XCTAssertTrue(plain.contains("bold"))
        XCTAssertTrue(plain.contains("italic"))
        XCTAssertTrue(plain.contains("link"))
    }

    func testPlainTextTruncatesWithEllipsis() {
        let long = String(repeating: "a", count: 300)
        let plain = MessageText.plainText(from: long, maxLength: 50)
        XCTAssertEqual(plain.count, 50)
        XCTAssertTrue(plain.hasSuffix("…"))
    }

    func testMessageGroupingWindow() {
        let calendar = Calendar(identifier: .gregorian)
        let base = Date(timeIntervalSince1970: 1_700_000_000)
        let sameAuthor = Post(id: "a", createAt: 1, userId: "u1", channelId: "c1", message: "one")
        let later = Post(id: "b", createAt: 2, userId: "u1", channelId: "c1", message: "two")
        XCTAssertTrue(MessageGrouping.shouldGroup(previous: sameAuthor, current: later, calendar: calendar))
        let otherAuthor = Post(id: "c", createAt: 3, userId: "u2", channelId: "c1", message: "three")
        XCTAssertFalse(MessageGrouping.shouldGroup(previous: later, current: otherAuthor, calendar: calendar))
        let reply = Post(id: "d", createAt: 4, userId: "u1", channelId: "c1", rootId: "a", message: "reply")
        XCTAssertFalse(MessageGrouping.shouldGroup(previous: later, current: reply, calendar: calendar))
        let baseMillis = Time.milliseconds(base)
        XCTAssertFalse(MessageGrouping.isDifferentDay(baseMillis, baseMillis + 60_000, calendar: calendar))
        XCTAssertTrue(MessageGrouping.isDifferentDay(baseMillis, baseMillis + 2 * 86_400_000, calendar: calendar))
    }

    func testEmojiCatalog() {
        XCTAssertEqual(EmojiCatalog.emoji(for: "+1"), "👍")
        XCTAssertEqual(EmojiCatalog.emoji(for: "tada"), "🎉")
        XCTAssertNil(EmojiCatalog.emoji(for: "definitely-not-an-emoji"))
        XCTAssertEqual(EmojiCatalog.replacingShortcodes(in: "ship it :tada: :rocket:"), "ship it 🎉 🚀")
        XCTAssertEqual(EmojiCatalog.quickReactions.first, "+1")
        XCTAssertFalse(EmojiCatalog.quickReactions.isEmpty)
    }
}

final class FileChatCacheTests: XCTestCase {
    func testRoundTripAndClear() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("dm-cache-tests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let cache = FileChatCache(directory: directory)
        let initiallyMissing = await cache.load(key: "abc")
        XCTAssertNil(initiallyMissing)

        let state = CachedState(
            teams: [Team(id: "t1", displayName: "Acme", name: "acme")],
            selectedTeamID: "t1",
            savedAt: 42
        )
        await cache.save(state, key: "abc")
        let loadedOptional = await cache.load(key: "abc")
        let loaded = try XCTUnwrap(loadedOptional)
        XCTAssertEqual(loaded.teams.map(\.id), ["t1"])
        XCTAssertEqual(loaded.selectedTeamID, "t1")
        XCTAssertEqual(loaded.savedAt, 42)

        await cache.clear(key: "abc")
        let afterClear = await cache.load(key: "abc")
        XCTAssertNil(afterClear)
        await cache.save(state, key: "one")
        await cache.save(state, key: "two")
        await cache.clearAll()
        let oneAfterClearAll = await cache.load(key: "one")
        let twoAfterClearAll = await cache.load(key: "two")
        XCTAssertNil(oneAfterClearAll)
        XCTAssertNil(twoAfterClearAll)
    }
}


final class NotificationKeywordPolicyTests: XCTestCase {
    private func makeEvent(message: String) -> PostedEvent {
        let post = Post(id: "p1", createAt: 1, userId: "u2", channelId: "c1", message: message)
        return PostedEvent(post: post, channelId: "c1", teamId: "t1", senderName: "@bob", channelType: "O", channelName: "general", channelDisplayName: "General", mentions: [])
    }

    func testKeywordMatchesCaseInsensitively() {
        let channel = Channel(id: "c1", teamId: "t1", type: .open, displayName: "General", name: "general")
        let policy = NotificationPolicy(mode: .mentionsAndDirectMessages, isAppActive: false, selectedChannelID: nil, currentUserID: "u1", currentUsername: "alice", mutedChannelIDs: [], isDoNotDisturb: false, keywords: ["Deploy", "outage"])
        XCTAssertEqual(policy.decision(for: makeEvent(message: "We need to DEPLOY now"), channel: channel), .notify(.keyword("Deploy")))
        XCTAssertEqual(policy.decision(for: makeEvent(message: "Just chatting"), channel: channel), .suppress(.notMentioned))
    }

    func testKeywordStillSuppressedInDoNotDisturb() {
        let channel = Channel(id: "c1", teamId: "t1", type: .open, displayName: "General", name: "general")
        let policy = NotificationPolicy(mode: .mentionsAndDirectMessages, isAppActive: false, selectedChannelID: nil, currentUserID: "u1", currentUsername: "alice", mutedChannelIDs: [], isDoNotDisturb: true, keywords: ["deploy"])
        XCTAssertEqual(policy.decision(for: makeEvent(message: "deploy time"), channel: channel), .suppress(.doNotDisturb))
    }
}


final class UpdateCheckTests: XCTestCase {
    func testSemanticVersionComparison() {
        XCTAssertTrue(SemanticVersion.isNewer("v0.6.0", than: "0.5.0"))
        XCTAssertTrue(SemanticVersion.isNewer("1.0.0", than: "0.9.9"))
        XCTAssertFalse(SemanticVersion.isNewer("0.5.0", than: "0.5.0"))
        XCTAssertFalse(SemanticVersion.isNewer("0.4.9", than: "0.5.0"))
    }

    func testReleaseParsingAndAssetSelection() throws {
        let json = """
        {"tag_name":"v0.6.0","name":"Dark Matter v0.6.0","body":"## Highlights\\nA better update flow.\\n\\nMore details.","html_url":"https://github.com/hamed-iam/darkmatter/releases/tag/v0.6.0","published_at":"2026-12-31T00:00:00Z","assets":[{"name":"DarkMatter-0.6.0-macOS.dmg","browser_download_url":"https://example.com/a.dmg","size":10},{"name":"DarkMatter-0.6.0-macOS.zip","browser_download_url":"https://example.com/a.zip","size":20},{"name":"DarkMatter-0.6.0-macOS.sha256","browser_download_url":"https://example.com/a.sha256","size":1}]}
        """
        let release = try UpdateChecker.release(from: Data(json.utf8))
        XCTAssertEqual(release.version, "0.6.0")
        XCTAssertEqual(release.macZipAsset?.name, "DarkMatter-0.6.0-macOS.zip")
        XCTAssertEqual(release.checksumAsset?.name, "DarkMatter-0.6.0-macOS.sha256")
        XCTAssertTrue(release.summary.contains("A better update flow."))
        XCTAssertTrue(UpdateChecker.isUpdate(release, newerThan: "0.5.0"))
        XCTAssertFalse(UpdateChecker.isUpdate(release, newerThan: "0.6.0"))
    }
}


final class InstallationChannelTests: XCTestCase {
    func testStandaloneWhenNoCaskroomMetadata() {
        XCTAssertEqual(
            InstallationChannelDetector.detect(bundlePath: "/Applications/Dark Matter.app", caskroomDirectories: ["/nonexistent/dm-caskroom"]),
            .standalone
        )
    }

    func testHomebrewWhenResolvedPathContainsCaskroom() {
        XCTAssertEqual(
            InstallationChannelDetector.detect(
                bundlePath: "/Applications/Dark Matter.app",
                resolvedBundlePath: "/opt/homebrew/Caskroom/dark-matter/0.7.0/Dark Matter.app",
                caskroomDirectories: []
            ),
            .homebrew
        )
    }

    func testHomebrewWhenCaskroomDirectoryExists() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("dm-caskroom-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        XCTAssertEqual(
            InstallationChannelDetector.detect(bundlePath: "/Applications/Dark Matter.app", caskroomDirectories: [directory.path]),
            .homebrew
        )
    }
}
