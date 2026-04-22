import Foundation

/// Tracks the in-progress state of an assistant reply during SSE streaming.
///
/// The ViewModel holds one of these and mutates it as chunks arrive; it is
/// reset to the default value both before a new send and after the stream
/// finalises.
public struct AssistantStreamState: Equatable, Sendable {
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
    public var isUsingStructuredReasoning: Bool = false

    public var hasReasoning: Bool {
        !reasoning.isEmpty
    }

    public init() {}

    public mutating func reset() {
        reasoning = ""
        content = ""
        rawMergedContent = ""
        isUsingStructuredReasoning = false
    }
}
