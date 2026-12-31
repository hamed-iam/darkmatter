import DarkMatterCore
import Foundation

/// How a provider expects its API key to be attached to a request.
public enum AIAuthStyle: String, Codable, Sendable {
    case bearer
    case anthropic
    case none

    public func apply(to request: inout URLRequest, credential: String?) {
        guard let credential, !credential.isEmpty else { return }
        switch self {
        case .bearer:
            request.setValue("Bearer \(credential)", forHTTPHeaderField: "Authorization")
        case .anthropic:
            request.setValue(credential, forHTTPHeaderField: "x-api-key")
            request.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")
        case .none:
            break
        }
    }
}

/// Protocol-level description of an AI provider. The rest of the app talks to providers
/// through this definition and `AIPromptBuilder`/`AIClient`, never through provider-specific code.
public struct AIProviderDefinition: Identifiable, Hashable, Sendable {
    public let id: String
    public let name: String
    public let tagline: String
    public let symbolName: String
    public let defaultBaseURL: String
    public let defaultModel: String
    public let requiresCredential: Bool
    public let credentialLabel: String
    public let authStyle: AIAuthStyle
    public let apiKind: AIAPIKind
    public let testPath: String
    public let docsURL: URL?
    public let suggestedModels: [String]
    public let capabilities: [String]

    public init(
        id: String,
        name: String,
        tagline: String,
        symbolName: String,
        defaultBaseURL: String,
        defaultModel: String,
        requiresCredential: Bool,
        credentialLabel: String,
        authStyle: AIAuthStyle,
        apiKind: AIAPIKind,
        testPath: String,
        docsURL: URL?,
        suggestedModels: [String] = [],
        capabilities: [String] = []
    ) {
        self.id = id
        self.name = name
        self.tagline = tagline
        self.symbolName = symbolName
        self.defaultBaseURL = defaultBaseURL
        self.defaultModel = defaultModel
        self.requiresCredential = requiresCredential
        self.credentialLabel = credentialLabel
        self.authStyle = authStyle
        self.apiKind = apiKind
        self.testPath = testPath
        self.docsURL = docsURL
        self.suggestedModels = suggestedModels
        self.capabilities = capabilities
    }
}

