import DarkMatterCore
import Foundation

enum AIClientError: LocalizedError {
    case notConfigured(String)
    case missingCredential(String)
    case invalidURL
    case emptyResponse
    case network(String)
    case server(String)
    case decoding(String)

    var errorDescription: String? {
        switch self {
        case .notConfigured(let message): return message
        case .missingCredential(let message): return message
        case .invalidURL: return "The AI provider has an invalid base URL."
        case .emptyResponse: return "The AI provider returned an empty response."
        case .network(let message): return "Couldn't reach the AI provider. \(message)"
        case .server(let message): return message
        case .decoding(let message): return "The AI provider returned an unexpected response. \(message)"
        }
    }
}

/// Provider-agnostic chat completion client. UI and bots always go through this service
/// rather than branching on individual providers.
@MainActor
final class AIClient {
    let settings: AISettingsStore
    private let keychain: KeychainCredentialStore

    init(settings: AISettingsStore, keychain: KeychainCredentialStore = .shared) {
        self.settings = settings
        self.keychain = keychain
    }

    func complete(providerID: String? = nil, model: String? = nil, messages: [AIChatMessage]) async throws -> AICompletionResult {
        let (definition, config) = try resolveProvider(preferredID: providerID)
        let credential = try? keychain.load(account: "ai.\(definition.id).credential")
        if definition.requiresCredential, credential?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty != false {
            throw AIClientError.missingCredential("Add a \(definition.credentialLabel) for \(definition.name) in Settings → AI.")
        }

        let requestedModel = (model ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let configuredModel = config.model.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedModel = !requestedModel.isEmpty ? requestedModel : (!configuredModel.isEmpty ? configuredModel : definition.defaultModel)
        let model = resolvedModel.isEmpty ? "default" : resolvedModel

        guard var components = URLComponents(string: config.baseURL.trimmingCharacters(in: .whitespacesAndNewlines)),
              let scheme = components.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              let host = components.host, !host.isEmpty
        else {
            throw AIClientError.invalidURL
        }
        components.path = "/" + Self.completionPath(basePath: components.path, apiKind: definition.apiKind)
        guard let url = components.url else { throw AIClientError.invalidURL }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 60
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("DarkMatter/\(AppInfo.version) (\(AppInfo.platformName))", forHTTPHeaderField: "User-Agent")
        definition.authStyle.apply(to: &request, credential: credential)
        request.httpBody = AIPromptBuilder.requestBody(apiKind: definition.apiKind, model: model, messages: messages)

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await URLSession.shared.data(for: request)
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            throw AIClientError.network(error.localizedDescription)
        }
        guard let http = response as? HTTPURLResponse else { throw AIClientError.emptyResponse }
        guard (200..<300).contains(http.statusCode) else {
            let message = AIPromptBuilder.parseErrorMessage(from: data) ?? "The AI provider returned HTTP \(http.statusCode)."
            throw AIClientError.server(message)
        }
        do {
            return try AIPromptBuilder.parseCompletion(apiKind: definition.apiKind, data: data)
        } catch let error as AIPromptError {
            throw AIClientError.decoding(error.localizedDescription)
        }
    }

    private func resolveProvider(preferredID: String?) throws -> (AIProviderDefinition, AIProviderConfig) {
        if let preferredID, !preferredID.isEmpty,
           let definition = settings.definition(for: preferredID),
           settings.isProviderReady(definition) {
            return (definition, settings.config(for: definition))
        }
        if let definition = settings.definition(for: settings.defaultProviderID),
           settings.isProviderReady(definition) {
            return (definition, settings.config(for: definition))
        }
        if let definition = settings.readyProviders.first {
            return (definition, settings.config(for: definition))
        }
        throw AIClientError.notConfigured("Connect and enable an AI provider in Settings → AI to use AI features.")
    }

    private static func completionPath(basePath: String, apiKind: AIAPIKind) -> String {
        let base = basePath.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        switch apiKind {
        case .openAI:
            if base.isEmpty { return "v1/chat/completions" }
            if base.hasSuffix("v1") || base.contains("/v1/") || base.hasPrefix("v1/") {
                return base + "/chat/completions"
            }
            return base + "/v1/chat/completions"
        case .anthropic:
            if base.isEmpty { return "v1/messages" }
            if base.hasSuffix("v1") { return base + "/messages" }
            return base + "/v1/messages"
        case .ollama:
            if base.isEmpty { return "api/chat" }
            if base.hasSuffix("api") { return base + "/chat" }
            return base + "/api/chat"
        }
    }
}
