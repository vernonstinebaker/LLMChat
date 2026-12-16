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

    // MARK: - extractStructuredFallback

    func testExtractStructuredFallbackHeuristicThinkingProcessWithFinalAnswer() {
        let input = """
        Thinking Process:
        1. Read the question carefully.
        2. Compute 6 * 7 = 42.
        3. Double-check the arithmetic.
        Final Answer: 42
        """
        let result = ThinkingContentExtractor.extractStructuredFallback(from: input)
        XCTAssertTrue(result.hasThinking)
        XCTAssertTrue(result.thinking.contains("Compute 6 * 7 = 42."))
        XCTAssertEqual(result.mainContent, "Final Answer: 42")
    }

    func testExtractStructuredFallbackHeuristicSkipsNumberedSteps() {
        let input = """
        Let me think through this step-by-step:
        1. The answer is maybe 10, let's check.
        2. Actually 10 does not satisfy the constraint.
        3. Try 42 instead.
        Therefore, the answer is 42.
        """
        let result = ThinkingContentExtractor.extractStructuredFallback(from: input)
        XCTAssertTrue(result.hasThinking)
        XCTAssertTrue(result.thinking.contains("1. The answer is maybe 10"))
        XCTAssertEqual(result.mainContent, "Therefore, the answer is 42.")
    }

    func testExtractStructuredFallbackHeuristicSupportsAnalyzeStarterAndBoldAnswer() {
        let input = """
        1.  **Analyze the Request:**
        We need the square root of 49.
        7 * 7 = 49.
        **Answer:** 7
        """
        let result = ThinkingContentExtractor.extractStructuredFallback(from: input)
        XCTAssertTrue(result.hasThinking)
        XCTAssertEqual(result.mainContent, "**Answer:** 7")
    }

    func testExtractStructuredFallbackFallsBackToThinkTagsWhenHeuristicDoesNotMatch() {
        let input = "<think>short</think>Done"
        let result = ThinkingContentExtractor.extractStructuredFallback(from: input)
        XCTAssertTrue(result.hasThinking)
        XCTAssertEqual(result.thinking, "short")
        XCTAssertEqual(result.mainContent, "Done")
    }

    func testExtractStructuredFallbackPlainReasoningReturnsNoThinking() {
        let input = """
        First observation.
        Second observation.
        Third observation.
        Fourth observation.
        """
        let result = ThinkingContentExtractor.extractStructuredFallback(from: input)
        XCTAssertFalse(result.hasThinking)
        XCTAssertEqual(result.mainContent, input)
        XCTAssertTrue(result.thinking.isEmpty)
    }
}
