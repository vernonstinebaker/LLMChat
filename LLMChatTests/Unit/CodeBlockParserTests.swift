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

    func testUnterminatedFencedCodeBlockCapturesRemainingContentAtEOF() {
        let input = """
        Before code
        ```swift
        let x = 42
        print(x)
        """

        let result = CodeBlockParser.parse(input)

        XCTAssertEqual(result.blocks.count, 2)
        XCTAssertEqual(result.blocks[0].kind, .text)
        XCTAssertEqual(result.blocks[0].content, "Before code\n")
        XCTAssertEqual(result.blocks[1].kind, .code("swift"))
        XCTAssertEqual(result.blocks[1].content, "let x = 42\nprint(x)")
    }

    func testMalformedDoubleBackticksRemainPlainText() {
        let input = "Use ``literal`` backticks."

        let result = CodeBlockParser.parse(input)

        XCTAssertEqual(result.blocks, [
            ContentBlock(kind: .text, content: input)
        ])
    }

    func testUnmatchedInlineBacktickRemainsPlainText() {
        let input = "Use `literal text at EOF"

        let result = CodeBlockParser.parse(input)

        XCTAssertEqual(result.blocks, [
            ContentBlock(kind: .text, content: input)
        ])
    }

    func testAdjacentInlineAndFencedCodeBlocksStayInOrder() {
        let input = "`value````swift\nlet x = 42\n```"

        let result = CodeBlockParser.parse(input)

        XCTAssertEqual(result.blocks, [
            ContentBlock(kind: .inlineCode, content: "value"),
            ContentBlock(kind: .code("swift"), content: "let x = 42")
        ])
    }

    func testEmptyInputProducesNoBlocks() {
        let result = CodeBlockParser.parse("")

        XCTAssertEqual(result.blocks, [])
    }

    func testFenceWithoutTrailingNewlineProducesEmptyCodeBlock() {
        let result = CodeBlockParser.parse("```swift")

        XCTAssertEqual(result.blocks, [
            ContentBlock(kind: .code("swift"), content: "")
        ])
    }

    func testAdjacentInlineCodeSpansParseSeparately() {
        let result = CodeBlockParser.parse("`a` `b`")

        XCTAssertEqual(result.blocks, [
            ContentBlock(kind: .inlineCode, content: "a"),
            ContentBlock(kind: .text, content: " "),
            ContentBlock(kind: .inlineCode, content: "b")
        ])
    }

    func testImmediatelyAdjacentInlineCodeTreatsDoubleBacktickAsLiteral() {
        let result = CodeBlockParser.parse("`a``b`")

        XCTAssertEqual(result.blocks, [
            ContentBlock(kind: .inlineCode, content: "a"),
            ContentBlock(kind: .text, content: "`b`")
        ])
    }
}
