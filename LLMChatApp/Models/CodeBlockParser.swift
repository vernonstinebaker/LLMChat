import Foundation

enum CodeBlockParser {
    static func parse(_ input: String) -> ParsedContent {
        var scanner = CodeBlockScanner(input)
        return scanner.parse()
    }
}

private struct CodeBlockScanner {
    let input: String
    var blocks: [ContentBlock] = []
    var currentText = ""
    var inFencedBlock = false
    var fenceLanguage = ""
    var fenceContent = ""
    var index: String.Index

    init(_ input: String) {
        self.input = input
        index = input.startIndex
    }

    mutating func parse() -> ParsedContent {
        guard !input.isEmpty else { return ParsedContent(blocks: []) }

        while index < input.endIndex {
            let remaining = input[index...]

            if !inFencedBlock, remaining.hasPrefix("```") {
                if openFence(in: remaining) { return ParsedContent(blocks: blocks) }
                continue
            }

            if inFencedBlock, remaining.hasPrefix("```") {
                closeFence()
                index = input.index(index, offsetBy: 3)
                continue
            }

            if inFencedBlock {
                fenceContent.append(input[index])
            } else if consumeInlineCode(in: remaining) {
                continue
            } else {
                currentText.append(input[index])
            }

            index = input.index(after: index)
        }

        appendTrailingBlock()
        return ParsedContent(blocks: blocks)
    }

    private mutating func openFence(in remaining: Substring) -> Bool {
        flushText()
        let afterFence = remaining.dropFirst(3)
        let newlineIndex = afterFence.firstIndex(of: "\n") ?? afterFence.endIndex
        fenceLanguage = String(afterFence[afterFence.startIndex ..< newlineIndex])
            .trimmingCharacters(in: .whitespaces)
        inFencedBlock = true
        fenceContent = ""

        guard newlineIndex != afterFence.endIndex else {
            blocks.append(ContentBlock(kind: .code(fenceLanguage), content: ""))
            return true
        }

        index = afterFence.index(after: newlineIndex)
        return false
    }

    private mutating func closeFence() {
        blocks.append(ContentBlock(
            kind: .code(fenceLanguage),
            content: fenceContent.trimmingCharacters(in: .newlines)
        ))
        inFencedBlock = false
        fenceLanguage = ""
        fenceContent = ""
    }

    private mutating func appendTrailingBlock() {
        if inFencedBlock {
            blocks.append(ContentBlock(
                kind: .code(fenceLanguage),
                content: fenceContent.trimmingCharacters(in: .newlines)
            ))
        } else {
            flushText()
        }
    }

    private mutating func consumeInlineCode(in remaining: Substring) -> Bool {
        guard let span = inlineCodeSpan(in: remaining) else { return false }
        flushText()
        blocks.append(ContentBlock(kind: .inlineCode, content: span.content))
        index = span.endIndex
        return true
    }

    private mutating func flushText() {
        guard !currentText.isEmpty else { return }
        blocks.append(ContentBlock(kind: .text, content: currentText))
        currentText = ""
    }

    private func inlineCodeSpan(in remaining: Substring) -> (content: String, endIndex: String.Index)? {
        let previousIsBacktick = index > input.startIndex
            && input[input.index(before: index)] == "`"

        guard
            remaining.hasPrefix("`"),
            !remaining.dropFirst().hasPrefix("`"),
            !previousIsBacktick else
        {
            return nil
        }

        let afterTick = remaining.dropFirst()
        guard let closingTick = afterTick.firstIndex(of: "`") else {
            return nil
        }

        let content = String(afterTick[afterTick.startIndex ..< closingTick])
        return (content, afterTick.index(after: closingTick))
    }
}

struct ParsedContent: Equatable {
    let blocks: [ContentBlock]
}

struct ContentBlock: Equatable {
    let kind: BlockKind
    let content: String
}

enum BlockKind: Equatable {
    case text
    case inlineCode
    case code(String)
}