/// Catalog of supported providers. Adding a provider is a matter of appending a definition and,
/// when needed, extending the generic API kind/request body mapper in `AIPrompting`.
public enum AIProviderCatalog {
    public static let all: [AIProviderDefinition] = [
        AIProviderDefinition(
            id: "openrouter",
            name: "OpenRouter",
            tagline: "One API key for dozens of models from OpenAI, Anthropic, Google, Meta, DeepSeek, and more.",
            symbolName: "point.3.connected.trianglepath.dotted",
            defaultBaseURL: "https://openrouter.ai/api/v1",
            defaultModel: "openai/gpt-4o-mini",
            requiresCredential: true,
            credentialLabel: "OpenRouter API key",
            authStyle: .bearer,
            apiKind: .openAI,
            testPath: "/models",
            docsURL: URL(string: "https://openrouter.ai/docs"),
            suggestedModels: [
                "openai/gpt-4o-mini",
                "anthropic/claude-3.5-sonnet",
                "google/gemini-2.0-flash-001",
                "meta-llama/llama-3.3-70b-instruct",
                "deepseek/deepseek-chat"
            ],
            capabilities: ["OpenAI-compatible API", "Multi-model routing", "Single API key"]
        ),
        AIProviderDefinition(
            id: "openai",
            name: "OpenAI",
            tagline: "ChatGPT models through the Chat Completions API.",
            symbolName: "brain.head.profile",
            defaultBaseURL: "https://api.openai.com/v1",
            defaultModel: "gpt-4o-mini",
            requiresCredential: true,
            credentialLabel: "OpenAI API key",
            authStyle: .bearer,
            apiKind: .openAI,
            testPath: "/models",
            docsURL: URL(string: "https://platform.openai.com/docs/"),
            suggestedModels: ["gpt-4o-mini", "gpt-4o", "gpt-4.1-mini", "o4-mini"],
            capabilities: ["Chat Completions API", "Model selection", "Wide model lineup"]
        ),
        AIProviderDefinition(
            id: "claude",
            name: "Claude",
            tagline: "Anthropic's Claude models through the Messages API.",
            symbolName: "sparkles",
            defaultBaseURL: "https://api.anthropic.com",
            defaultModel: "claude-sonnet-4-5",
            requiresCredential: true,
            credentialLabel: "Anthropic API key",
            authStyle: .anthropic,
            apiKind: .anthropic,
            testPath: "/v1/models",
            docsURL: URL(string: "https://docs.anthropic.com/"),
            suggestedModels: ["claude-sonnet-4-5", "claude-opus-4-1", "claude-haiku-4-5"],
            capabilities: ["Messages API", "Long context", "Anthropic auth headers"]
        ),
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
            apiKind: .openAI,
            testPath: "/global/health",
            docsURL: URL(string: "https://opencode.ai/docs/"),
            suggestedModels: [],
            capabilities: ["Local server", "Developer workflows", "Optional server password"]
        ),
        AIProviderDefinition(
            id: "ollama",
            name: "Ollama",
            tagline: "Run open models locally with Ollama on this Mac.",
            symbolName: "desktopcomputer",
            defaultBaseURL: "http://127.0.0.1:11434",
            defaultModel: "llama3.2",
            requiresCredential: false,
            credentialLabel: "Access token (optional)",
            authStyle: .none,
            apiKind: .ollama,
            testPath: "/api/tags",
            docsURL: URL(string: "https://ollama.com/"),
            suggestedModels: ["llama3.2", "qwen2.5", "mistral", "codellama"],
            capabilities: ["Runs locally", "Private by default", "No API key needed"]
        ),
        AIProviderDefinition(
            id: "custom",
            name: "Custom OpenAI-compatible",
            tagline: "Connect any OpenAI-compatible endpoint or gateway.",
            symbolName: "slider.horizontal.3",
            defaultBaseURL: "http://localhost:8000/v1",
            defaultModel: "",
            requiresCredential: false,
            credentialLabel: "API key (optional)",
            authStyle: .bearer,
            apiKind: .openAI,
            testPath: "/models",
            docsURL: nil,
            suggestedModels: [],
            capabilities: ["OpenAI-compatible API", "Custom base URL", "Self-hosted or proxy"]
        )
    ]

    public static func definition(for id: String) -> AIProviderDefinition? {
        all.first { $0.id == id }
    }
}

public struct AIProviderConfig: Codable, Equatable, Identifiable, Sendable {
    public var id: String
    public var enabled: Bool
    public var baseURL: String
    public var model: String

    public init(id: String, enabled: Bool = false, baseURL: String, model: String) {
        self.id = id
        self.enabled = enabled
        self.baseURL = baseURL
        self.model = model
    }
}

public struct ConnectionTestResult: Equatable, Sendable {
    public let success: Bool
    public let message: String

    public init(success: Bool, message: String) {
        self.success = success
        self.message = message
    }
}

@MainActor
public final class AISettingsStore: ObservableObject {
    @Published public private(set) var configs: [String: AIProviderConfig]
    @Published public var defaultProviderID: String {
        didSet { defaults.set(defaultProviderID, forKey: Keys.defaultProvider) }
    }
    @Published public var allowContextSharing: Bool {
        didSet { defaults.set(allowContextSharing, forKey: Keys.contextSharing) }
    }
    @Published public private(set) var credentialRevision = 0
    @Published public private(set) var enabledWritingActionIDs: Set<String>
    @Published public private(set) var enabledMessageActionIDs: Set<String>
    @Published public var composerAssistantEnabled: Bool {
        didSet { defaults.set(composerAssistantEnabled, forKey: Keys.composerAssistant) }
    }
    @Published public var messageActionsEnabled: Bool {
        didSet { defaults.set(messageActionsEnabled, forKey: Keys.messageActionsEnabled) }
    }

    private let defaults: UserDefaults
    private let keychain: KeychainCredentialStore

