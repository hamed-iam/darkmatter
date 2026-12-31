import Foundation
import SwiftUI

enum AIAuthStyle {
    case bearer
    case anthropic
    case none

    func apply(to request: inout URLRequest, credential: String?) {
        switch self {
        case .bearer:
            if let credential, !credential.isEmpty {
                request.setValue("Bearer \(credential)", forHTTPHeaderField: "Authorization")
            }
        case .anthropic:
            request.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")
            if let credential, !credential.isEmpty {
                request.setValue(credential, forHTTPHeaderField: "x-api-key")
            }
        case .none:
            break
        }
    }
}

struct AIProviderDefinition: Identifiable, Equatable {
    let id: String
    let name: String
    let tagline: String
    let symbolName: String
    let defaultBaseURL: String
    let defaultModel: String
    let requiresCredential: Bool
    let credentialLabel: String
    let authStyle: AIAuthStyle
    let testPath: String
    let docsURL: URL?
}

enum AIProviderCatalog {
    static let all: [AIProviderDefinition] = [
        AIProviderDefinition(
            id: "opencode",
            name: "OpenCode",
            tagline: "Connect to a local OpenCode server for coding and workspace assistance.",
            symbolName: "chevron.left.forwardslash.chevron.right",
            defaultBaseURL: "http://127.0.0.1:4096",
            defaultModel: "",
            requiresCredential: false,
            credentialLabel: "Server password (optional)",
            authStyle: .bearer,
            testPath: "/global/health",
            docsURL: URL(string: "https://opencode.ai/docs/")
        ),
        AIProviderDefinition(
            id: "claude",
            name: "Claude",
            tagline: "Anthropic’s Claude models through the Messages API.",
            symbolName: "sparkles",
            defaultBaseURL: "https://api.anthropic.com",
            defaultModel: "claude-sonnet-4-5",
            requiresCredential: true,
            credentialLabel: "Anthropic API key",
            authStyle: .anthropic,
            testPath: "/v1/models",
            docsURL: URL(string: "https://docs.anthropic.com/")
        ),
        AIProviderDefinition(
            id: "openai",
            name: "OpenAI",
            tagline: "ChatGPT and OpenAI models through the API.",
            symbolName: "brain.head.profile",
            defaultBaseURL: "https://api.openai.com/v1",
            defaultModel: "gpt-4o-mini",
            requiresCredential: true,
            credentialLabel: "OpenAI API key",
            authStyle: .bearer,
            testPath: "/models",
            docsURL: URL(string: "https://platform.openai.com/docs/")
        ),
        AIProviderDefinition(
            id: "ollama",
            name: "Ollama",
            tagline: "Run open models locally on this Mac.",
            symbolName: "desktopcomputer",
            defaultBaseURL: "http://127.0.0.1:11434",
            defaultModel: "llama3.2",
            requiresCredential: false,
            credentialLabel: "Access token (optional)",
            authStyle: .none,
            testPath: "/api/tags",
            docsURL: URL(string: "https://ollama.com/")
        ),
        AIProviderDefinition(
            id: "custom",
            name: "Custom OpenAI-compatible",
            tagline: "Any endpoint that speaks the OpenAI API format.",
            symbolName: "slider.horizontal.3",
            defaultBaseURL: "http://localhost:8000/v1",
            defaultModel: "",
            requiresCredential: false,
            credentialLabel: "API key (optional)",
            authStyle: .bearer,
            testPath: "/models",
            docsURL: nil
        ),
    ]

    static func definition(for id: String) -> AIProviderDefinition? {
        all.first { $0.id == id }
    }
}

struct AIProviderConfig: Codable, Equatable, Identifiable {
    var id: String
    var enabled: Bool
    var baseURL: String
    var model: String
}

struct ConnectionTestResult: Equatable {
    let success: Bool
    let message: String
}

