@testable import LLMChatKit
import XCTest

// MARK: - Compaction Budget Tests

final class CompactionBudgetTests: XCTestCase {
    func testAdvertisedWindowIsCappedAtTheCeiling() {
        // A qwen model advertises 131,072; a local 27B cannot prefill that.
        XCTAssertEqual(CompactionBudget.tokenBudget(window: 131_072), CompactionBudget.absoluteCeiling)
    }

    func testSmallerWindowIsHonoured() {
        XCTAssertEqual(CompactionBudget.tokenBudget(window: 8_192), 8_192)
    }

    func testUnknownWindowUsesCappedFallback() {
        XCTAssertEqual(CompactionBudget.tokenBudget(window: nil), CompactionBudget.absoluteCeiling)
    }

    func testBudgetIsNeverLargerThanTheCeiling() {
        for window in [1, 4_096, 32_000, 32_001, 128_000, 1_000_000] {
            XCTAssertLessThanOrEqual(
                CompactionBudget.tokenBudget(window: window),
                CompactionBudget.absoluteCeiling,
                "window \(window) exceeded the ceiling"
            )
        }
    }

    func testCeilingIsUsableForALocalModel() {
        XCTAssertLessThanOrEqual(CompactionBudget.absoluteCeiling, 32_768)
        XCTAssertGreaterThan(CompactionBudget.absoluteCeiling, 0)
    }
}
