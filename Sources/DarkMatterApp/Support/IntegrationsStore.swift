import Foundation
import SwiftUI

enum IntegrationAuthStyle {
    case bearer
    case gitlabPrivateToken
    case jiraBasic
    case none

    func apply(to request: inout URLRequest, account: String?, credential: String?) {
        switch self {
        case .bearer:
            if let credential, !credential.isEmpty {
                request.setValue("Bearer \(credential)", forHTTPHeaderField: "Authorization")
            }
        case .gitlabPrivateToken:
            if let credential, !credential.isEmpty {
                request.setValue(credential, forHTTPHeaderField: "PRIVATE-TOKEN")
            }
        case .jiraBasic:
            let user = account?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let secret = credential ?? ""
            if !user.isEmpty, !secret.isEmpty {
                let encoded = Data("\(user):\(secret)".utf8).base64EncodedString()
                request.setValue("Basic \(encoded)", forHTTPHeaderField: "Authorization")
            }
        case .none:
            break
        }
    }
}

enum IntegrationScope: String, Codable {
    case client
    case mattermostServer

    var label: String {
        switch self {
        case .client: return "Client connection"
        case .mattermostServer: return "Mattermost server"
        }
    }
}

struct IntegrationDefinition: Identifiable, Equatable {
    let id: String
    let name: String
    let tagline: String
    let symbolName: String
    let defaultBaseURL: String
    let testPath: String
    let authStyle: IntegrationAuthStyle
    let scope: IntegrationScope
    let requiresCredential: Bool
    let credentialLabel: String
    let accountLabel: String?
    let accountPlaceholder: String?
    let docsURL: URL?
}

enum IntegrationCatalog {
    static let all: [IntegrationDefinition] = [
        IntegrationDefinition(
            id: "github",
            name: "GitHub",
            tagline: "Connect this Mac directly to GitHub with a personal access token.",
            symbolName: "chevron.left.forwardslash.chevron.right",
            defaultBaseURL: "https://api.github.com",
            testPath: "/user",
                authStyle: .bearer,
            scope: .client,
            requiresCredential: true,
            credentialLabel: "Personal access token",
            accountLabel: nil,
            accountPlaceholder: nil,
            docsURL: URL(string: "https://docs.github.com/en/authentication")
        ),
        IntegrationDefinition(
            id: "gitlab",
            name: "GitLab",
            tagline: "Connect to GitLab.com or a self-hosted GitLab instance.",
            symbolName: "arrow.triangle.branch",
            defaultBaseURL: "https://gitlab.com/api/v4",
            testPath: "/user",
                authStyle: .gitlabPrivateToken,
            scope: .client,
            requiresCredential: true,
            credentialLabel: "Personal access token",
            accountLabel: nil,
            accountPlaceholder: nil,
            docsURL: URL(string: "https://docs.gitlab.com/ee/user/profile/personal_access_tokens.html")
        ),
        IntegrationDefinition(
            id: "jira",
            name: "Jira",
            tagline: "Connect to Jira Cloud or Server with an email and API token.",
            symbolName: "checklist",
            defaultBaseURL: "https://your-domain.atlassian.net",
            testPath: "/rest/api/2/myself",
                authStyle: .jiraBasic,
            scope: .client,
            requiresCredential: true,
            credentialLabel: "API token",
            accountLabel: "Account email",
            accountPlaceholder: "you@company.com",
            docsURL: URL(string: "https://support.atlassian.com/atlassian-account/docs/manage-api-tokens-for-your-atlassian-account/")
        ),
        IntegrationDefinition(
            id: "custom",
            name: "Custom service",
            tagline: "Connect another REST service with a bearer token and base URL.",
            symbolName: "link",
            defaultBaseURL: "https://api.example.com",
            testPath: "",
                authStyle: .bearer,
            scope: .client,
            requiresCredential: false,
            credentialLabel: "Bearer token (optional)",
            accountLabel: nil,
            accountPlaceholder: nil,
            docsURL: nil
        ),
    ]

