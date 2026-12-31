import Foundation

// MARK: - Chat primitives

public enum AIAPIKind: String, Codable, Sendable, Hashable {
    case openAI
    case anthropic
    case ollama
}

public struct AIChatMessage: Codable, Equatable, Sendable, Hashable {
    public enum Role: String, Codable, Sendable, Hashable {
        case system
        case user
        case assistant
    }

    public var role: Role
    public var content: String

    public init(role: Role, content: String) {
        self.role = role
        self.content = content
    }
}

public struct AIUsage: Codable, Equatable, Sendable, Hashable {
    public var promptTokens: Int?
    public var completionTokens: Int?
    public var totalTokens: Int?

    public init(promptTokens: Int? = nil, completionTokens: Int? = nil, totalTokens: Int? = nil) {
        self.promptTokens = promptTokens
        self.completionTokens = completionTokens
        self.totalTokens = totalTokens
    }

    public var summary: String? {
        if let total = totalTokens, total > 0 {
            return "\(total) tokens"
        }
        if let prompt = promptTokens, let completion = completionTokens, prompt + completion > 0 {
            return "\(prompt + completion) tokens"
        }
        if let completion = completionTokens, completion > 0 {
            return "\(completion) tokens"
        }
        return nil
    }
}

public struct AICompletionResult: Equatable, Sendable {
    public var text: String
    public var usage: AIUsage?

    public init(text: String, usage: AIUsage? = nil) {
        self.text = text
        self.usage = usage
    }
}

public enum AIPromptError: Error, LocalizedError, Equatable, Sendable {
    case invalidResponse(String)
    case missingContent

    public var errorDescription: String? {
        switch self {
        case .invalidResponse(let detail):
            return "The AI provider returned an unexpected response. \(detail)"
        case .missingContent:
            return "The AI provider returned an empty response."
        }
    }
}

// MARK: - Prompt choices

public enum AITone: String, CaseIterable, Identifiable, Sendable {
    case friendly
    case formal
    case confident
    case casual

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .friendly: return "Friendly"
        case .formal: return "Formal"
        case .confident: return "Confident"
        case .casual: return "Casual"
        }
    }

    public var instruction: String {
        switch self {
        case .friendly: return "Warm, approachable, and clear."
        case .formal: return "Polished, respectful, and professional."
        case .confident: return "Direct, decisive, and assured without sounding arrogant."
        case .casual: return "Relaxed and conversational, like a helpful teammate."
        }
    }
}

public enum AITargetLanguage: String, CaseIterable, Identifiable, Sendable {
    case english
    case spanish
    case french
    case german
    case italian
    case portuguese
    case arabic
    case japanese
    case chinese
    case hindi

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .english: return "English"
        case .spanish: return "Spanish"
        case .french: return "French"
        case .german: return "German"
        case .italian: return "Italian"
        case .portuguese: return "Portuguese"
        case .arabic: return "Arabic"
        case .japanese: return "Japanese"
        case .chinese: return "Chinese"
        case .hindi: return "Hindi"
        }
    }
}

public enum AIWritingAction: String, CaseIterable, Identifiable, Sendable {
    case improve
    case fixGrammar
    case professional
    case shorter
    case clearer
    case tone
    case translate
    case custom

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .improve: return "Improve my message"
        case .fixGrammar: return "Fix grammar & spelling"
        case .professional: return "Rewrite professionally"
        case .shorter: return "Make it shorter"
        case .clearer: return "Make it clearer"
        case .tone: return "Change tone"
        case .translate: return "Translate"
        case .custom: return "Custom instructions"
        }
    }

    public var symbolName: String {
        switch self {
        case .improve: return "wand.and.stars"
        case .fixGrammar: return "text.badge.checkmark"
        case .professional: return "briefcase.fill"
        case .shorter: return "arrow.down.right.and.arrow.up.left"
        case .clearer: return "text.alignleft"
        case .tone: return "slider.horizontal.3"
        case .translate: return "globe"
        case .custom: return "terminal.fill"
        }
    }
}

public enum AIMessageAction: String, CaseIterable, Identifiable, Sendable {
    case summarizeMessage
    case summarizeConversation
    case explain
    case improve
    case rewrite
    case extractActionItems
    case translate
    case ask

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .summarizeMessage: return "Summarize message"
        case .summarizeConversation: return "Summarize conversation"
        case .explain: return "Explain message"
        case .improve: return "Improve message"
        case .rewrite: return "Rewrite message"
        case .extractActionItems: return "Extract action items"
        case .translate: return "Translate message"
        case .ask: return "Ask AI assistant"
        }
    }

    public var symbolName: String {
        switch self {
        case .summarizeMessage: return "text.append"
        case .summarizeConversation: return "bubble.left.and.bubble.right.fill"
        case .explain: return "text.magnifyingglass"
        case .improve: return "wand.and.stars"
        case .rewrite: return "arrow.triangle.2.circlepath"
        case .extractActionItems: return "checklist"
        case .translate: return "globe"
        case .ask: return "questionmark.bubble"
        }
    }

    public var usesConversationContext: Bool {
        self == .summarizeConversation || self == .ask
    }
}

