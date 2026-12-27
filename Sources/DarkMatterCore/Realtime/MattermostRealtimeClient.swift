import Foundation

public struct ReconnectPolicy: Sendable, Equatable {
    public var initialDelay: TimeInterval
    public var multiplier: Double
    public var maxDelay: TimeInterval
    public var jitterFraction: Double

    public init(initialDelay: TimeInterval = 1, multiplier: Double = 2, maxDelay: TimeInterval = 30, jitterFraction: Double = 0.2) {
        self.initialDelay = initialDelay
        self.multiplier = multiplier
        self.maxDelay = maxDelay
        self.jitterFraction = jitterFraction
    }

    public static let `default` = ReconnectPolicy()

    public func delay(forAttempt attempt: Int) -> Duration {
        let exponent = Double(max(0, attempt - 1))
        let base = min(maxDelay, initialDelay * pow(multiplier, exponent))
        let jitter = base * jitterFraction * Double.random(in: -1...1)
        let seconds = max(0.05, base + jitter)
        return .milliseconds(Int64(seconds * 1000))
    }
}

/// Maintains an authenticated Mattermost WebSocket connection with automatic exponential-backoff reconnects.
public actor MattermostRealtimeClient {
    public nonisolated let serverURL: URL
    public nonisolated let updates: AsyncStream<RealtimeUpdate>

    private let continuation: AsyncStream<RealtimeUpdate>.Continuation
    private let socketFactory: any RealtimeSocketFactory
    private let policy: ReconnectPolicy
    private let sleep: @Sendable (Duration) async throws -> Void
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    private var token: String
    private var runner: Task<Void, Never>?
    private var socket: (any RealtimeSocket)?
    private var pingTask: Task<Void, Never>?
    private var seq = 0
    private var currentState: RealtimeConnectionState = .disconnected

    public init(
        serverURL: URL,
        token: String,
        socketFactory: any RealtimeSocketFactory = URLSessionRealtimeSocketFactory(),
        policy: ReconnectPolicy = .default,
        sleep: @escaping @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) }
    ) {
        self.serverURL = serverURL
        self.token = token
        self.socketFactory = socketFactory
        self.policy = policy
        self.sleep = sleep
        let pair = AsyncStream.makeStream(of: RealtimeUpdate.self, bufferingPolicy: .bufferingNewest(2000))
        self.updates = pair.stream
        self.continuation = pair.continuation
    }

    public func state() -> RealtimeConnectionState { currentState }

    public func updateToken(_ newToken: String) {
        token = newToken
    }

    /// Begins connecting. Calling more than once while running has no effect.
    public func start() {
        guard runner == nil else { return }
        runner = Task { [weak self] in
            await self?.runLoop()
        }
    }

    public func stop() {
        runner?.cancel()
        runner = nil
        pingTask?.cancel()
        pingTask = nil
        socket?.cancel()
        socket = nil
        if currentState != .disconnected {
            setState(.disconnected)
        }
    }

    /// Sends a `user_typing` action when connected. Fire-and-forget; safe to call often.
    public func sendTyping(channelId: String, parentId: String = "") {
        guard currentState == .connected, let socket else { return }
        seq += 1
        let payload: [String: Any] = [
            "action": "user_typing",
            "seq": seq,
            "data": ["channel_id": channelId, "parent_id": parentId],
        ]
        guard let data = try? JSONSerialization.data(withJSONObject: payload),
              let text = String(data: data, encoding: .utf8) else { return }
        Task { try? await socket.send(text: text) }
    }

    // MARK: - Internals

    private func setState(_ newState: RealtimeConnectionState) {
        guard currentState != newState else { return }
        currentState = newState
        continuation.yield(.state(newState))
    }

    private func runLoop() async {
        var attempt = 0
        var hasConnectedBefore = false

        while !Task.isCancelled {
            if !hasConnectedBefore {
                setState(attempt == 0 ? .connecting : .reconnecting(attempt: attempt))
            } else {
                setState(.reconnecting(attempt: max(1, attempt)))
            }

            let receivedHello = await connectOnce(isReconnect: hasConnectedBefore)

            if Task.isCancelled { break }

            if receivedHello {
                hasConnectedBefore = true
                attempt = 0
            } else {
                attempt += 1
            }

            guard !Task.isCancelled else { break }
            let delayAttempt = max(1, attempt)
            setState(.reconnecting(attempt: delayAttempt))
            do {
                try await sleep(policy.delay(forAttempt: delayAttempt))
            } catch {
                break
            }
        }
        cleanup()
    }

    private func connectOnce(isReconnect: Bool) async -> Bool {
        guard let url = ServerURL.webSocketURL(for: serverURL) else {
            return false
        }

        let sock = socketFactory.makeSocket(url: url)
        socket = sock
        sock.resume()

        var receivedHello = false
        var announced = false
        do {
            seq += 1
            let challenge: [String: Any] = [
                "seq": seq,
                "action": "authentication_challenge",
                "data": ["token": token],
            ]
            let data = try JSONSerialization.data(withJSONObject: challenge)
            try await sock.send(text: String(decoding: data, as: UTF8.self))

            while !Task.isCancelled {
                let text = try await sock.receive()
                guard let raw = text.data(using: .utf8) else { continue }
                guard let envelope = try? decoder.decode(WebSocketEnvelope.self, from: raw) else { continue }

                if envelope.event == "hello" {
                    receivedHello = true
                    if isReconnect && !announced {
                        continuation.yield(.reconnected)
                    }
                    announced = true
                    setState(.connected)
                    startPinging(sock)
                }

                if let event = RealtimeEventParser.parse(raw) {
                    continuation.yield(.event(event))
                }
            }
        } catch {
            // Connection closed or failed; the loop decides whether to retry.
            if ProcessInfo.processInfo.environment["DM_DEBUG_REALTIME"] == "1" {
                let line = "[darkmatter] realtime socket error (\(url.absoluteString)): \(error)\n"
                FileHandle.standardError.write(Data(line.utf8))
            }
        }

        pingTask?.cancel()
        pingTask = nil
        sock.cancel()
        if socket === sock { socket = nil }
        return receivedHello
    }

    private func startPinging(_ sock: any RealtimeSocket) {
        pingTask?.cancel()
        pingTask = Task {
            while !Task.isCancelled {
                do {
                    try await Task.sleep(for: .seconds(25))
                    try await sock.ping()
                } catch is CancellationError {
                    break
                } catch {
                    // A failed ping means the socket is dead; cancel it so receive() fails and we reconnect.
                    sock.cancel()
                    break
                }
            }
        }
    }

    private func cleanup() {
        pingTask?.cancel()
        pingTask = nil
        socket?.cancel()
        socket = nil
        runner = nil
        setState(.disconnected)
        continuation.finish()
    }
}
