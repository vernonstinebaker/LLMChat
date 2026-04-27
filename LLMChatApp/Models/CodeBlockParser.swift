import Foundation

enum CodeBlockParser {
    static func parse(_ input: String) -> ParsedContent {
        guard !input.isEmpty else { return ParsedContent(blocks: []) }

        var blocks: [ContentBlock] = []
        var currentText = ""
        var inFencedBlock = false
        var fenceLanguage = ""
        var fenceContent = ""
        var index = input.startIndex

        while index < input.endIndex {
            let remaining = input[index...]

            if !inFencedBlock, remaining.hasPrefix("```") {
                if !currentText.isEmpty {
                    blocks.append(ContentBlock(kind: .text, content: currentText))
                    currentText = ""
                }

                let afterFence = remaining.dropFirst(3)
                let newlineIndex = afterFence.firstIndex(of: "\n") ?? afterFence.endIndex
                fenceLanguage = String(afterFence[afterFence.startIndex ..< newlineIndex])
                    .trimmingCharacters(in: .whitespaces)
                inFencedBlock = true
                fenceContent = ""

                if newlineIndex == afterFence.endIndex {
                    blocks.append(ContentBlock(kind: .code(fenceLanguage), content: ""))
                    return ParsedContent(blocks: blocks)
                }

                index = afterFence.index(after: newlineIndex)
                continue
            }

            if inFencedBlock, remaining.hasPrefix("```") {
                blocks.append(ContentBlock(
                    kind: .code(fenceLanguage),
                    content: fenceContent.trimmingCharacters(in: .newlines)
                ))
                inFencedBlock = false
                fenceLanguage = ""
                fenceContent = ""
                index = input.index(index, offsetBy: 3)
                continue
            }

            if inFencedBlock {
                fenceContent.append(remaining.first!)
            } else {
                let previousCharacterIsBacktick = index > input.startIndex
                    && input[input.index(before: index)] == "`"

                if remaining.hasPrefix("`"), !remaining.dropFirst().hasPrefix("`"), !previousCharacterIsBacktick {
                    let afterTick = remaining.dropFirst()
                    if let closingTick = afterTick.firstIndex(of: "`") {
                        if !currentText.isEmpty {
                            blocks.append(ContentBlock(kind: .text, content: currentText))
                            currentText = ""
                        }

                        let inlineContent = String(afterTick[afterTick.startIndex ..< closingTick])
                        blocks.append(ContentBlock(kind: .inlineCode, content: inlineContent))
                        index = afterTick.index(after: closingTick)
                        continue
                    }
                }

                currentText.append(remaining.first!)
            }

            index = input.index(after: index)
        }

        if inFencedBlock {
            blocks.append(ContentBlock(
                kind: .code(fenceLanguage),
                content: fenceContent.trimmingCharacters(in: .newlines)
            ))
        } else if !currentText.isEmpty {
            blocks.append(ContentBlock(kind: .text, content: currentText))
        }

        return ParsedContent(blocks: blocks)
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
