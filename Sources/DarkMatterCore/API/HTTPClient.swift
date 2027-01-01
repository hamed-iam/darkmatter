import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

public struct HTTPResponse: Sendable {
    public var statusCode: Int
    public var headers: [String: String]
    public var body: Data

    public init(statusCode: Int, headers: [String: String] = [:], body: Data = Data()) {
        self.statusCode = statusCode
        self.headers = headers
        self.body = body
    }

    public func header(_ name: String) -> String? {
        if let exact = headers[name] { return exact }
        let lowered = name.lowercased()
        return headers.first { $0.key.lowercased() == lowered }?.value
    }
}

public protocol HTTPTransport: Sendable {
    func send(_ request: URLRequest) async throws -> HTTPResponse
}

public struct URLSessionTransport: HTTPTransport {
    private let session: URLSession

    public init(session: URLSession? = nil) {
        if let session {
            self.session = session
        } else {
            let configuration = URLSessionConfiguration.ephemeral
            configuration.timeoutIntervalForRequest = 30
            configuration.timeoutIntervalForResource = 120
            configuration.httpShouldSetCookies = false
            configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
            configuration.httpMaximumConnectionsPerHost = 6
            self.session = URLSession(configuration: configuration)
        }
    }

    public func send(_ request: URLRequest) async throws -> HTTPResponse {
        do {
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse else {
                throw MattermostError.invalidResponse
            }
            var headers: [String: String] = [:]
            for (key, value) in http.allHeaderFields {
                if let key = key as? String, let value = value as? String {
                    headers[key] = value
                }
            }
            return HTTPResponse(statusCode: http.statusCode, headers: headers, body: data)
        } catch let error as MattermostError {
            throw error
        } catch let error as URLError where error.code == .cancelled {
            throw CancellationError()
        } catch {
            throw MattermostError.network(error.localizedDescription)
        }
    }
}

public enum MattermostError: Error, LocalizedError, Sendable, Equatable {
    case invalidURL(String)
    case network(String)
    case http(status: Int, message: String, id: String?)
    case unauthorized
    case mfaRequired
    case decoding(String)
    case notAuthenticated
    case invalidResponse

    public var errorDescription: String? {
        switch self {
        case .invalidURL(let value):
            return "“\(value)” is not a valid server address."
        case .network(let message):
            return "Can't reach the server. \(message)"
        case .http(let status, let message, _):
            if status == 401 {
                return message.isEmpty ? "Your session has expired. Please sign in again." : message
            }
            if status == 403 { return message.isEmpty ? "You don't have permission to do that." : message }
            if status == 429 { return "The server is rate limiting requests. Try again in a moment." }
            return message.isEmpty ? "The server returned an error (\(status))." : message
        case .unauthorized:
            return "Your session has expired. Please sign in again."
        case .mfaRequired:
            return "This account requires a multi-factor authentication code."
        case .decoding(let message):
            return "The server sent an unexpected response. \(message)"
        case .notAuthenticated:
            return "You need to sign in first."
        case .invalidResponse:
            return "The server returned an unexpected response."
        }
    }

    /// Whether the error means the stored token is no longer valid.
    public var isAuthenticationFailure: Bool {
        switch self {
        case .unauthorized: return true
        case .http(let status, _, let id):
            return status == 401 || id == "api.context.session_expired.app_error"
        default: return false
        }
    }
}

struct MattermostErrorBody: Decodable {
    var id: String?
    var message: String?
    var detailed_error: String?
    var request_id: String?
    var status_code: Int?
}