@MainActor
final class AISettingsStore: ObservableObject {
    @Published private(set) var configs: [String: AIProviderConfig]
    @Published var defaultProviderID: String {
        didSet { defaults.set(defaultProviderID, forKey: Keys.defaultProvider) }
    }
    @Published var allowContextSharing: Bool {
        didSet { defaults.set(allowContextSharing, forKey: Keys.contextSharing) }
    }
    @Published private(set) var credentialRevision = 0

    private let defaults: UserDefaults
    private let keychain: KeychainCredentialStore

    private enum Keys {
        static let configs = "dm.ai.providers.v1"
        static let defaultProvider = "dm.ai.defaultProvider"
        static let contextSharing = "dm.ai.contextSharing"
    }

    init(defaults: UserDefaults = .standard, keychain: KeychainCredentialStore = .shared) {
        self.defaults = defaults
        self.keychain = keychain
        var loaded: [String: AIProviderConfig] = [:]
        if let data = defaults.data(forKey: Keys.configs),
           let decoded = try? JSONDecoder().decode([AIProviderConfig].self, from: data) {
            for config in decoded { loaded[config.id] = config }
        }
        for definition in AIProviderCatalog.all where loaded[definition.id] == nil {
            loaded[definition.id] = AIProviderConfig(
                id: definition.id,
                enabled: false,
                baseURL: definition.defaultBaseURL,
                model: definition.defaultModel
            )
        }
        configs = loaded
        defaultProviderID = defaults.string(forKey: Keys.defaultProvider) ?? AIProviderCatalog.all.first?.id ?? ""
        allowContextSharing = defaults.object(forKey: Keys.contextSharing) as? Bool ?? true
    }

    func config(for id: String) -> AIProviderConfig {
        configs[id] ?? AIProviderConfig(id: id, enabled: false, baseURL: "", model: "")
    }

    func update(_ config: AIProviderConfig) {
        configs[config.id] = config
        persist()
    }

    private func persist() {
        let ordered = AIProviderCatalog.all.compactMap { configs[$0.id] }
        if let data = try? JSONEncoder().encode(ordered) {
            defaults.set(data, forKey: Keys.configs)
        }
    }

    private func account(for id: String) -> String { "ai.\(id).credential" }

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

    func testConnection(for definition: AIProviderDefinition) async -> ConnectionTestResult {
        let config = config(for: definition.id)
        guard let base = URL(string: config.baseURL.trimmingCharacters(in: .whitespacesAndNewlines)),
              let scheme = base.scheme?.lowercased(), scheme == "http" || scheme == "https" else {
            return ConnectionTestResult(success: false, message: "Enter a valid http(s) base URL first.")
        }
        guard var components = URLComponents(url: base, resolvingAgainstBaseURL: false) else {
            return ConnectionTestResult(success: false, message: "The base URL is not valid.")
        }
        components.path = components.path.trimmingCharacters(in: CharacterSet(charactersIn: "/")) + definition.testPath
        guard let url = components.url else {
            return ConnectionTestResult(success: false, message: "Couldn’t build a connection test URL.")
        }
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.timeoutInterval = 6
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let credential = try? keychain.load(account: account(for: definition.id))
        definition.authStyle.apply(to: &request, credential: credential ?? nil)
        do {
            let (_, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse else {
                return ConnectionTestResult(success: false, message: "The server returned an unexpected response.")
            }
            switch http.statusCode {
            case 200..<300:
                return ConnectionTestResult(success: true, message: "Connected (HTTP \(http.statusCode)).")
            case 401, 403:
                return ConnectionTestResult(success: false, message: "Authentication failed (HTTP \(http.statusCode)). Check the credential.")
            case 404:
                return ConnectionTestResult(success: true, message: "Server reachable (HTTP 404 on the test endpoint).")
            default:
                return ConnectionTestResult(success: false, message: "Server responded with HTTP \(http.statusCode).")
            }
        } catch {
            return ConnectionTestResult(success: false, message: "Couldn’t reach the provider: \(error.localizedDescription)")
        }
    }
}
