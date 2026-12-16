@testable import LLMChatKit
import XCTest

// MARK: - Token Estimator Tests

final class TokenEstimatorTests: XCTestCase {
    func testEmptyTextEstimatesZero() {
        XCTAssertEqual(TokenEstimator.estimate(""), 0)
    }

    func testPlainTextEstimatesRoughlyFourCharsPerToken() {
        // 80 ASCII chars ≈ 20 tokens
        let text = String(repeating: "a", count: 80)
        XCTAssertEqual(TokenEstimator.estimate(text), 20)
    }

    func testShortTextRoundsUpToOneToken() {
        XCTAssertEqual(TokenEstimator.estimate("hi"), 1)
    }

    func testCJKCharactersCountHeavierThanLatin() {
        let cjk = "你好世界" // 4 CJK chars
        let latin = String(repeating: "a", count: 4)
        XCTAssertGreaterThan(TokenEstimator.estimate(cjk), TokenEstimator.estimate(latin))
    }

    func testMixedTextCombinesCJKAndLatinCounts() {
        // 4 CJK + 8 latin ≈ 4 + 2 = 6
        XCTAssertEqual(TokenEstimator.estimate("你好世界abcdefgh"), 6)
    }

    func testWhitespaceOnlyTextEstimatesAtLeastOneTokenWhenNonEmpty() {
        XCTAssertGreaterThan(TokenEstimator.estimate("   "), 0)
    }

    func testCodeTextIsEstimated() {
        let code = #"func add(_ a: Int, _ b: Int) -> Int { return a + b }"#
        XCTAssertGreaterThan(TokenEstimator.estimate(code), 5)
    }
}

// MARK: - Context Window Resolver Tests

final class ContextWindowResolverTests: XCTestCase {
    func testKnownModelFamiliesReturnWindows() {
        XCTAssertEqual(ContextWindowResolver.defaultWindow(forModel: "anthropic/claude-sonnet-4.5"), 200_000)
        XCTAssertEqual(ContextWindowResolver.defaultWindow(forModel: "gemini-2.5-pro"), 1_000_000)
        XCTAssertEqual(ContextWindowResolver.defaultWindow(forModel: "gpt-4o"), 128_000)
        XCTAssertEqual(ContextWindowResolver.defaultWindow(forModel: "mlx-community/Llama-3.2-3B-4bit"), 131_072)
    }

    func testUnknownModelReturnsNil() {
        XCTAssertNil(ContextWindowResolver.defaultWindow(forModel: "totally-unknown-model"))
    }

    func testLearnedWindowTakesPrecedence() {
        var resolver = ContextWindowResolver()
        resolver.learn(model: "gpt-4o", window: 8192)
        resolver.learn(model: "claude-x", window: 32000)
        resolver.userOverrides["gpt-4o"] = 200_000

        XCTAssertEqual(resolver.window(forModel: "gpt-4o"), 8192)
        XCTAssertEqual(resolver.window(forModel: "claude-x"), 32000)
    }

    func testUserOverrideBeatsHeuristic() {
        var resolver = ContextWindowResolver()
        resolver.userOverrides["totally-unknown-model"] = 16384

        XCTAssertEqual(resolver.window(forModel: "totally-unknown-model"), 16384)
    }

    func testParseContextWindowFromCommonErrorFormats() {
        XCTAssertEqual(
            ContextWindowResolver.parseContextWindow(
                fromError: #"{"error": {"message": "This model's maximum context length is 8192 tokens"}}"#
            ),
            8192
        )
        XCTAssertEqual(
            ContextWindowResolver.parseContextWindow(
                fromError: "prompt is too long: 250000 tokens > 200000 maximum"
            ),
            200_000
        )
        XCTAssertEqual(
            ContextWindowResolver.parseContextWindow(
                fromError: "context length exceeded"
            ),
            nil
        )
        XCTAssertEqual(
            ContextWindowResolver.parseContextWindow(fromError: "unauthorized"),
            nil
        )
    }

    func testResolverCodableRoundTrip() throws {
        var resolver = ContextWindowResolver()
        resolver.learn(model: "m1", window: 8192)
        resolver.userOverrides["m2"] = 131_072

        let data = try JSONEncoder().encode(resolver)
        let decoded = try JSONDecoder().decode(ContextWindowResolver.self, from: data)

        XCTAssertEqual(decoded, resolver)
    }
}

// MARK: - Context Budget Formatting Tests

final class TokenEstimatorFormattingTests: XCTestCase {
    func testFormattedCountBelowOneThousand() {
        XCTAssertEqual(TokenEstimator.formattedCount(0), "0")
        XCTAssertEqual(TokenEstimator.formattedCount(999), "999")
        XCTAssertEqual(TokenEstimator.formattedCount(-5), "-5")
    }

    func testFormattedCountThousandsAndMillions() {
        XCTAssertEqual(TokenEstimator.formattedCount(1000), "1.0k")
        XCTAssertEqual(TokenEstimator.formattedCount(1200), "1.2k")
        XCTAssertEqual(TokenEstimator.formattedCount(128_000), "128.0k")
        XCTAssertEqual(TokenEstimator.formattedCount(999_999), "1000.0k")
        XCTAssertEqual(TokenEstimator.formattedCount(1_000_000), "1.0M")
        XCTAssertEqual(TokenEstimator.formattedCount(1_200_000), "1.2M")
    }

    func testCompactionBudgetClampsInvalidWindowsToOne() {
        XCTAssertEqual(CompactionBudget.tokenBudget(window: -100), 1)
        XCTAssertEqual(CompactionBudget.tokenBudget(window: 0), 1)
        XCTAssertEqual(CompactionBudget.tokenBudget(window: 1), 1)
    }
}

// MARK: - Context Window Resolver Edge Cases

final class ContextWindowResolverEdgeCaseTests: XCTestCase {
    func testMaximumOfErrorFormatAndCaseInsensitivity() {
        XCTAssertEqual(
            ContextWindowResolver.parseContextWindow(
                fromError: "Prompt too long: MAXIMUM OF 32768 TOKENS"
            ),
            32768
        )
    }

    func testResolverFallsBackToHeuristicWhenNoLearnedOrOverride() {
        let resolver = ContextWindowResolver()
        XCTAssertEqual(resolver.window(forModel: "claude-sonnet-4.5"), 200_000)
        XCTAssertNil(resolver.window(forModel: "custom-model"))
    }

    func testUnknownFamilyAndEmptyModelReturnNil() {
        XCTAssertNil(ContextWindowResolver.defaultWindow(forModel: ""))
        XCTAssertNil(ContextWindowResolver.defaultWindow(forModel: "custom-model"))
    }
}
