@testable import LLMChat
import XCTest

final class CodeBlockParserTests: XCTestCase {
    func testDetectsFencedCodeBlock() {
        let input = """
        Here is some code:
        ```
        let x = 42
        print(x)
        ```
        That was swift.
        """

        let result = CodeBlockParser.parse(input)

        XCTAssertEqual(result.blocks.count, 3)
        XCTAssertEqual(result.blocks[0].kind, .text)
        XCTAssertEqual(result.blocks[1].kind, .code(""))
        XCTAssertTrue(result.blocks[1].content.contains("let x = 42"))
        XCTAssertEqual(result.blocks[2].kind, .text)
    }

    func testDetectsLanguageHint() {
        let input = """
        ```swift
        let x = 42
        ```
        """

        let result = CodeBlockParser.parse(input)

        XCTAssertEqual(result.blocks.count, 1)
        XCTAssertEqual(result.blocks[0].kind, .code("swift"))
    }

    func testDetectsMultipleCodeBlocks() {
        let input = """
        ```swift
        let a = 1
        ```
        Text between
        ```python
        print("hello")
        ```
        """

        let result = CodeBlockParser.parse(input)

        XCTAssertEqual(result.blocks.count, 3)
        XCTAssertEqual(result.blocks[0].kind, .code("swift"))
        XCTAssertEqual(result.blocks[1].kind, .text)
        XCTAssertEqual(result.blocks[2].kind, .code("python"))
    }

    func testDetectsInlineCode() {
        let input = "Use `let x = 42` to declare a constant."

        let result = CodeBlockParser.parse(input)

        XCTAssertEqual(result.blocks.count, 3)
        XCTAssertEqual(result.blocks[1].kind, .inlineCode)
        XCTAssertEqual(result.blocks[1].content, "let x = 42")
    }

    func testPlainTextRemainsSingleTextBlock() {
        let input = "Plain text without any code."

        let result = CodeBlockParser.parse(input)

        XCTAssertEqual(result.blocks.count, 1)
        XCTAssertEqual(result.blocks[0].kind, .text)
        XCTAssertEqual(result.blocks[0].content, input)
    }
}
