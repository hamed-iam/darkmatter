import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Async client for the Mattermost REST API v4.
///
/// A single actor owns the bearer token so login/logout and concurrent requests are serialized safely.
public actor MattermostClient {
    public nonisolated let serverURL: URL
    public nonisolated let apiBaseURL: URL
    private let transport: any HTTPTransport
    private var token: String?
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    public init(serverURL: URL, token: String? = nil, transport: any HTTPTransport = URLSessionTransport()) {
        self.serverURL = serverURL
        self.apiBaseURL = ServerURL.apiBaseURL(for: serverURL)
        self.token = token
        self.transport = transport
    }

    public func currentToken() -> String? { token }

    public func setToken(_ newToken: String?) { token = newToken }

    // MARK: - Authentication

    /// Signs in with email/username + password. The token from the `Token` response header is stored on success.
    @discardableResult
    public func login(loginId: String, password: String, mfaToken: String? = nil) async throws -> LoginResult {
        struct Body: Encodable {
            var login_id: String
            var password: String
            var token: String?
        }
        var payload = Body(login_id: loginId, password: password, token: nil)
        if let mfaToken, !mfaToken.trimmingCharacters(in: .whitespaces).isEmpty {
            payload.token = mfaToken.trimmingCharacters(in: .whitespaces)
        }
        let response = try await sendRaw(method: "POST", path: "users/login", body: try encoder.encode(payload), authenticated: false, acceptUnauthorized: true)
        if (200..<300).contains(response.statusCode) {
            guard let newToken = response.header("Token"), !newToken.isEmpty else {
                throw MattermostError.invalidResponse
            }
            let user: User = try decode(User.self, from: response.body)
            token = newToken
            return LoginResult(user: user, token: newToken)
        }
        throw mapError(response, loginRequest: true)
    }

    /// Signs out the current session server-side and clears the local token.
    public func logout() async throws {
        guard token != nil else { return }
        defer { token = nil }
        let response = try await sendRaw(method: "POST", path: "users/logout", body: nil, authenticated: true, acceptUnauthorized: true)
        if !(200..<300).contains(response.statusCode) && response.statusCode != 401 {
            throw mapError(response)
        }
    }

    public func getMe() async throws -> User {
        try await get("users/me")
    }

    // MARK: - Teams & channels

    public func getTeams() async throws -> [Team] {
        try await get("users/me/teams")
    }

    public func getTeam(id: String) async throws -> Team {
        try await get("teams/\(id)")
    }

    public func getChannels(teamId: String) async throws -> [Channel] {
        try await get("users/me/teams/\(teamId)/channels")
    }

    public func getChannel(id: String) async throws -> Channel {
        try await get("channels/\(id)")
    }

    public func getChannelByName(teamId: String, name: String) async throws -> Channel {
        try await get("teams/\(teamId)/channels/name/\(name)")
    }

    /// All channel memberships (with unread counts and notify props) for the current user in a team.
    public func getMyChannelMembers(teamId: String) async throws -> [ChannelMember] {
        try await get("users/me/teams/\(teamId)/channels/members")
    }

    public func getChannelMember(channelId: String, userId: String) async throws -> ChannelMember {
        try await get("channels/\(channelId)/members/\(userId)")
    }

    public func updateChannelNotifyProps(channelId: String, userId: String, props: ChannelNotifyProps) async throws -> [String: String] {
        let data = try JSONSerialization.data(withJSONObject: props.asDictionary)
        let response = try await sendRaw(method: "PUT", path: "channels/\(channelId)/members/\(userId)/notify_props", body: data)
        try validate(response)
        // Mattermost 11 responds with {"status":"OK"} rather than echoing the props; some
        // versions return the updated map. Only accept a map that actually contains notify props.
        if response.body.isEmpty { return props.asDictionary }
        if let map = try? decoder.decode([String: String].self, from: response.body),
           map["desktop"] != nil || map["push"] != nil || map["mark_unread"] != nil {
            return map
        }
        return props.asDictionary
    }

    // MARK: - Posts

    public func getPosts(channelId: String, page: Int = 0, perPage: Int = 60, since: Int64? = nil, before: String? = nil, after: String? = nil) async throws -> PostList {
        var query = [
            URLQueryItem(name: "page", value: String(page)),
            URLQueryItem(name: "per_page", value: String(perPage)),
            // Ask the server for top-level posts only, with reply counts attached to roots.
            URLQueryItem(name: "skipFetchThreads", value: "true"),
            URLQueryItem(name: "collapsedThreads", value: "true"),
        ]
        if let since { query.append(URLQueryItem(name: "since", value: String(since))) }
        if let before, !before.isEmpty { query.append(URLQueryItem(name: "before", value: before)) }
        if let after, !after.isEmpty { query.append(URLQueryItem(name: "after", value: after)) }
        return try await get("channels/\(channelId)/posts", query: query)
    }

    public func getThread(postId: String, perPage: Int = 60) async throws -> PostList {
        try await get("posts/\(postId)/thread", query: [URLQueryItem(name: "per_page", value: String(perPage))])
    }

    @discardableResult
    public func createPost(
        channelId: String,
        message: String,
        rootId: String = "",
        fileIds: [String] = [],
        pendingPostId: String = "",
        props: [String: JSONValue]? = nil,
        priority: PostPriority? = nil
    ) async throws -> Post {
        struct Metadata: Encodable {
            var priority: PostPriority?
        }
        struct Body: Encodable {
            var channel_id: String
            var message: String
            var root_id: String?
            var file_ids: [String]?
            var pending_post_id: String?
            var props: [String: JSONValue]?
            var metadata: Metadata?
        }
        let body = Body(
            channel_id: channelId,
            message: message,
            root_id: rootId.isEmpty ? nil : rootId,
            file_ids: fileIds.isEmpty ? nil : fileIds,
            pending_post_id: pendingPostId.isEmpty ? nil : pendingPostId,
            props: props,
            metadata: priority.map { Metadata(priority: $0) }
        )
        return try await sendJSON(method: "POST", path: "posts", body: body)
    }

    @discardableResult
    public func updatePost(postId: String, message: String) async throws -> Post {
        struct Body: Encodable {
            var message: String
        }
        return try await sendJSON(method: "PUT", path: "posts/\(postId)/patch", body: Body(message: message))
    }

    public func deletePost(postId: String) async throws {
        let response = try await sendRaw(method: "DELETE", path: "posts/\(postId)", body: nil)
        try validate(response)
    }

    // MARK: - Reactions

    public func addReaction(postId: String, userId: String, emojiName: String) async throws -> Reaction {
        struct Body: Encodable {
            var user_id: String
            var post_id: String
            var emoji_name: String
        }
        let body = Body(user_id: userId, post_id: postId, emoji_name: emojiName)
        // Mattermost 11 moved reaction creation to the collection route POST /reactions.
        return try await sendJSON(method: "POST", path: "reactions", body: body)
    }

    public func removeReaction(postId: String, userId: String, emojiName: String) async throws {
        let response = try await sendRaw(method: "DELETE", path: "users/\(userId)/posts/\(postId)/reactions/\(emojiName)", body: nil)
        try validate(response)
    }

    // MARK: - Users & statuses

    public func getUsers(ids: [String]) async throws -> [User] {
        guard !ids.isEmpty else { return [] }
        let response = try await sendRaw(method: "POST", path: "users/ids", body: try encoder.encode(ids))
        try validate(response)
        return try decode([User].self, from: response.body)
    }

    public func getUsersInChannel(channelId: String, page: Int = 0, perPage: Int = 200) async throws -> [User] {
        try await get("users", query: [
            URLQueryItem(name: "in_channel", value: channelId),
            URLQueryItem(name: "page", value: String(page)),
            URLQueryItem(name: "per_page", value: String(perPage)),
        ])
    }

    public func getPreferences(userId: String) async throws -> [Preference] {
        try await get("users/\(userId)/preferences")
    }

    /// Upserts the supplied preferences (Mattermost accepts a partial list).
    public func savePreferences(_ preferences: [Preference]) async throws {
        guard !preferences.isEmpty else { return }
        let response = try await sendRaw(method: "PUT", path: "users/me/preferences", body: try encoder.encode(preferences))
        try validate(response)
    }

    public func getStatuses(userIds: [String]) async throws -> [UserStatus] {
        guard !userIds.isEmpty else { return [] }
        let response = try await sendRaw(method: "POST", path: "users/status/ids", body: try encoder.encode(userIds))
        try validate(response)
        return try decode([UserStatus].self, from: response.body)
    }

    public func updateStatus(userId: String, status: PresenceStatus, dndEndTime: Int64? = nil) async throws -> UserStatus {
        struct Body: Encodable {
            var user_id: String
            var status: String
            var dnd_end_time: Int64?
        }
        let body = Body(user_id: userId, status: status.rawValue, dnd_end_time: dndEndTime)
        return try await sendJSON(method: "PUT", path: "users/\(userId)/status", body: body)
    }

    // MARK: - Read state

    /// Marks one or more channels as read up to the current point for the user.
    /// Mattermost 11 uses `POST /channels/members/me/mark_read` with an array of channel IDs.
    public func markChannelsRead(_ channelIds: [String]) async throws {
        guard !channelIds.isEmpty else { return }
        let response = try await sendRaw(method: "POST", path: "channels/members/me/mark_read", body: try encoder.encode(channelIds), acceptUnauthorized: true)
        // Treat older servers' 404/405 as non-fatal so the UI can still clear locally.
        if !(200..<300).contains(response.statusCode) && response.statusCode != 404 && response.statusCode != 405 {
            throw mapError(response)
        }
    }

    public func markChannelRead(_ channelId: String) async throws {
        try await markChannelsRead([channelId])
    }

    /// Records that the user is viewing a channel. Mattermost 11 replaced the old
    /// `POST /channels/{id}/view` route with this members/me/view endpoint.
    public func viewChannel(channelId: String, previousChannelId: String? = nil) async throws {
        struct Body: Encodable {
            var channel_id: String
            var collapsed_threads_supported: Bool
        }
        let response = try await sendRaw(method: "POST", path: "channels/members/me/view", body: try encoder.encode(Body(channel_id: channelId, collapsed_threads_supported: true)))
        try validate(response)
    }

    // MARK: - Search

    public func searchPosts(teamId: String, terms: String, isOrSearch: Bool = false) async throws -> PostList {
        struct Body: Encodable {
            var terms: String
            var is_or_search: Bool
        }
        return try await sendJSON(method: "POST", path: "teams/\(teamId)/posts/search", body: Body(terms: terms, is_or_search: isOrSearch))
    }

    // MARK: - Files & avatars

    public func uploadFiles(channelId: String, files: [(name: String, mimeType: String, data: Data)]) async throws -> FileUploadResponse {
        guard !files.isEmpty else { return FileUploadResponse() }
        let boundary = "DarkMatter-\(UUID().uuidString)"
        var body = Data()
        for file in files {
            body.append(Data("--\(boundary)\r\n".utf8))
            let safeName = file.name.replacingOccurrences(of: "\"", with: "%22")
            body.append(Data("Content-Disposition: form-data; name=\"files\"; filename=\"\(safeName)\"\r\n".utf8))
            body.append(Data("Content-Type: \(file.mimeType)\r\n\r\n".utf8))
            body.append(file.data)
            body.append(Data("\r\n".utf8))
        }
        body.append(Data("--\(boundary)--\r\n".utf8))
        var request = try makeRequest(method: "POST", path: "files", query: [URLQueryItem(name: "channel_id", value: channelId)], authenticated: true)
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        request.httpBody = body
        let response = try await transport.send(request)
        try validate(response)
        return try decode(FileUploadResponse.self, from: response.body)
    }

    public func downloadFile(fileId: String) async throws -> Data {
        let response = try await sendRaw(method: "GET", path: "files/\(fileId)", body: nil, acceptBinary: true)
        try validate(response)
        return response.body
    }

    public func getUserAvatar(userId: String) async throws -> Data {
        let response = try await sendRaw(method: "GET", path: "users/\(userId)/image", body: nil, acceptBinary: true)
        try validate(response)
        return response.body
    }

    // MARK: - Profile & sessions

    /// Partially updates the signed-in user's profile. Only keys supported by the server are applied.
    public func updateUserProfile(userId: String, fields: [String: String]) async throws -> User {
        let data = try JSONSerialization.data(withJSONObject: fields, options: [])
        let response = try await sendRaw(method: "PUT", path: "users/\(userId)/patch", body: data)
        try validate(response)
        return try decode(User.self, from: response.body)
    }

    public func uploadUserAvatar(userId: String, imageData: Data, filename: String = "avatar.png", mimeType: String = "image/png") async throws {
        let boundary = "DarkMatter-\(UUID().uuidString)"
        var body = Data()
        body.append(Data("--\(boundary)\r\n".utf8))
        let safeName = filename.replacingOccurrences(of: "\"", with: "%22")
        body.append(Data("Content-Disposition: form-data; name=\"image\"; filename=\"\(safeName)\"\r\n".utf8))
        body.append(Data("Content-Type: \(mimeType)\r\n\r\n".utf8))
        body.append(imageData)
        body.append(Data("\r\n--\(boundary)--\r\n".utf8))
        var request = try makeRequest(method: "POST", path: "users/\(userId)/image", authenticated: true)
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        request.httpBody = body
        let response = try await transport.send(request)
        try validate(response)
    }

    public func deleteUserAvatar(userId: String) async throws {
        let response = try await sendRaw(method: "DELETE", path: "users/\(userId)/image", body: nil)
        try validate(response)
    }

    public func getUserSessions(userId: String) async throws -> [UserSession] {
        try await get("users/\(userId)/sessions")
    }

    public func revokeUserSession(userId: String, sessionId: String) async throws {
        let response = try await sendRaw(method: "POST", path: "users/\(userId)/sessions/\(sessionId)/revoke", body: nil)
        try validate(response)
    }

    public func revokeAllUserSessions(userId: String) async throws {
        let response = try await sendRaw(method: "POST", path: "users/\(userId)/sessions/revoke/all", body: nil)
        try validate(response)
    }

    // MARK: - Core request machinery

    // MARK: - Team directory & direct channels

    public func getUsersInTeam(teamId: String, page: Int = 0, perPage: Int = 200) async throws -> [User] {
        try await get("users", query: [
            URLQueryItem(name: "in_team", value: teamId),
            URLQueryItem(name: "page", value: String(page)),
            URLQueryItem(name: "per_page", value: String(perPage)),
        ])
    }

    public func createDirectChannel(userIds: [String]) async throws -> Channel {
        let body = try JSONSerialization.data(withJSONObject: userIds, options: [])
        let response = try await sendRaw(method: "POST", path: "channels/direct", body: body)
        try validate(response)
        return try decode(Channel.self, from: response.body)
    }


    private func get<T: Decodable>(_ path: String, query: [URLQueryItem] = []) async throws -> T {
        let response = try await sendRaw(method: "GET", path: path, query: query, body: nil)
        try validate(response)
        return try decode(T.self, from: response.body)
    }

    private func sendJSON<Body: Encodable, T: Decodable>(method: String, path: String, body: Body) async throws -> T {
        let response = try await sendRaw(method: method, path: path, body: try encoder.encode(body))
        try validate(response)
        return try decode(T.self, from: response.body)
    }

    private func makeRequest(method: String, path: String, query: [URLQueryItem] = [], body: Data? = nil, authenticated: Bool = true, acceptBinary: Bool = false) throws -> URLRequest {
        let pathParts = path.split(separator: "/").map(String.init)
        var url = apiBaseURL
        for part in pathParts {
            url.appendPathComponent(part)
        }
        if !query.isEmpty {
            guard var components = URLComponents(url: url, resolvingAgainstBaseURL: false) else {
                throw MattermostError.invalidURL(url.absoluteString)
            }
            components.queryItems = query
            guard let composed = components.url else { throw MattermostError.invalidURL(url.absoluteString) }
            url = composed
        }
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.timeoutInterval = 30
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if acceptBinary {
            request.setValue("*/*", forHTTPHeaderField: "Accept")
        }
        request.setValue("DarkMatter/\(AppInfo.version) (\(AppInfo.platformName))", forHTTPHeaderField: "User-Agent")
        request.setValue("XMLHttpRequest", forHTTPHeaderField: "X-Requested-With")
        if authenticated {
            guard let token, !token.isEmpty else { throw MattermostError.notAuthenticated }
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        if let body {
            request.httpBody = body
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        return request
    }

    private func sendRaw(method: String, path: String, query: [URLQueryItem] = [], body: Data?, authenticated: Bool = true, acceptUnauthorized: Bool = false, acceptBinary: Bool = false) async throws -> HTTPResponse {
        let request = try makeRequest(method: method, path: path, query: query, body: body, authenticated: authenticated, acceptBinary: acceptBinary)
        let response = try await transport.send(request)
        if response.statusCode == 401 && !acceptUnauthorized {
            if isMFARequired(response) { throw MattermostError.mfaRequired }
            throw MattermostError.unauthorized
        }
        return response
    }

    private func validate(_ response: HTTPResponse) throws {
        guard (200..<300).contains(response.statusCode) else {
            throw mapError(response)
        }
    }

    private func decode<T: Decodable>(_ type: T.Type, from data: Data) throws -> T {
        do {
            return try decoder.decode(T.self, from: data)
        } catch {
            throw MattermostError.decoding(String(describing: error))
        }
    }

    private func isMFARequired(_ response: HTTPResponse) -> Bool {
        if response.header("X-Mfa-Required")?.lowercased() == "true" { return true }
        if let body = try? decoder.decode(MattermostErrorBody.self, from: response.body) {
            let combined = "\(body.id ?? "") \(body.message ?? "")".lowercased()
            return combined.contains("mfa")
        }
        return false
    }

    private func mapError(_ response: HTTPResponse, loginRequest: Bool = false) -> MattermostError {
        if response.statusCode == 401 && isMFARequired(response) { return .mfaRequired }
        let body = try? decoder.decode(MattermostErrorBody.self, from: response.body)
        let message = body?.message ?? ""
        if response.statusCode == 401 && !loginRequest {
            return .unauthorized
        }
        return .http(status: response.statusCode, message: message, id: body?.id)
    }
}

public enum AppInfo {
    public static let version = "0.6.1"
    public static let build = "1"

    public static var platformName: String {
        #if os(macOS)
        return "macOS"
        #elseif os(Linux)
        return "Linux"
        #elseif os(Windows)
        return "Windows"
        #else
        return "Unknown"
        #endif
    }
}
