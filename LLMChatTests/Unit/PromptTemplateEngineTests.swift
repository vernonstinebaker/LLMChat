@testable import LLMChatKit
import XCTest

// MARK: - Prompt Template Engine Tests

final class PromptTemplateEngineTests: XCTestCase {
    func testParsePlaceholdersFindsAllSlots() {
        let placeholders = PromptTemplateEngine.parsePlaceholders("Translate {{text}} to {{language}}.")
        XCTAssertEqual(placeholders, ["text", "language"])
    }

    func testParsePlaceholdersDeduplicatesAndKeepsOrder() {
        let placeholders = PromptTemplateEngine.parsePlaceholders("{{a}} {{b}} {{a}}")
        XCTAssertEqual(placeholders, ["a", "b"])
    }

    func testParsePlaceholdersIgnoresMalformedSlots() {
        let placeholders = PromptTemplateEngine.parsePlaceholders("{{unclosed {{ spaced }} {{}} {{ok}}")
        XCTAssertEqual(placeholders, ["ok"])
    }

    func testParsePlaceholdersEmptyBody() {
        XCTAssertTrue(PromptTemplateEngine.parsePlaceholders("").isEmpty)
    }

    func testSubstituteFillsSlots() {
        let result = PromptTemplateEngine.substitute(
            "Translate {{text}} to {{language}}.",
            values: ["text": "Hello", "language": "German"]
        )
        XCTAssertEqual(result, "Translate Hello to German.")
    }

    func testSubstituteLeavesUnknownSlotsVisible() {
        let result = PromptTemplateEngine.substitute("Hi {{name}} and {{other}}", values: ["name": "Ada"])
        XCTAssertEqual(result, "Hi Ada and {{other}}")
    }

    func testSubstituteWithoutPlaceholdersReturnsBody() {
        XCTAssertEqual(PromptTemplateEngine.substitute("Just a prompt", values: [:]), "Just a prompt")
    }
}
