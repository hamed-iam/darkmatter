import DarkMatterCore
import Foundation

// MARK: - Integration catalog

enum IntegrationAuthStyle: String, Codable, Sendable {
    case bearer
    case gitlabPrivateToken
    case jiraBasic
    case none

    func apply(to request: inout URLRequest, account: String, credential: String?) {
        guard let credential else { return }
        let trimmedAccount = account.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedCredential = credential.trimmingCharacters(in: .whitespacesAndNewlines)
        switch self {
        case .bearer:
            guard !trimmedCredential.isEmpty else { return }
            request.setValue("Bearer \(trimmedCredential)", forHTTPHeaderField: "Authorization")
        case .gitlabPrivateToken:
            guard !trimmedCredential.isEmpty else { return }
            request.setValue(trimmedCredential, forHTTPHeaderField: "PRIVATE-TOKEN")
        case .jiraBasic:
            guard !trimmedCredential.isEmpty, !trimmedAccount.isEmpty else { return }
            let raw = "\(trimmedAccount):\(trimmedCredential)"
            let encoded = Data(raw.utf8).base64EncodedString()
            request.setValue("Basic \(encoded)", forHTTPHeaderField: "Authorization")
        case .none:
            break
        }
    }
}

enum IntegrationScope: String, Codable, Sendable {
    case client
    case mattermostServer

    var label: String {
        switch self {
        case .client: return "Client connection"
        case .mattermostServer: return "Mattermost server"
        }
    }
}

struct IntegrationDefinition: Identifiable, Hashable, Sendable {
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
    let capabilities: [String]

    var defaultConfig: IntegrationConfig {
        IntegrationConfig(id: id, enabled: false, baseURL: defaultBaseURL, account: "")
    }
}

struct ServerManagedIntegration: Identifiable, Hashable, Sendable {
    let id: String
    let name: String
    let tagline: String
    let symbolName: String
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
            docsURL: URL(string: "https://docs.github.com/en/authentication/keeping-your-account-and-data-secure/managing-your-personal-access-tokens"),
            capabilities: ["Repositories, issues & pull requests", "Personal access token auth", "REST API connection test"]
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
            docsURL: URL(string: "https://docs.gitlab.com/ee/user/profile/personal_access_tokens.html"),
            capabilities: ["Projects & merge requests", "Self-hosted instances", "PRIVATE-TOKEN auth"]
        ),
        IntegrationDefinition(
            id: "jira",
            name: "Jira",
            tagline: "Connect to Jira Cloud with your account email and API token.",
            symbolName: "checklist",
            defaultBaseURL: "https://your-domain.atlassian.net",
            testPath: "/rest/api/2/myself",
            authStyle: .jiraBasic,
            scope: .client,
            requiresCredential: true,
            credentialLabel: "API token",
            accountLabel: "Account email",
            accountPlaceholder: "you@company.com",
            docsURL: URL(string: "https://support.atlassian.com/atlassian-account/docs/manage-api-tokens-for-your-atlassian-account/"),
            capabilities: ["Issues & projects", "Email + API token auth", "Atlassian Cloud endpoint"]
        ),
        IntegrationDefinition(
            id: "custom",
            name: "Custom service",
            tagline: "Connect any REST endpoint with optional bearer authentication.",
            symbolName: "link",
            defaultBaseURL: "https://api.example.com",
            testPath: "",
            authStyle: .bearer,
            scope: .client,
            requiresCredential: false,
            credentialLabel: "Bearer token (optional)",
            accountLabel: nil,
            accountPlaceholder: nil,
            docsURL: nil,
            capabilities: ["Any REST endpoint", "Optional bearer token", "Custom base URL"]
        )
    ]

    static let serverManagedExamples: [ServerManagedIntegration] = [
        ServerManagedIntegration(id: "github-plugin", name: "GitHub plugin", tagline: "Server-side subscriptions and GitLab/GitHub notifications managed in Mattermost.", symbolName: "chevron.left.forwardslash.chevron.right"),
        ServerManagedIntegration(id: "gitlab-plugin", name: "GitLab plugin", tagline: "Server-side issue and merge request notifications.", symbolName: "arrow.triangle.branch"),
        ServerManagedIntegration(id: "jira-plugin", name: "Jira plugin", tagline: "Server-managed Jira issue previews and subscriptions.", symbolName: "checklist"),
        ServerManagedIntegration(id: "mattermost-apps", name: "Mattermost Apps", tagline: "Apps installed and authorized by your Mattermost workspace administrator.", symbolName: "square.grid.2x2")
    ]

    static func definition(for id: String) -> IntegrationDefinition? {
        all.first { $0.id == id }
    }
}

// MARK: - Configuration model

struct IntegrationConfig: Codable, Equatable, Identifiable, Sendable {
    var id: String
    var enabled: Bool
    var baseURL: String
    var account: String

    init(id: String, enabled: Bool, baseURL: String, account: String = "") {
        self.id = id
        self.enabled = enabled
        self.baseURL = baseURL
        self.account = account
    }
}

