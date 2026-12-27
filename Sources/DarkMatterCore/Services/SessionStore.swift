import Foundation

/// Persistence for the signed-in session. The macOS app stores this in the Keychain;
/// tests and the CLI can use `InMemorySessionStore`.
public protocol SessionStore: Sendable {
    func load() async -> AuthSession?
    func save(_ session: AuthSession) async
    func clear() async
}

public actor InMemorySessionStore: SessionStore {
    private var session: AuthSession?

    public init(session: AuthSession? = nil) {
        self.session = session
    }

    public func load() async -> AuthSession? { session }
    public func save(_ session: AuthSession) async { self.session = session }
    public func clear() async { session = nil }
}

/// JSON-file session store in Application Support with owner-only file permissions.
/// Used by the CLI and as a fallback on platforms without a Keychain.
public actor FileSessionStore: SessionStore {
    private let fileURL: URL
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder

    public init(fileURL: URL? = nil) {
        if let fileURL {
            self.fileURL = fileURL
        } else {
            let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? URL(fileURLWithPath: NSTemporaryDirectory())
            self.fileURL = base.appendingPathComponent("DarkMatter", isDirectory: true).appendingPathComponent("session.json")
        }
        encoder = JSONEncoder()
        decoder = JSONDecoder()
    }

    public func load() async -> AuthSession? {
        guard let data = try? Data(contentsOf: fileURL) else { return nil }
        return try? decoder.decode(AuthSession.self, from: data)
    }

    public func save(_ session: AuthSession) async {
        do {
            let directory = fileURL.deletingLastPathComponent()
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let data = try encoder.encode(session)
            try data.write(to: fileURL, options: [.atomic])
            try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: fileURL.path)
        } catch {
            // Persistence failures must never block the app; the user can sign in again.
        }
    }

    public func clear() async {
        try? FileManager.default.removeItem(at: fileURL)
    }
}