// MARK: - Prompt building

public enum AIPromptBuilder {
    public static func writingAssistantMessages(
        text: String,
        action: AIWritingAction,
        tone: AITone = .friendly,
        targetLanguage: AITargetLanguage = .english,
        customInstruction: String = ""
    ) -> [AIChatMessage] {
        let system = "You are Dark Matter's writing assistant. Return only the revised message text, ready to paste into a chat. Do not add explanations, preambles, or surrounding quotes. Preserve the author's intent, facts, names, and Markdown formatting unless the task explicitly changes them."
        let task: String
        switch action {
        case .improve:
            task = "Improve clarity, flow, and wording without changing the meaning."
        case .fixGrammar:
            task = "Fix grammar, spelling, punctuation, and capitalization. Keep the wording as close to the original as possible."
        case .professional:
            task = "Rewrite the message in a polished, professional tone suitable for a work chat."
        case .shorter:
            task = "Make the message shorter while keeping every important detail and the original meaning."
        case .clearer:
            task = "Make the message clearer and easier to understand. Prefer direct sentences and a logical order."
        case .tone:
            task = "Rewrite the message in a \(tone.title.lowercased()) tone. \(tone.instruction)"
        case .translate:
            task = "Translate the message into \(targetLanguage.title). Preserve names, code, links, and Markdown formatting."
        case .custom:
            let instruction = customInstruction.trimmingCharacters(in: .whitespacesAndNewlines)
            task = instruction.isEmpty ? "Improve the message." : instruction
        }
        let user = """
        Original message:
        \(text)

        Task:
        \(task)
        """
        return [
            AIChatMessage(role: .system, content: system),
            AIChatMessage(role: .user, content: user)
        ]
    }

