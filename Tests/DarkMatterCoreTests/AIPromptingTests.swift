import XCTest
@testable import DarkMatterCore

final class AIPromptingTests: XCTestCase {
    func testWritingPromptIncludesTaskToneAndLanguageParameters() {
        let tone = AIPromptBuilder.writingAssistantMessages(text: "hello there", action: .tone, tone: .formal)
        XCTAssertEqual(tone.count, 2)
        XCTAssertEqual(tone[0].role, .system)
        XCTAssertTrue(tone[1].content.contains("formal"))
        XCTAssertTrue(tone[1].content.contains("hello there"))

        let translate = AIPromptBuilder.writingAssistantMessages(text: "hello", action: .translate, targetLanguage: .spanish)
        XCTAssertTrue(translate[1].content.contains("Spanish"))
        XCTAssertTrue(translate[1].content.contains("hello"))

        let custom = AIPromptBuilder.writingAssistantMessages(text: "hello", action: .custom, customInstruction: "Use bullet points")
        XCTAssertTrue(custom[1].content.contains("Use bullet points"))
    }

    func testMessagePromptHonorsContextSharingAndQuestion() {
        let messages = AIPromptBuilder.messageAssistantMessages(
            action: .ask,
            message: "Deploy on Friday",
            author: "Ada",
            channel: "town-square",
            conversation: ["Ada: Deploy on Friday", "Bob: Are we ready?"],
            question: "What should I reply?",
            allowContextSharing: true
        )
        XCTAssertEqual(messages.count, 2)
        XCTAssertTrue(messages[1].content.contains("Deploy on Friday"))
        XCTAssertTrue(messages[1].content.contains("Bob: Are we ready?"))
        XCTAssertTrue(messages[1].content.contains("What should I reply?"))

        let noContext = AIPromptBuilder.messageAssistantMessages(
            action: .summarizeConversation,
            message: "Deploy on Friday",
            author: "Ada",
            channel: "town-square",
            conversation: ["Bob: Are we ready?"],
            allowContextSharing: false
        )
        XCTAssertFalse(noContext[1].content.contains("Bob: Are we ready?"))

        let actionItems = AIPromptBuilder.messageAssistantMessages(
            action: .extractActionItems,
            message: "Fix build",
            author: "Ada",
            channel: "dev",
            conversation: ["Ada: Fix build by Monday"]
        )
        XCTAssertTrue(actionItems[1].content.contains("checklist"))
    }

    func testBotSystemPromptIncludesPersonaAndContextPolicy() {
        let prompt = AIPromptBuilder.botSystemPrompt(
            name: "Nova",
            personality: " upbeat and curious",
            instructions: "Always cite sources",
            allowContextSharing: false
        )
        XCTAssertTrue(prompt.contains("Nova"))
        XCTAssertTrue(prompt.contains("upbeat and curious"))
        XCTAssertTrue(prompt.contains("Always cite sources"))
        XCTAssertTrue(prompt.contains("disabled workspace context sharing"))
    }

    func testOpenAIRequestAndResponseRoundTrip() throws {
        let messages = [
            AIChatMessage(role: .system, content: "sys"),
            AIChatMessage(role: .user, content: "hello")
        ]
        let body = try XCTUnwrap(AIPromptBuilder.requestBody(apiKind: .openAI, model: "gpt-4o-mini", messages: messages))
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: body) as? [String: Any])
        XCTAssertEqual(object["model"] as? String, "gpt-4o-mini")
        XCTAssertEqual(object["stream"] as? Bool, false)
        XCTAssertEqual((object["messages"] as? [[String: Any]])?.count, 2)

        let response = """
        {"choices":[{"message":{"role":"assistant","content":"Hi!"}}],"usage":{"prompt_tokens":3,"completion_tokens":2,"total_tokens":5}}
        """.data(using: .utf8)!
        let result = try AIPromptBuilder.parseCompletion(apiKind: .openAI, data: response)
        XCTAssertEqual(result.text, "Hi!")
        XCTAssertEqual(result.usage?.summary, "5 tokens")
    }

    func testAnthropicRequestBodySeparatesSystemAndConversation() throws {
        let messages = [
            AIChatMessage(role: .system, content: "be nice"),
            AIChatMessage(role: .user, content: "hello"),
            AIChatMessage(role: .assistant, content: "hi"),
            AIChatMessage(role: .user, content: "help")
        ]
        let body = try XCTUnwrap(AIPromptBuilder.requestBody(apiKind: .anthropic, model: "claude-sonnet-4-5", messages: messages))
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: body) as? [String: Any])
        XCTAssertEqual(object["system"] as? String, "be nice")
        let chat = try XCTUnwrap(object["messages"] as? [[String: Any]])
        XCTAssertEqual(chat.count, 3)
        XCTAssertEqual(chat.first?["role"] as? String, "user")
        XCTAssertNotNil(object["max_tokens"])

        let response = """
        {"content":[{"type":"text","text":"Hello!"}],"usage":{"input_tokens":4,"output_tokens":1}}
        """.data(using: .utf8)!
        let result = try AIPromptBuilder.parseCompletion(apiKind: .anthropic, data: response)
        XCTAssertEqual(result.text, "Hello!")
        XCTAssertEqual(result.usage?.summary, "5 tokens")
    }

    func testOllamaResponseParsingAndErrorMessages() throws {
        let response = """
        {"message":{"role":"assistant","content":"Local reply"},"prompt_eval_count":7,"eval_count":3}
        """.data(using: .utf8)!
        let result = try AIPromptBuilder.parseCompletion(apiKind: .ollama, data: response)
        XCTAssertEqual(result.text, "Local reply")
        XCTAssertEqual(result.usage?.summary, "10 tokens")

        let errorBody = #"{"error":{"message":"Invalid API key"}}"#.data(using: .utf8)!
        XCTAssertEqual(AIPromptBuilder.parseErrorMessage(from: errorBody), "Invalid API key")
        let plain = "Gateway timed out".data(using: .utf8)!
        XCTAssertEqual(AIPromptBuilder.parseErrorMessage(from: plain), "Gateway timed out")
    }

    func testEmptyResponsesThrowMissingContent() {
        let empty = #"{"choices":[]}"#.data(using: .utf8)!
        XCTAssertThrowsError(try AIPromptBuilder.parseCompletion(apiKind: .openAI, data: empty)) { error in
            XCTAssertEqual(error as? AIPromptError, .missingContent)
        }
    }

    func testActionMetadataAndEnabledActionSets() {
        XCTAssertTrue(AIMessageAction.summarizeConversation.usesConversationContext)
        XCTAssertTrue(AIMessageAction.ask.usesConversationContext)
        XCTAssertFalse(AIMessageAction.translate.usesConversationContext)
        XCTAssertEqual(AIWritingAction.allCases.count, 8)
        XCTAssertEqual(AIMessageAction.allCases.count, 8)
        XCTAssertEqual(AITone.allCases.count, 4)
        XCTAssertTrue(AITargetLanguage.allCases.contains(.arabic))
    }
}
