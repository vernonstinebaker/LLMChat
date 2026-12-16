import Foundation

public enum ReasoningStreamMode: Equatable, Sendable {
    case compatibility
    case structured
}

/// Tracks the in-progress state of an assistant reply during SSE streaming.
public struct AssistantStreamState: Equatable, Sendable {
    /// Whether the stream uses explicit `reasoning_content` deltas or inline tags.
    public var mode: ReasoningStreamMode = .compatibility
    /// Accumulated reasoning/thinking text (from `reasoning_content` delta chunks).
    public var reasoning: String = ""
    /// Accumulated response text (from `content` delta chunks when structured
    /// reasoning is in use).
    public var content: String = ""
    /// All raw `content` delta text, regardless of ordering mode.
    /// Used by the compatibility (`<think>` tag) and inverted-ordering paths.
    public var rawMergedContent: String = ""

    /// `true` once the first `reasoning_content` delta has arrived, locking
    /// the ViewModel into the structured-reasoning branch.
    public var isUsingStructuredReasoning: Bool {
        get { mode == .structured }
        set { mode = newValue ? .structured : .compatibility }
    }

    public var hasReasoning: Bool {
        !reasoning.isEmpty
    }

    public init() {}

    public mutating func reset() {
        mode = .compatibility
        reasoning = ""
        content = ""
        rawMergedContent = ""
    }

    mutating func appendReasoning(_ delta: String) {
        mode = .structured
        reasoning += delta
    }

    mutating func appendContent(_ delta: String, maxRawLength: Int) {
        if rawMergedContent.count < maxRawLength {
            rawMergedContent += delta
        }
        if isUsingStructuredReasoning {
            content += delta
        }
    }

    func finalizedMessage() -> ChatMessage? {
        isUsingStructuredReasoning ? finalizedStructuredMessage() : finalizedCompatibilityMessage()
    }

    private func finalizedStructuredMessage() -> ChatMessage? {
        if !content.isEmpty {
            return ChatMessage(
                role: .assistant,
                content: content,
                reasoningContent: reasoning.isEmpty ? nil : reasoning
            )
        }
        if !rawMergedContent.isEmpty, hasReasoning {
            return ChatMessage(
                role: .assistant,
                content: reasoning.trimmingCharacters(in: .whitespacesAndNewlines),
                reasoningContent: rawMergedContent
            )
        }
        guard hasReasoning else { return nil }
        let extracted = ThinkingContentExtractor.extractStructuredFallback(from: reasoning)
        let thinking = extracted.hasThinking ? extracted.thinking : reasoning
        let body = extracted.hasThinking ? extracted.mainContent : ""
        return ChatMessage(role: .assistant, content: body, reasoningContent: thinking.isEmpty ? nil : thinking)
    }

    private func finalizedCompatibilityMessage() -> ChatMessage? {
        guard !rawMergedContent.isEmpty else { return nil }
        let extracted = ThinkingContentExtractor.extract(from: rawMergedContent)
        let message = ChatMessage(
            role: .assistant,
            content: extracted.hasThinking ? extracted.mainContent : rawMergedContent,
            reasoningContent: extracted.hasThinking ? extracted.thinking : nil
        )
        return (!message.content.isEmpty || message.reasoningContent != nil) ? message : nil
    }
}
