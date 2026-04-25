import Foundation

// MARK: - Chat Stream Chunk

/// A single parsed delta emitted by a streaming chat provider.
///
/// The provider handles all SSE framing and JSON decoding; the
/// ViewModel only ever sees these already-parsed values.
public struct ChatStreamChunk: Sendable {
    /// New reasoning/thinking text in this chunk, if any.
    public let deltaReasoning: String?
    /// New response text in this chunk, if any.
    public let deltaContent: String?
    /// Final token usage, included in the last chunk by some providers.
    public let usage: ChatUsage?
    /// A server-reported error message that should be surfaced to the user.
    public let errorMessage: String?
    /// Completed tool calls requested by the model.
    ///
    /// Providers accumulate partial deltas internally and emit a single chunk
    /// with the full list when all arguments are finalised. Runtime wrappers
    /// such as `AgentRuntime` watch for this field to trigger the tool loop.
    public let toolCalls: [ToolCall]?
    /// The reason the model stopped generating tokens (e.g. `"stop"`, `"tool_calls"`).
    public let finishReason: String?

    public init(
        deltaReasoning: String? = nil,
        deltaContent: String? = nil,
        usage: ChatUsage? = nil,
        errorMessage: String? = nil,
        toolCalls: [ToolCall]? = nil,
        finishReason: String? = nil
    ) {
        self.deltaReasoning = deltaReasoning
        self.deltaContent = deltaContent
        self.usage = usage
        self.errorMessage = errorMessage
        self.toolCalls = toolCalls
        self.finishReason = finishReason
    }
}

// MARK: - Chat Usage

public struct ChatUsage: Sendable, Equatable {
    public let promptTokens: Int
    public let completionTokens: Int
    public let totalTokens: Int

    public init(promptTokens: Int, completionTokens: Int, totalTokens: Int) {
        self.promptTokens = promptTokens
        self.completionTokens = completionTokens
        self.totalTokens = totalTokens
    }
}

// MARK: - Chat Provider Protocol

/// The central abstraction for all LLM backends.
///
/// Implementations must be `Sendable` (they cross actor boundaries when used
/// from `ChatViewModel`) and must produce an `AsyncThrowingStream` of
/// `ChatStreamChunk` values.  All SSE parsing and JSON decoding is the
/// provider's responsibility — the ViewModel never touches raw wire bytes.
public protocol ChatProvider: Sendable {
    /// Start a streaming chat completion.
    ///
    /// - Parameter request: The fully-formed request (model, messages, etc.).
    /// - Returns: An `AsyncThrowingStream` that yields one `ChatStreamChunk`
    ///   per SSE data event until the stream is done.
    func stream(_ request: ChatCompletionRequest) -> AsyncThrowingStream<ChatStreamChunk, Error>
}
