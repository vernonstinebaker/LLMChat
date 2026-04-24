import LLMChatKit
import XCTest

// MARK: - ThinkingContentExtractor Tests

final class ThinkingContentExtractorTests: XCTestCase {
    func testExtractsThinkTagsNormal() {
        let input = "<think>I need to think about this.</think>The answer is 42."
        let result = ThinkingContentExtractor.extract(from: input)
        XCTAssertTrue(result.hasThinking)
        XCTAssertEqual(result.thinking, "I need to think about this.")
        XCTAssertEqual(result.mainContent, "The answer is 42.")
    }

    func testExtractsFallbackClosingTagOnly() {
        let input = "Some thinking here.</think>The answer is 42."
        let result = ThinkingContentExtractor.extract(from: input)
        XCTAssertTrue(result.hasThinking)
        XCTAssertEqual(result.thinking, "Some thinking here.")
        XCTAssertEqual(result.mainContent, "The answer is 42.")
    }

    func testNoTagsReturnsFullContent() {
        let input = "Just a plain response."
        let result = ThinkingContentExtractor.extract(from: input)
        XCTAssertFalse(result.hasThinking)
        XCTAssertEqual(result.mainContent, "Just a plain response.")
        XCTAssertTrue(result.thinking.isEmpty)
    }

    func testEmptyInputReturnsEmptyMainContent() {
        let result = ThinkingContentExtractor.extract(from: "")
        XCTAssertFalse(result.hasThinking)
        XCTAssertTrue(result.mainContent.isEmpty)
    }

    func testTrimsWhitespace() {
        let input = "<think>\n  thinking  \n</think>\n  response  "
        let result = ThinkingContentExtractor.extract(from: input)
        XCTAssertEqual(result.thinking, "thinking")
        XCTAssertEqual(result.mainContent, "response")
    }
}
