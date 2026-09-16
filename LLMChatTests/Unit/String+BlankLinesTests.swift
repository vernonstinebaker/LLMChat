@testable import LLMChat
import XCTest

final class StringBlankLinesTests: XCTestCase {
    func testStripsLeadingNewlines() {
        XCTAssertEqual("\n\nYeah, that's fair.".trimmingBlankLines, "Yeah, that's fair.")
    }

    func testStripsLeadingWhitespaceOnlyLines() {
        XCTAssertEqual("  \n\t\nHello".trimmingBlankLines, "Hello")
    }

    func testStripsTrailingBlankLines() {
        XCTAssertEqual("Hello\n\n  ".trimmingBlankLines, "Hello")
    }

    func testPreservesInteriorBlankLines() {
        XCTAssertEqual("One\n\nTwo".trimmingBlankLines, "One\n\nTwo")
    }

    func testPreservesFirstLineIndentation() {
        let input = "    let x = 1\n    let y = 2"
        XCTAssertEqual(input.trimmingBlankLines, input)
    }

    func testHandlesEmptyAndWhitespaceOnlyInput() {
        XCTAssertEqual("".trimmingBlankLines, "")
        XCTAssertEqual("\n\n  \n".trimmingBlankLines, "")
    }

    func testHandlesCarriageReturns() {
        XCTAssertEqual("\r\n\r\nHello".trimmingBlankLines, "Hello")
    }
}
