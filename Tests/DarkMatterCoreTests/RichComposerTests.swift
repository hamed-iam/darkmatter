import XCTest
@testable import DarkMatterCore

final class MarkdownFormattingTests: XCTestCase {
    func testInlineFormattingWrapsSelection() {
        let bold = MarkdownFormatter.apply(.bold, to: "hello world", selection: NSRange(location: 0, length: 5))
        XCTAssertEqual(bold.text, "**hello** world")
        XCTAssertLessThanOrEqual(bold.selectionLocation + bold.selectionLength, bold.text.utf16.count)

        let italic = MarkdownFormatter.apply(.italic, to: "hello world", selection: NSRange(location: 6, length: 5))
        XCTAssertEqual(italic.text, "hello _world_")

        let strike = MarkdownFormatter.apply(.strikethrough, to: "old", selection: NSRange(location: 0, length: 3))
        XCTAssertEqual(strike.text, "~~old~~")

        let code = MarkdownFormatter.apply(.inlineCode, to: "run", selection: NSRange(location: 0, length: 3))
        XCTAssertEqual(code.text, "`run`")
    }

    func testBlockFormattingPrefixesLines() {
        let heading = MarkdownFormatter.apply(.heading, to: "Title", selection: NSRange(location: 0, length: 5))
        XCTAssertTrue(heading.text.hasPrefix("# "))
        XCTAssertTrue(heading.text.contains("Title"))

        let quote = MarkdownFormatter.apply(.quote, to: "line one\nline two", selection: NSRange(location: 0, length: 17))
        XCTAssertTrue(quote.text.contains("> line one"))
        XCTAssertTrue(quote.text.contains("> line two"))

        let bullets = MarkdownFormatter.apply(.bulletList, to: "one\ntwo", selection: NSRange(location: 0, length: 7))
        XCTAssertTrue(bullets.text.contains("- one"))
        XCTAssertTrue(bullets.text.contains("- two"))

        let numbered = MarkdownFormatter.apply(.numberedList, to: "one\ntwo", selection: NSRange(location: 0, length: 7))
        XCTAssertTrue(numbered.text.contains("1. one"))
        XCTAssertTrue(numbered.text.contains("2. two"))

        let block = MarkdownFormatter.apply(.codeBlock, to: "let x = 1", selection: NSRange(location: 0, length: 9))
        XCTAssertTrue(block.text.contains("```"))
        XCTAssertTrue(block.text.contains("let x = 1"))
    }

    func testOutOfBoundsSelectionIsClamped() {
        let edit = MarkdownFormatter.apply(.bold, to: "short", selection: NSRange(location: 100, length: 50))
        XCTAssertTrue(edit.text.contains("short"))
        XCTAssertLessThanOrEqual(edit.selectionLocation + edit.selectionLength, edit.text.utf16.count)
    }
}

final class CodeSyntaxHighlighterTests: XCTestCase {
    func testHighlightsKeywordsStringsCommentsAndNumbers() {
        let source = "let count = 42 // answer\nlet name = \"Dark Matter\""
        let tokens = CodeSyntaxHighlighter.tokens(in: source, language: "swift")
        XCTAssertTrue(tokens.contains { $0.kind == .keyword })
        XCTAssertTrue(tokens.contains { $0.kind == .number })
        XCTAssertTrue(tokens.contains { $0.kind == .comment })
        XCTAssertTrue(tokens.contains { $0.kind == .string })
        let length = source.utf16.count
        for token in tokens {
            XCTAssertGreaterThanOrEqual(token.range.location, 0)
            XCTAssertLessThanOrEqual(token.range.location + token.range.length, length)
        }
    }
}

final class MessagePriorityTests: XCTestCase {
    func testPriorityRoundTripAndPostMetadata() {
        XCTAssertNil(MessagePriority.standard.postPriority)
        XCTAssertEqual(MessagePriority.important.postPriority?.priority, "important")
        XCTAssertEqual(MessagePriority.urgent.postPriority?.priority, "urgent")
        XCTAssertEqual(MessagePriority(postPriority: PostPriority(priority: "urgent")), .urgent)
        XCTAssertNil(MessagePriority(postPriority: PostPriority(priority: "unknown")))

        let metadata = PostMetadata(reactions: [], files: nil, priority: PostPriority(priority: "important", requestedAck: true))
        let post = Post(id: "p1", createAt: 1, userId: "u1", channelId: "c1", message: "hello", metadata: metadata)
        XCTAssertEqual(post.messagePriority, .important)
        XCTAssertEqual(post.metadata?.priority?.requestedAck, true)
    }
}