    private enum Keys {
        static let configs = "dm.ai.providers.v1"
        static let defaultProvider = "dm.ai.defaultProvider"
        static let contextSharing = "dm.ai.contextSharing"
        static let writingActions = "dm.ai.writingActions.v1"
        static let messageActions = "dm.ai.messageActions.v1"
        static let composerAssistant = "dm.ai.composerAssistant"
        static let messageActionsEnabled = "dm.ai.messageActionsEnabled"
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
        self.configs = loaded
        self.defaultProviderID = defaults.string(forKey: Keys.defaultProvider) ?? AIProviderCatalog.all[0].id
        self.allowContextSharing = defaults.object(forKey: Keys.contextSharing) as? Bool ?? true

        if let stored = defaults.array(forKey: Keys.writingActions) as? [String] {
            self.enabledWritingActionIDs = Set(stored)
        } else {
            self.enabledWritingActionIDs = Set(AIWritingAction.allCases.map(\.rawValue))
        }
        if let stored = defaults.array(forKey: Keys.messageActions) as? [String] {
            self.enabledMessageActionIDs = Set(stored)
        } else {
            self.enabledMessageActionIDs = Set(AIMessageAction.allCases.map(\.rawValue))
        }
        self.composerAssistantEnabled = defaults.object(forKey: Keys.composerAssistant) as? Bool ?? true
        self.messageActionsEnabled = defaults.object(forKey: Keys.messageActionsEnabled) as? Bool ?? true
    }

    // MARK: Configuration

    public func definition(for id: String) -> AIProviderDefinition? {
        AIProviderCatalog.definition(for: id)
    }

    public func config(for definition: AIProviderDefinition) -> AIProviderConfig {
        config(for: definition.id)
    }

    public func config(for id: String) -> AIProviderConfig {
        if let existing = configs[id] { return existing }
        guard let definition = AIProviderCatalog.definition(for: id) else {
            return AIProviderConfig(id: id, enabled: false, baseURL: "", model: "")
        }
        return AIProviderConfig(
            id: definition.id,
            enabled: false,
            baseURL: definition.defaultBaseURL,
            model: definition.defaultModel
        )
    }

    public func update(_ config: AIProviderConfig) {
        configs[config.id] = config
        persist()
    }

    private func persist() {
        let ordered = AIProviderCatalog.all.compactMap { configs[$0.id] }
        if let data = try? JSONEncoder().encode(ordered) {
            defaults.set(data, forKey: Keys.configs)
        }
    }

    // MARK: Readiness

    public func effectiveModel(for id: String) -> String {
        let configured = config(for: id).model.trimmingCharacters(in: .whitespacesAndNewlines)
        if !configured.isEmpty { return configured }
        return AIProviderCatalog.definition(for: id)?.defaultModel ?? ""
    }

    public func isProviderReady(_ definition: AIProviderDefinition) -> Bool {
        let config = config(for: definition)
        guard config.enabled else { return false }
        return !definition.requiresCredential || hasCredential(for: definition)
    }

    public func isProviderReady(id: String) -> Bool {
        guard let definition = AIProviderCatalog.definition(for: id) else { return false }
        return isProviderReady(definition)
    }

    public var readyProviders: [AIProviderDefinition] {
        AIProviderCatalog.all.filter { isProviderReady($0) }
    }

    public var hasAnyReadyProvider: Bool {
        !readyProviders.isEmpty
    }

    /// Resolves the provider for a request, preferring the requested provider, then the default,
    /// then any connected provider. Returns nil when no integration is configured.
    public func resolveProvider(preferredID: String?) -> AIProviderDefinition? {
        if let preferredID, let direct = AIProviderCatalog.definition(for: preferredID), isProviderReady(direct) {
            return direct
        }
        if let fallback = AIProviderCatalog.definition(for: defaultProviderID), isProviderReady(fallback) {
            return fallback
        }
        return readyProviders.first
    }

    // MARK: Credentials

    private func account(for id: String) -> String { "ai.\(id).credential" }

    public func hasCredential(for definition: AIProviderDefinition) -> Bool {
        _ = credentialRevision
        return keychain.hasValue(account: account(for: definition.id))
    }

