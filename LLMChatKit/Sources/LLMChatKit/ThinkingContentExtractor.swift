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

    public static func extractStructuredFallback(from reasoning: String) -> Result {
        if let heuristic = heuristicThinkingExtract(from: reasoning) {
            return heuristic
        }
        let extracted = extract(from: reasoning)
        if extracted.hasThinking || !extracted.mainContent.isEmpty {
            return extracted
        }
        return Result(thinking: "", mainContent: reasoning, hasThinking: false)
    }

    private static let thinkingStarters = [
        "thinking process:",
        "let me think",
        "step-by-step",
        "1.  **analyze",
        "1.  *analyze",
        "1. analyze"
    ]

    private static let strongAnswerMarkers = [
        "the answer is ",
        "the answer: ",
        "the answer should be ",
        "the result is ",
        "so, the answer",
        "therefore, the answer",
        "in conclusion,",
        "final answer",
        "**answer:**",
        "**answer is**"
    ]

    private static let numberedPrefixes = ["1.", "2.", "3.", "4.", "5."]

    private static func heuristicThinkingExtract(from content: String) -> Result? {
        let lines = content.components(separatedBy: "\n")
        guard lines.count > 3 else { return nil }

        let firstLines = lines.prefix(5).joined(separator: "\n").lowercased()
        guard thinkingStarters.contains(where: { firstLines.contains($0) }) else {
            return nil
        }

        for index in lines.indices.reversed() {
            if let split = splitHeuristicAnswer(lines: lines, at: index) {
                return split
            }
        }
        return nil
    }

    private static func splitHeuristicAnswer(lines: [String], at index: Int) -> Result? {
        let lower = lines[index].trimmingCharacters(in: .whitespaces).lowercased()
        guard
            !numberedPrefixes.contains(where: { lower.hasPrefix($0) }),
            strongAnswerMarkers.contains(where: { lower.contains($0) }) else { return nil }

        let thinking = lines[..<index].joined(separator: "\n")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let main = lines[index...].joined(separator: "\n")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !main.isEmpty else { return nil }
        return Result(thinking: thinking, mainContent: main, hasThinking: true)
    }
}
