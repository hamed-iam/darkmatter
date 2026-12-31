import DarkMatterCore
import Foundation

/// A configurable AI persona that lives alongside channels and direct messages.
struct AIBot: Codable, Equatable, Hashable, Identifiable, Sendable {
    var id: String
    var name: String
    var avatar: String
    var personality: String
    var instructions: String
    var providerID: String
    var model: String
    var enabled: Bool
    var createdAt: Int64

    init(
        id: String = UUID().uuidString,
        name: String,
        avatar: String = "🤖",
        personality: String = "",
        instructions: String = "",
        providerID: String = "",
        model: String = "",
        enabled: Bool = true,
        createdAt: Int64 = Int64(Date().timeIntervalSince1970 * 1000)
    ) {
        self.id = id
        self.name = name
        self.avatar = avatar
        self.personality = personality
        self.instructions = instructions
        self.providerID = providerID
        self.model = model
        self.enabled = enabled
        self.createdAt = createdAt
    }

    var displayName: String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "AI Bot" : trimmed
    }
}

struct AIBotChatMessage: Codable, Equatable, Hashable, Identifiable, Sendable {
    let id: String
    let role: String
    let content: String
    let createdAt: Int64
    let usage: String?

    init(
        id: String = UUID().uuidString,
        role: String,
        content: String,
        createdAt: Int64 = Int64(Date().timeIntervalSince1970 * 1000),
        usage: String? = nil
    ) {
        self.id = id
        self.role = role
        self.content = content
        self.createdAt = createdAt
        self.usage = usage
    }

    var isUser: Bool { role == "user" }
}

/// Persistent store for AI bot definitions and their local conversations.
/// Conversations are stored on-device; credentials stay in the macOS Keychain.
@MainActor
final class AIBotStore: ObservableObject {
    @Published private(set) var bots: [AIBot] {
        didSet { persistBots() }
    }

    @Published private(set) var conversations: [String: [AIBotChatMessage]] {
        didSet { persistConversations() }
    }

    @Published var selectedBotID: String?

    @Published private(set) var sendingBotIDs: Set<String> = []
    @Published private(set) var errors: [String: String] = [:]

    private let defaults: UserDefaults
    private let botsKey = "dm.ai.bots.v1"
    private let conversationsKey = "dm.ai.botConversations.v1"

