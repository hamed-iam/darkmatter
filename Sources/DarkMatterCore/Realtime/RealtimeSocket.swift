import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Minimal duplex text-socket abstraction so the realtime client can be tested without a network.
public protocol RealtimeSocket: AnyObject, Sendable {
    func resume()
    func cancel()
    func send(text: String) async throws
    func receive() async throws -> String
    func ping() async throws
}

public extension RealtimeSocket {
    func ping() async throws {}
}

public protocol RealtimeSocketFactory: Sendable {
    func makeSocket(url: URL) -> any RealtimeSocket
}

public struct URLSessionRealtimeSocketFactory: RealtimeSocketFactory {
    public init() {}

    public func makeSocket(url: URL) -> any RealtimeSocket {
        URLSessionRealtimeSocket(url: url)
    }
}

/// `URLSessionWebSocketTask`-backed socket.
public final class URLSessionRealtimeSocket: RealtimeSocket, @unchecked Sendable {
    private let session: URLSession
    private let task: URLSessionWebSocketTask

    public init(url: URL) {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 60
        configuration.httpShouldSetCookies = false
        self.session = URLSession(configuration: configuration)
        var request = URLRequest(url: url)
        request.timeoutInterval = 60
        request.setValue("DarkMatter/\(AppInfo.version) (\(AppInfo.platformName))", forHTTPHeaderField: "User-Agent")
        self.task = session.webSocketTask(with: request)
    }

    public func resume() {
        task.resume()
    }

    public func cancel() {
        task.cancel(with: .goingAway, reason: nil)
        session.invalidateAndCancel()
    }

    public func send(text: String) async throws {
        try await task.send(.string(text))
    }

    public func receive() async throws -> String {
        let message = try await task.receive()
        switch message {
        case .string(let text):
            return text
        case .data(let data):
            return String(decoding: data, as: UTF8.self)
        @unknown default:
            return ""
        }
    }

    public func ping() async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            task.sendPing { error in
                if let error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume()
                }
            }
        }
    }
}