struct IntegrationTestResult: Equatable, Sendable {
    let success: Bool
    let message: String
}

// MARK: - Store

@MainActor
final class IntegrationsStore: ObservableObject {
    @Published private(set) var configs: [String: IntegrationConfig] = [:]
    @Published private(set) var credentialRevision = 0

    private let defaults: UserDefaults
    private let keychain: KeychainCredentialStore
    private enum Keys {
        static let configs = "dm.integrations.v1"
    }

    init(defaults: UserDefaults = .standard, keychain: KeychainCredentialStore = .shared) {
        self.defaults = defaults
        self.keychain = keychain
        var loaded: [String: IntegrationConfig] = [:]
        if let data = defaults.data(forKey: Keys.configs),
           let stored = try? JSONDecoder().decode([IntegrationConfig].self, from: data) {
            for config in stored { loaded[config.id] = config }
        }
        for definition in IntegrationCatalog.all where loaded[definition.id] == nil {
            loaded[definition.id] = definition.defaultConfig
        }
        configs = loaded
        persist()
    }

    func definition(for id: String) -> IntegrationDefinition? {
        IntegrationCatalog.definition(for: id)
    }

    func config(for definition: IntegrationDefinition) -> IntegrationConfig {
        configs[definition.id] ?? definition.defaultConfig
    }

    func config(for id: String) -> IntegrationConfig? {
        configs[id]
    }

    func update(_ config: IntegrationConfig) {
        configs[config.id] = config
        persist()
    }

    private func persist() {
        let ordered = IntegrationCatalog.all.compactMap { configs[$0.id] }
        if let data = try? JSONEncoder().encode(ordered) {
            defaults.set(data, forKey: Keys.configs)
        }
    }

    private func account(for id: String) -> String {
        "integration.\(id).credential"
    }

    func hasCredential(for definition: IntegrationDefinition) -> Bool {
        _ = credentialRevision
        return keychain.hasValue(account: account(for: definition.id))
    }

    func loadCredential(for definition: IntegrationDefinition) -> String? {
        _ = credentialRevision
        return try? keychain.load(account: account(for: definition.id))
    }

    func saveCredential(_ value: String, for definition: IntegrationDefinition) throws {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        try keychain.save(trimmed, account: account(for: definition.id))
        credentialRevision += 1
    }

    func clearCredential(for definition: IntegrationDefinition) throws {
        try keychain.delete(account: account(for: definition.id))
        credentialRevision += 1
    }

    func isConnected(_ definition: IntegrationDefinition) -> Bool {
        let config = config(for: definition)
        return config.enabled && (!definition.requiresCredential || hasCredential(for: definition))
    }

    var connectedCount: Int {
        IntegrationCatalog.all.filter { isConnected($0) }.count
    }

    /// Disables the integration and removes its saved secret from Keychain.
    func disconnect(_ definition: IntegrationDefinition) {
        var config = config(for: definition)
        config.enabled = false
        configs[definition.id] = config
        try? keychain.delete(account: account(for: definition.id))
        credentialRevision += 1
        persist()
    }

    func testConnection(for definition: IntegrationDefinition) async -> IntegrationTestResult {
        let config = config(for: definition)
        let raw = config.baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard var components = URLComponents(string: raw),
              let scheme = components.scheme?.lowercased(),
              ["http", "https"].contains(scheme),
              components.host != nil else {
            return IntegrationTestResult(success: false, message: "Enter a valid http(s) base URL.")
        }
        let trimmedPath = components.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        let testPath = definition.testPath.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        let combined = [trimmedPath, testPath].filter { !$0.isEmpty }.joined(separator: "/")
        components.path = combined.isEmpty ? "" : "/" + combined
        guard let url = components.url else {
            return IntegrationTestResult(success: false, message: "Enter a valid http(s) base URL.")
        }
        if definition.requiresCredential, !hasCredential(for: definition) {
            return IntegrationTestResult(success: false, message: "Add a \(definition.credentialLabel.lowercased()) first.")
        }
        if definition.authStyle == .jiraBasic,
           config.account.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return IntegrationTestResult(success: false, message: "Enter the account email for Jira.")
        }
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.timeoutInterval = 6
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("DarkMatter/\(AppInfo.version)", forHTTPHeaderField: "User-Agent")
        definition.authStyle.apply(to: &request, account: config.account, credential: loadCredential(for: definition))
        do {
            let (_, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse else {
                return IntegrationTestResult(success: false, message: "The server returned an unexpected response.")
            }
            switch http.statusCode {
            case 200..<300: return IntegrationTestResult(success: true, message: "Connected successfully.")
            case 401, 403: return IntegrationTestResult(success: false, message: "Authentication failed. Check your credentials and permissions.")
            case 404: return IntegrationTestResult(success: false, message: "Server reachable, but the test endpoint returned 404.")
            default: return IntegrationTestResult(success: false, message: "Server responded with HTTP \(http.statusCode).")
            }
        } catch {
            return IntegrationTestResult(success: false, message: "Couldn’t reach the server. \(error.localizedDescription)")
        }
    }
}