    static let defaultBots: [AIBot] = [
        AIBot(
            id: "nova",
            name: "Nova",
            avatar: "🦊",
            personality: "Warm, sharp, and concise.",
            instructions: "You are Nova, a friendly writing and brainstorming partner inside Dark Matter. Give direct, practical answers and keep messages easy to scan.",
            providerID: "",
            model: "",
            enabled: true,
            createdAt: 1
        ),
        AIBot(
            id: "sage",
            name: "Sage",
            avatar: "🐑",
            personality: "Thoughtful, organized, and calm.",
            instructions: "You are Sage, an analytical assistant. Summarize clearly, surface tradeoffs, and turn discussions into decisions and action items.",
            providerID: "",
            model: "",
            enabled: true,
            createdAt: 2
        ),
        AIBot(
            id: "forge",
            name: "Forge",
            avatar: "🐊",
            personality: "Bold, pragmatic, and action-oriented.",
            instructions: "You are Forge, an energetic engineering copilot. Favor concrete next steps, code-aware suggestions, and concise checklists.",
            providerID: "",
            model: "",
            enabled: true,
            createdAt: 3
        ),
    ]

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if let data = defaults.data(forKey: botsKey),
           let decoded = try? JSONDecoder().decode([AIBot].self, from: data) {
            self.bots = decoded.isEmpty ? Self.defaultBots : decoded
        } else {
            self.bots = Self.defaultBots
        }
        if let data = defaults.data(forKey: conversationsKey),
           let decoded = try? JSONDecoder().decode([String: [AIBotChatMessage]].self, from: data) {
            self.conversations = decoded
        } else {
            self.conversations = [:]
        }
    }

    // MARK: - Lookup

    func bot(id: String) -> AIBot? {
        bots.first { $0.id == id }
    }

    func conversation(for botID: String) -> [AIBotChatMessage] {
        conversations[botID] ?? []
    }

    func effectiveProviderID(for bot: AIBot, settings: AISettingsStore) -> String? {
        let preferred = bot.providerID.trimmingCharacters(in: .whitespacesAndNewlines)
        if !preferred.isEmpty {
            return settings.isProviderReady(id: preferred) ? preferred : nil
        }
        if settings.isProviderReady(id: settings.defaultProviderID) {
            return settings.defaultProviderID
        }
        return settings.readyProviders.first?.id
    }

    func effectiveProviderName(for bot: AIBot, settings: AISettingsStore) -> String {
        guard let providerID = effectiveProviderID(for: bot, settings: settings) else { return "No provider connected" }
        return settings.definition(for: providerID)?.name ?? providerID
    }

    func effectiveModel(for bot: AIBot, settings: AISettingsStore) -> String {
        let override = bot.model.trimmingCharacters(in: .whitespacesAndNewlines)
        if !override.isEmpty { return override }
        guard let providerID = effectiveProviderID(for: bot, settings: settings) else { return "" }
        return settings.effectiveModel(for: providerID)
    }

    /// Enabled bots whose selected (or default) AI provider is ready.
    func availableBots(using settings: AISettingsStore) -> [AIBot] {
        bots.filter { bot in
            bot.enabled && effectiveProviderID(for: bot, settings: settings) != nil
        }
    }

    func isAvailable(_ bot: AIBot, settings: AISettingsStore) -> Bool {
        bot.enabled && effectiveProviderID(for: bot, settings: settings) != nil
    }

    // MARK: - CRUD

    func addBot(_ bot: AIBot) {
        bots.append(bot)
    }

    func update(_ bot: AIBot) {
        guard let index = bots.firstIndex(where: { $0.id == bot.id }) else { return }
        bots[index] = bot
    }

    func deleteBot(id: String) {
        bots.removeAll { $0.id == id }
        conversations.removeValue(forKey: id)
        errors.removeValue(forKey: id)
        if selectedBotID == id { selectedBotID = nil }
    }

    func clearConversation(for botID: String) {
        conversations.removeValue(forKey: botID)
        errors.removeValue(forKey: botID)
    }

    // MARK: - Conversations

    func sendMessage(
        _ text: String,
        to botID: String,
        settings: AISettingsStore,
        context: [String] = []
    ) async -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        guard let bot = bot(id: botID) else { return false }
        guard let providerID = effectiveProviderID(for: bot, settings: settings) else {
            errors[botID] = "Connect and enable an AI provider in Settings → AI, then try again."
            return false
        }

        let client = AIClient(settings: settings)
        errors[botID] = nil
        append(AIBotChatMessage(role: "user", content: trimmed), to: botID)
        sendingBotIDs.insert(botID)
        defer { sendingBotIDs.remove(botID) }

        var systemPrompt = AIPromptBuilder.botSystemPrompt(
            name: bot.displayName,
            personality: bot.personality,
            instructions: bot.instructions,
            allowContextSharing: settings.allowContextSharing
        )
        if settings.allowContextSharing, !context.isEmpty {
            systemPrompt += "\n\nWorkspace context:\n" + context.joined(separator: "\n---\n")
        }

        let history = conversation(for: botID).suffix(16).compactMap { message -> AIChatMessage? in
            if message.isUser { return AIChatMessage(role: .user, content: message.content) }
            if message.role == "assistant" { return AIChatMessage(role: .assistant, content: message.content) }
            return nil
        }
        let messages = [AIChatMessage(role: .system, content: systemPrompt)] + history
        let model = bot.model.trimmingCharacters(in: .whitespacesAndNewlines)

        do {
            let result = try await client.complete(
                providerID: providerID,
                model: model.isEmpty ? nil : model,
                messages: messages
            )
            append(
                AIBotChatMessage(
                    role: "assistant",
                    content: result.text,
                    usage: result.usage?.summary
                ),
                to: botID
            )
            return true
        } catch {
            errors[botID] = error.localizedDescription
            return false
        }
    }

    func shareMessage(
        _ content: String,
        with botID: String,
        settings: AISettingsStore,
        context: [String] = []
    ) async {
        selectedBotID = botID
        _ = await sendMessage(content, to: botID, settings: settings, context: context)
    }

    private func append(_ message: AIBotChatMessage, to botID: String) {
        var messages = conversations[botID] ?? []
        messages.append(message)
        if messages.count > 100 {
            messages = Array(messages.suffix(100))
        }
        conversations[botID] = messages
    }

    // MARK: - Persistence

    private func persistBots() {
        guard let data = try? JSONEncoder().encode(bots) else { return }
        defaults.set(data, forKey: botsKey)
    }

    private func persistConversations() {
        guard let data = try? JSONEncoder().encode(conversations) else { return }
        defaults.set(data, forKey: conversationsKey)
    }
}