    public static func messageAssistantMessages(
        action: AIMessageAction,
        message: String,
        author: String,
        channel: String,
        conversation: [String] = [],
        question: String? = nil,
        allowContextSharing: Bool = true,
        targetLanguage: AITargetLanguage = .english
    ) -> [AIChatMessage] {
        let system = "You are Dark Matter's AI assistant embedded in a Mattermost conversation. Be accurate, concise, and practical. Do not invent facts that are not present in the supplied message or context. Reply in clean, lightweight Markdown when helpful."
        var contextLines: [String] = []
        contextLines.append("Channel: \(channel)")
        contextLines.append("Author: \(author)")
        contextLines.append("Selected message:\n\(message)")
        if allowContextSharing, !conversation.isEmpty, action.usesConversationContext || action == .extractActionItems {
            contextLines.append("Recent conversation context (oldest to newest):\n" + conversation.joined(separator: "\n"))
        }

        let task: String
        switch action {
        case .summarizeMessage:
            task = "Summarize the selected message in one or two short sentences."
        case .summarizeConversation:
            task = "Summarize the conversation context, focusing on decisions, open questions, and important details. Keep it short and structured."
        case .explain:
            task = "Explain what the selected message means and any implications or next steps a reader should notice."
        case .improve:
            task = "Rewrite the selected message to be clearer and more effective while preserving its meaning. Return only the improved message."
        case .rewrite:
            task = "Rewrite the selected message with fresh, concise wording. Return only the rewritten message."
        case .extractActionItems:
            task = "Extract concrete action items and tasks from the message and context. Return a concise Markdown checklist with owners or deadlines when they are stated."
        case .translate:
            task = "Translate the selected message into \(targetLanguage.title). Return only the translated text."
        case .ask:
            let trimmed = (question ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            task = trimmed.isEmpty ? "Explain the selected message and suggest how I should respond." : "Answer this question about the selected message and conversation context:\n\(trimmed)"
        }
        let user = contextLines.joined(separator: "\n\n") + "\n\nTask:\n" + task
        return [
            AIChatMessage(role: .system, content: system),
            AIChatMessage(role: .user, content: user)
        ]
    }

    public static func botSystemPrompt(
        name: String,
        personality: String,
        instructions: String,
        allowContextSharing: Bool
    ) -> String {
        let persona = personality.trimmingCharacters(in: .whitespacesAndNewlines)
        let directives = instructions.trimmingCharacters(in: .whitespacesAndNewlines)
        var parts: [String] = [
            "You are \(name), an AI assistant inside Dark Matter, a native Mattermost desktop client for macOS.",
            "Stay in character, be helpful, and keep responses concise unless the user asks for depth.",
            "Use lightweight Markdown when it improves readability. Never claim to have taken actions outside this chat."
        ]
        if !persona.isEmpty {
            parts.append("Personality: \(persona)")
        }
        if !directives.isEmpty {
            parts.append("Instructions:\n\(directives)")
        }
        if !allowContextSharing {
            parts.append("The user disabled workspace context sharing. Only use information explicitly provided in this conversation.")
        }
        return parts.joined(separator: "\n\n")
    }

    // MARK: Request bodies

    public static func openAIChatBody(model: String, messages: [AIChatMessage]) -> Data? {
        struct Body: Encodable {
            var model: String
            var messages: [AIChatMessage]
            var stream: Bool
        }
        return try? JSONEncoder().encode(Body(model: model, messages: messages, stream: false))
    }

    public static func anthropicMessagesBody(model: String, messages: [AIChatMessage], maxTokens: Int = 1024) -> Data? {
        struct Body: Encodable {
            var model: String
            var max_tokens: Int
            var system: String?
            var messages: [AIChatMessage]
        }
        let system = messages.filter { $0.role == .system }.map(\.content).joined(separator: "\n\n")
        let chat = messages.filter { $0.role != .system }
        return try? JSONEncoder().encode(
            Body(model: model, max_tokens: maxTokens, system: system.isEmpty ? nil : system, messages: chat)
        )
    }

    public static func ollamaChatBody(model: String, messages: [AIChatMessage]) -> Data? {
        struct Body: Encodable {
            var model: String
            var messages: [AIChatMessage]
            var stream: Bool
        }
        return try? JSONEncoder().encode(Body(model: model, messages: messages, stream: false))
    }

    public static func requestBody(apiKind: AIAPIKind, model: String, messages: [AIChatMessage]) -> Data? {
        switch apiKind {
        case .openAI: return openAIChatBody(model: model, messages: messages)
        case .anthropic: return anthropicMessagesBody(model: model, messages: messages)
        case .ollama: return ollamaChatBody(model: model, messages: messages)
        }
    }

    // MARK: Response parsing

    public static func parseCompletion(apiKind: AIAPIKind, data: Data) throws -> AICompletionResult {
        switch apiKind {
        case .openAI:
            struct Response: Decodable {
                struct Choice: Decodable {
                    struct Message: Decodable { var content: String? }
                    var message: Message
                }
                struct Usage: Decodable {
                    var prompt_tokens: Int?
                    var completion_tokens: Int?
                    var total_tokens: Int?
                }
                var choices: [Choice]?
                var usage: Usage?
            }
            do {
                let response = try JSONDecoder().decode(Response.self, from: data)
                guard let content = response.choices?.first?.message.content, !content.isEmpty else {
                    throw AIPromptError.missingContent
                }
                let usage = response.usage.map {
                    AIUsage(promptTokens: $0.prompt_tokens, completionTokens: $0.completion_tokens, totalTokens: $0.total_tokens)
                }
                return AICompletionResult(text: content, usage: usage)
            } catch let error as AIPromptError {
                throw error
            } catch {
                throw AIPromptError.invalidResponse(error.localizedDescription)
            }
        case .anthropic:
            struct Response: Decodable {
                struct Block: Decodable { var type: String?; var text: String? }
                struct Usage: Decodable { var input_tokens: Int?; var output_tokens: Int? }
                var content: [Block]?
                var usage: Usage?
            }
            do {
                let response = try JSONDecoder().decode(Response.self, from: data)
                let text = (response.content ?? []).compactMap(\.text).joined(separator: "\n")
                guard !text.isEmpty else { throw AIPromptError.missingContent }
                let usage = response.usage.map {
                    let total = ($0.input_tokens ?? 0) + ($0.output_tokens ?? 0)
                    return AIUsage(promptTokens: $0.input_tokens, completionTokens: $0.output_tokens, totalTokens: total > 0 ? total : nil)
                }
                return AICompletionResult(text: text, usage: usage)
            } catch let error as AIPromptError {
                throw error
            } catch {
                throw AIPromptError.invalidResponse(error.localizedDescription)
            }
        case .ollama:
            struct Response: Decodable {
                struct Message: Decodable { var content: String? }
                var message: Message?
                var prompt_eval_count: Int?
                var eval_count: Int?
            }
            do {
                let response = try JSONDecoder().decode(Response.self, from: data)
                guard let content = response.message?.content, !content.isEmpty else {
                    throw AIPromptError.missingContent
                }
                let total = (response.prompt_eval_count ?? 0) + (response.eval_count ?? 0)
                let usage = AIUsage(promptTokens: response.prompt_eval_count, completionTokens: response.eval_count, totalTokens: total > 0 ? total : nil)
                return AICompletionResult(text: content, usage: usage)
            } catch let error as AIPromptError {
                throw error
            } catch {
                throw AIPromptError.invalidResponse(error.localizedDescription)
            }
        }
    }

    public static func parseErrorMessage(from data: Data) -> String? {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            let text = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines)
            return text?.isEmpty == false ? String(text!.prefix(240)) : nil
        }
        if let error = object["error"] as? [String: Any], let message = error["message"] as? String {
            return message
        }
        if let message = object["error"] as? String {
            return message
        }
        if let message = object["message"] as? String {
            return message
        }
        return nil
    }
}
