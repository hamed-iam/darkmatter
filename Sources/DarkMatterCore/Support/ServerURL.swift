import Foundation

public enum ServerURL {
    /// Normalizes user-entered server addresses and derives the REST and WebSocket roots.
    ///
    /// - Adds `https://` when no scheme is given (plain `http://` for loopback hosts).
    /// - Strips trailing slashes, query strings and fragments.
    /// - Accepts a pasted `/api/v4` suffix and removes it.
    public static func normalize(_ input: String) -> URL? {
        var raw = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !raw.isEmpty else { return nil }

        if !raw.contains("://") {
            let lower = raw.lowercased()
            let isLoopback = lower.hasPrefix("localhost") || lower.hasPrefix("127.0.0.1") || lower.hasPrefix("[::1]") || lower.hasPrefix("0.0.0.0")
            raw = (isLoopback ? "http://" : "https://") + raw
        }

        guard var components = URLComponents(string: raw),
              let scheme = components.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              let host = components.host, !host.isEmpty
        else { return nil }

        components.scheme = scheme
        components.host = host.lowercased()
        components.query = nil
        components.fragment = nil
        components.user = nil
        components.password = nil

        var path = components.path
        while path.hasSuffix("/") { path.removeLast() }
        if path.hasSuffix("/api/v4") {
            path.removeLast("/api/v4".count)
            while path.hasSuffix("/") { path.removeLast() }
        }
        components.path = path
        return components.url
    }

    public static func apiBaseURL(for serverURL: URL) -> URL {
        serverURL.appendingPathComponent("api").appendingPathComponent("v4")
    }

    public static func webSocketURL(for serverURL: URL) -> URL? {
        guard var components = URLComponents(url: serverURL, resolvingAgainstBaseURL: false) else { return nil }
        components.scheme = components.scheme == "http" ? "ws" : "wss"
        let basePath = components.path.hasSuffix("/") ? String(components.path.dropLast()) : components.path
        components.path = basePath + "/api/v4/websocket"
        return components.url
    }

    public static func webSocketURL(apiBaseURL: URL) -> URL? {
        guard var components = URLComponents(url: apiBaseURL, resolvingAgainstBaseURL: false) else { return nil }
        components.scheme = components.scheme == "http" ? "ws" : "wss"
        components.path = components.path + "/websocket"
        return components.url
    }

    /// A stable, filesystem-safe key for a server + user pair (used for cache files).
    public static func cacheKey(serverURL: URL, userID: String) -> String {
        "\(FNV1a.hash(serverURL.absoluteString))-\(FNV1a.hash(userID))"
    }
}

enum FNV1a {
    static func hash(_ string: String) -> String {
        var hash: UInt64 = 0xcbf29ce484222325
        for byte in string.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* 0x100000001b3
        }
        return String(hash, radix: 16)
    }
}

public struct AuthSession: Codable, Hashable, Sendable {
    public var serverURL: URL
    public var token: String
    public var user: User

    public init(serverURL: URL, token: String, user: User) {
        self.serverURL = serverURL
        self.token = token
        self.user = user
    }
}

public enum Time {
    @inline(__always)
    public static func date(milliseconds: Int64) -> Date {
        Date(timeIntervalSince1970: TimeInterval(milliseconds) / 1000)
    }

    @inline(__always)
    public static func milliseconds(_ date: Date) -> Int64 {
        Int64((date.timeIntervalSince1970 * 1000).rounded())
    }
}