    public func hasCredential(for id: String) -> Bool {
        _ = credentialRevision
        return keychain.hasValue(account: account(for: id))
    }

    public func loadCredential(for definition: AIProviderDefinition) -> String? {
        try? keychain.load(account: account(for: definition.id))
    }

    public func saveCredential(_ credential: String, for definition: AIProviderDefinition) throws {
        let trimmed = credential.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        try keychain.save(trimmed, account: account(for: definition.id))
        credentialRevision += 1
    }

    public func clearCredential(for definition: AIProviderDefinition) throws {
        try keychain.delete(account: account(for: definition.id))
        credentialRevision += 1
    }

    /// Disconnects a provider: removes its stored key and disables it without deleting its endpoint/model.
    public func disconnect(_ definition: AIProviderDefinition) {
        var updated = config(for: definition)
        updated.enabled = false
        configs[definition.id] = updated
        persist()
        try? keychain.delete(account: account(for: definition.id))
        credentialRevision += 1
        if defaultProviderID == definition.id, let next = readyProviders.first?.id {
            defaultProviderID = next
        }
    }

    // MARK: Action preferences

    public func isWritingActionEnabled(_ action: AIWritingAction) -> Bool {
        enabledWritingActionIDs.contains(action.rawValue)
    }

    public func toggleWritingAction(_ action: AIWritingAction) {
        toggle(action.rawValue, in: &enabledWritingActionIDs)
        defaults.set(Array(enabledWritingActionIDs).sorted(), forKey: Keys.writingActions)
    }

    public func isMessageActionEnabled(_ action: AIMessageAction) -> Bool {
        enabledMessageActionIDs.contains(action.rawValue)
    }

    public func toggleMessageAction(_ action: AIMessageAction) {
        toggle(action.rawValue, in: &enabledMessageActionIDs)
        defaults.set(Array(enabledMessageActionIDs).sorted(), forKey: Keys.messageActions)
    }

    private func toggle(_ value: String, in set: inout Set<String>) {
        if set.contains(value) { set.remove(value) } else { set.insert(value) }
    }

    // MARK: Connection test

    public func testConnection(for definition: AIProviderDefinition) async -> ConnectionTestResult {
        let config = config(for: definition)
        let trimmedBase = config.baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard var components = URLComponents(string: trimmedBase),
              let scheme = components.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              components.host != nil else {
            return ConnectionTestResult(success: false, message: "Enter a valid http(s) base URL.")
        }

        let basePath = components.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        let testPath = definition.testPath.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        var pathParts: [String] = []
        if !basePath.isEmpty { pathParts.append(basePath) }
        if !testPath.isEmpty { pathParts.append(testPath) }
        components.path = "/" + pathParts.joined(separator: "/")

        guard let url = components.url else {
            return ConnectionTestResult(success: false, message: "Enter a valid http(s) base URL.")
        }

        var request = URLRequest(url: url, timeoutInterval: 6)
        request.httpMethod = "GET"
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("DarkMatter/\(AppInfo.version) (\(AppInfo.platformName))", forHTTPHeaderField: "User-Agent")
        let credential = try? keychain.load(account: account(for: definition.id))
        definition.authStyle.apply(to: &request, credential: credential)

        do {
            let (_, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse else {
                return ConnectionTestResult(success: false, message: "The provider returned an invalid response.")
            }
            switch http.statusCode {
            case 200..<300:
                return ConnectionTestResult(success: true, message: "Connected (HTTP \(http.statusCode))")
            case 401, 403:
                return ConnectionTestResult(success: false, message: "Authentication failed — check your \(definition.credentialLabel.lowercased()).")
            case 404:
                return ConnectionTestResult(success: true, message: "Endpoint reachable, but health path returned 404.")
            default:
                return ConnectionTestResult(success: false, message: "Server responded with HTTP \(http.statusCode).")
            }
        } catch {
            return ConnectionTestResult(success: false, message: "Couldn’t reach \(definition.name): \(error.localizedDescription)")
        }
    }
}