    static let serverManagedExamples = ["GitHub plugin", "GitLab plugin", "Jira plugin", "Mattermost Apps"]
}

struct IntegrationConfig: Codable, Equatable, Identifiable {
    var id: String
    var enabled: Bool
    var baseURL: String
    var account: String
}

struct IntegrationTestResult: Equatable {
    let success: Bool
    let message: String
}

@MainActor
final class IntegrationsStore: ObservableObject {
    @Published private(set) var configs: [String: IntegrationConfig]
    @Published private(set) var credentialRevision = 0

    private let defaults: UserDefaults
    private let keychain: KeychainCredentialStore
    private let key = "dm.integrations.v1"

    init(defaults: UserDefaults = .standard, keychain: KeychainCredentialStore = .shared) {
        self.defaults = defaults
        self.keychain = keychain
        var loaded: [String: IntegrationConfig] = [:]
        if let data = defaults.data(forKey: key),
           let decoded = try? JSONDecoder().decode([IntegrationConfig].self, from: data) {
            for config in decoded { loaded[config.id] = config }
        }
        for definition in IntegrationCatalog.all where loaded[definition.id] == nil {
            loaded[definition.id] = IntegrationConfig(
                id: definition.id,
                enabled: false,
                baseURL: definition.defaultBaseURL,
                account: ""
            )
        }
        configs = loaded
    }

    func config(for id: String) -> IntegrationConfig {
        configs[id] ?? IntegrationConfig(id: id, enabled: false, baseURL: "", account: "")
    }

    func update(_ config: IntegrationConfig) {
        configs[config.id] = config
        let ordered = IntegrationCatalog.all.compactMap { configs[$0.id] }
        if let data = try? JSONEncoder().encode(ordered) {
            defaults.set(data, forKey: key)
        }
    }

    private func account(for id: String) -> String { "integration.\(id).credential" }

    func hasCredential(for id: String) -> Bool {
        _ = credentialRevision
        return keychain.hasValue(account: account(for: id))
    }

    func saveCredential(_ value: String, for id: String) throws {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        try keychain.save(trimmed, account: account(for: id))
        credentialRevision += 1
    }

    func clearCredential(for id: String) throws {
        try keychain.delete(account: account(for: id))
        credentialRevision += 1
    }

    func testConnection(for definition: IntegrationDefinition) async -> IntegrationTestResult {
        let config = config(for: definition.id)
        guard let base = URL(string: config.baseURL.trimmingCharacters(in: .whitespacesAndNewlines)),
              let scheme = base.scheme?.lowercased(), scheme == "http" || scheme == "https" else {
            return IntegrationTestResult(success: false, message: "Enter a valid http(s) base URL first.")
        }
        guard var components = URLComponents(url: base, resolvingAgainstBaseURL: false) else {
            return IntegrationTestResult(success: false, message: "The base URL is not valid.")
        }
        components.path = components.path.trimmingCharacters(in: CharacterSet(charactersIn: "/")) + definition.testPath
        guard let url = components.url else {
            return IntegrationTestResult(success: false, message: "Couldn’t build a connection test URL.")
        }
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.timeoutInterval = 6
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let credential = try? keychain.load(account: account(for: definition.id))
        definition.authStyle.apply(to: &request, account: config.account, credential: credential ?? nil)
        do {
            let (_, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse else {
                return IntegrationTestResult(success: false, message: "The server returned an unexpected response.")
            }
            switch http.statusCode {
            case 200..<300:
                return IntegrationTestResult(success: true, message: "Connected (HTTP \(http.statusCode)).")
            case 401, 403:
                return IntegrationTestResult(success: false, message: "Authentication failed (HTTP \(http.statusCode)). Check the credential.")
            case 404:
                return IntegrationTestResult(success: true, message: "Server reachable (HTTP 404 on the test endpoint).")
            default:
                return IntegrationTestResult(success: false, message: "Server responded with HTTP \(http.statusCode).")
            }
        } catch {
            return IntegrationTestResult(success: false, message: "Couldn’t reach the service: \(error.localizedDescription)")
        }
    }
}
