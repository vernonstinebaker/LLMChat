import Foundation

/// Extracts a thinking/reasoning section from a raw assistant response.
///
/// Handles two formats:
/// 1. Standard `<think>...</think>response` — both tags present.
/// 2. Fallback `</think>...` only — backend bug where the opening tag was
///    split across SSE chunks and the accumulator missed it.
///
/// Everything else is returned unchanged as the main content.
public enum ThinkingContentExtractor {
    public struct Result: Equatable, Sendable {
        public let thinking: String
        public let mainContent: String
        public let hasThinking: Bool

        public init(thinking: String, mainContent: String, hasThinking: Bool) {
            self.thinking = thinking
            self.mainContent = mainContent
            self.hasThinking = hasThinking
        }
    }

    public static func extract(from content: String) -> Result {
        // Case 1: Both tags present
        if
            let start = content.range(of: "<think>"),
            let end = content.range(of: "</think>")
        {
            let thinking = String(content[start.upperBound ..< end.lowerBound])
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let main = String(content[end.upperBound...])
                .trimmingCharacters(in: .whitespacesAndNewlines)
            return Result(thinking: thinking, mainContent: main, hasThinking: true)
        }

        // Case 2: Only closing tag (opening tag split across chunks)
        if let end = content.range(of: "</think>") {
            let thinking = String(content[content.startIndex ..< end.lowerBound])
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let main = String(content[end.upperBound...])
                .trimmingCharacters(in: .whitespacesAndNewlines)
            return Result(thinking: thinking, mainContent: main, hasThinking: true)
        }

        // Case 3: No tags — everything is the response
        return Result(thinking: "", mainContent: content, hasThinking: false)
    }
}
