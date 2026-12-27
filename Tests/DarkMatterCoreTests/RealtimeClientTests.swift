import XCTest
@testable import DarkMatterCore

private actor UpdateCollector {
    private(set) var updates: [RealtimeUpdate] = []

    func append(_ update: RealtimeUpdate) { updates.append(update) }
    func snapshot() -> [RealtimeUpdate] { updates }
}

final class RealtimeClientTests: XCTestCase {
    private func waitUntil(timeout: TimeInterval = 3, _ condition: @escaping () async -> Bool) async -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if await condition() { return true }
            try? await Task.sleep(for: .milliseconds(5))
        }
        return await condition()
    }

    private func makeClient(factory: FakeSocketFactory, token: String = "tok") -> MattermostRealtimeClient {
        MattermostRealtimeClient(
            serverURL: URL(string: "https://chat.example.test")!,
            token: token,
            socketFactory: factory,
            policy: ReconnectPolicy(initialDelay: 0.01, multiplier: 1, maxDelay: 0.02, jitterFraction: 0),
            sleep: { _ in try await Task.sleep(for: .milliseconds(5)) }
        )
    }

    private static func quoted(_ text: String) -> String {
        let data = try! JSONSerialization.data(withJSONObject: [text], options: [])
        let array = String(decoding: data, as: UTF8.self)
        return String(array.dropFirst().dropLast())
    }

    private static func autoHello(_ socket: FakeSocket) {
        socket.onSend = { sock, text in
            if text.contains("authentication_challenge") {
                sock.push(#"{"event":"hello","data":{"server_version":"11.7.18"}}"#)
            }
        }
    }

    private func startCollector(_ client: MattermostRealtimeClient) -> (UpdateCollector, Task<Void, Never>) {
        let collector = UpdateCollector()
        let task = Task {
            for await update in client.updates {
                await collector.append(update)
            }
        }
        return (collector, task)
    }

    func testConnectsAuthenticatesAndReconnects() async throws {
        let factory = FakeSocketFactory()
        let created = LockedCounter()
        factory.onSocket = { socket in
            Self.autoHello(socket)
            created.increment()
        }
        let client = makeClient(factory: factory)
        let (collector, collectorTask) = startCollector(client)
        defer { collectorTask.cancel() }

        await client.start()
        let connected = await waitUntil {
            let updates = await collector.snapshot()
            return updates.contains { if case .event(.hello) = $0 { return true }; return false }
        }
        XCTAssertTrue(connected)

        let socketsAfterConnect = factory.sockets()
        XCTAssertEqual(socketsAfterConnect.count, 1)
        let firstSocket = try XCTUnwrap(socketsAfterConnect.first)
        XCTAssertEqual(firstSocket.sent.count, 1)
        let challenge = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(firstSocket.sent[0].utf8)) as? [String: Any])
        XCTAssertEqual(challenge["action"] as? String, "authentication_challenge")
        XCTAssertEqual((challenge["data"] as? [String: Any])?["token"] as? String, "tok")
        let stateAfterConnect = await client.state()
        XCTAssertEqual(stateAfterConnect, .connected)

        // Typing actions are sent as user_typing envelopes while connected.
        await client.sendTyping(channelId: "c1", parentId: "p1")
        let typed = await waitUntil { firstSocket.sent.contains { $0.contains("user_typing") } }
        XCTAssertTrue(typed)

        // Dropping the socket triggers a reconnect; the second hello emits `.reconnected`.
        firstSocket.close()
        let reconnected = await waitUntil {
            let updates = await collector.snapshot()
            return updates.contains { if case .reconnected = $0 { return true }; return false } && factory.sockets().count >= 2
        }
        XCTAssertTrue(reconnected)

        let updates = await collector.snapshot()
        let connectedIndex = updates.firstIndex { if case .state(.connected) = $0 { return true }; return false }
        let reconnectedIndex = updates.firstIndex { if case .reconnected = $0 { return true }; return false }
        XCTAssertNotNil(connectedIndex)
        XCTAssertNotNil(reconnectedIndex)
        XCTAssertLessThan(try XCTUnwrap(connectedIndex), try XCTUnwrap(reconnectedIndex))
        XCTAssertTrue(updates.contains { if case .state(.reconnecting) = $0 { return true }; return false })
        let stateAfterReconnect = await client.state()
        XCTAssertEqual(stateAfterReconnect, .connected)

        await client.stop()
        let stopped = await waitUntil {
            let updates = await collector.snapshot()
            return updates.contains { if case .state(.disconnected) = $0 { return true }; return false }
        }
        XCTAssertTrue(stopped)
        let secondHello = try XCTUnwrap(factory.sockets().last)
        XCTAssertGreaterThanOrEqual(secondHello.sent.count, 1)
    }

    func testFailedConnectionRetriesWithBackoff() async throws {
        let factory = FakeSocketFactory()
        let attempt = LockedCounter()
        factory.onSocket = { socket in
            let current = attempt.increment()
            socket.onSend = { sock, text in
                if text.contains("authentication_challenge") {
                    if current == 1 {
                        // First connection drops before the server sends hello.
                        sock.close()
                    } else {
                        sock.push(#"{"event":"hello"}"#)
                        let post = Post(id: "p1", createAt: 1_000, userId: "u2", channelId: "c1", message: "yo")
                        let postJSON = String(decoding: (try? JSONEncoder().encode(post)) ?? Data(), as: UTF8.self)
                        let escaped = Self.quoted(postJSON)
                        sock.push("{\"event\":\"posted\",\"data\":{\"post\":\(escaped),\"mentions\":\"[\\\"u1\\\"]\"},\"broadcast\":{\"channel_id\":\"c1\",\"team_id\":\"t1\"}}")
                    }
                }
            }
        }
        let client = makeClient(factory: factory)
        let (collector, collectorTask) = startCollector(client)
        defer { collectorTask.cancel() }

        await client.start()
        let gotPost = await waitUntil {
            let updates = await collector.snapshot()
            return updates.contains { update in
                if case .event(.posted(let posted)) = update { return posted.post.id == "p1" && posted.mentions == ["u1"] }
                return false
            }
        }
        XCTAssertTrue(gotPost)
        let updates = await collector.snapshot()
        XCTAssertTrue(updates.contains { if case .state(.reconnecting(let attempt)) = $0 { return attempt == 1 }; return false })
        XCTAssertGreaterThanOrEqual(factory.sockets().count, 2)
        await client.stop()
    }

    func testStopFinishesStream() async throws {
        let factory = FakeSocketFactory()
        let client = makeClient(factory: factory)
        let finished = expectation(description: "stream finished")
        let task = Task {
            for await _ in client.updates {}
            finished.fulfill()
        }
        await client.start()
        await client.stop()
        await fulfillment(of: [finished], timeout: 2)
        task.cancel()
        let finalState = await client.state()
        XCTAssertEqual(finalState, .disconnected)
    }
}

private final class LockedCounter: @unchecked Sendable {
    private let lock = NSLock()
    private var value = 0

    @discardableResult
    func increment() -> Int {
        lock.lock()
        defer { lock.unlock() }
        value += 1
        return value
    }

    var current: Int {
        lock.lock()
        defer { lock.unlock() }
        return value
    }
}
