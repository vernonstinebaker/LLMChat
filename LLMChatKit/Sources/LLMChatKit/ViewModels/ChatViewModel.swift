import Foundation

// MARK: - Token Count

public struct TokenCount: Equatable, Sendable {
    public var prompt: Int
    public var completion: Int
    public var total: Int

    public init(prompt: Int, completion: Int, total: Int) {
        self.prompt = prompt
        self.completion = completion
        self.total = total
    }
}

// MARK: - Chat ViewModel

/// Drives the chat UI.
///
/// `send(provider:)` accepts `any ChatProvider` — never a concrete type — so
/// the ViewModel is decoupled from every backend implementation.
@MainActor
@Observable
public final class ChatViewModel {
    // MARK: - Published State

    public static let defaultSystemPrompt = "You are a helpful assistant."
    public static let defaultTemperature = 0.7
    public static let defaultMaxTokens = 8192
    public static let defaultIncludeReasoning = true

    public var selectedModel: String = ""
    public var systemPrompt: String = ChatViewModel.defaultSystemPrompt
    public var temperature: Double = ChatViewModel.defaultTemperature
    public var maxTokens: Int = ChatViewModel.defaultMaxTokens
    public var includeReasoning: Bool = ChatViewModel.defaultIncludeReasoning
    public var messages: [ChatMessage] = []
    public var inputText: String = ""
    /// Images attached in the composer; consumed by the next `send` and
    /// attached to the outgoing user message.
    public var pendingAttachments: [MessageAttachment] = []
    public var isStreaming: Bool = false
    /// Invoked on the MainActor when a turn finishes — completed, errored, or
    /// stopped — so the owner can persist the transcript. Fires at most once
    /// per turn.
    public var onTurnEnd: (() -> Void)?
    /// The text currently being streamed in the live bubble.
    public var streamingContent: String = ""
    public var streamingToolCalls: [ToolCall] = []
    public var tokenCount: TokenCount?
    public var lastError: String?
    /// Usage captured per assistant message, keyed by message id, so every
    /// turn's token counts can be persisted and aggregated.
    public private(set) var usageByMessageID: [UUID: TokenCount] = [:]
    private var pendingUsage: TokenCount?
    /// Structured streaming sub-state (reasoning mode detection).
    public var streamState = AssistantStreamState()

    // MARK: - Private

    private var streamingTask: Task<Void, Never>?
    private var activeStreamID = UUID()

    public init() {}

    /// Calibrated estimate of the tokens the next request would spend:
    /// system prompt plus the full transcript plus the pending draft.
    public var estimatedContextTokens: Int {
        var texts: [String] = []
        if !systemPrompt.isEmpty {
            texts.append(systemPrompt)
        }
        for message in messages {
            texts.append(message.content)
            if let reasoning = message.reasoningContent {
                texts.append(reasoning)
            }
        }
        if !inputText.isEmpty {
            texts.append(inputText)
        }
        return TokenEstimator.estimate(texts)
    }

    /// Restores the chat parameters to their defaults (used when switching to
    /// a conversation that has no persisted parameter overrides).
    public func resetChatParameters() {
        systemPrompt = Self.defaultSystemPrompt
        temperature = Self.defaultTemperature
        maxTokens = Self.defaultMaxTokens
        includeReasoning = Self.defaultIncludeReasoning
    }

    // MARK: - Stream ID Guard

    private func invalidateActiveStream() {
        activeStreamID = UUID()
    }

    private func isActiveStream(_ streamID: UUID) -> Bool {
        activeStreamID == streamID
    }

    // MARK: - Stop

    public func stop() {
        let wasStreaming = isStreaming
        invalidateActiveStream()
        streamingTask?.cancel()
        streamingTask = nil
        isStreaming = false

        if streamState.isUsingStructuredReasoning {
            finalizeStructuredMessage()
        } else if !streamState.rawMergedContent.isEmpty {
            finalizeCompatibilityMessage()
        } else if !streamingContent.isEmpty {
            let content = streamingContent
            streamingContent = ""
            messages.append(ChatMessage(role: "assistant", content: content))
        }
        streamingContent = ""
        streamingToolCalls = []
        streamState.reset()
        if wasStreaming {
            onTurnEnd?()
        }
    }

    // MARK: - Send

    /// Send the current `inputText` using `provider` and stream the reply.
    public func send(provider: any ChatProvider) {
        send(runtime: ProviderChatRuntime(provider: provider))
    }

    /// Replace a previously sent user message with `content`, drop everything
    /// after it (including any tool turns, keeping the transcript pair-safe),
    /// and resend using `runtime`.
    public func editUserMessage(id: UUID, content: String, runtime: any ChatRuntime) {
        guard !isStreaming else { return }
        guard
            let index = messages.firstIndex(where: { $0.id == id }),
            messages[index].role == "user" else { return }

        messages.removeSubrange(index...)
        inputText = content
        send(runtime: runtime)
    }

    /// Drop everything from the nearest preceding user turn through `id` and
    /// resend that turn using `runtime`.
    public func regenerateAssistantMessage(id: UUID, runtime: any ChatRuntime) {
        guard !isStreaming else { return }
        guard
            let index = messages.firstIndex(where: { $0.id == id }),
            messages[index].role == "assistant" else { return }
        guard let userIdx = messages[..<index].lastIndex(where: { $0.role == "user" }) else { return }

        let userContent = messages[userIdx].content
        messages.removeSubrange(userIdx...)
        inputText = userContent
        send(runtime: runtime)
    }

    /// Remove a single message. Deleting an assistant tool-call message also
    /// deletes its tool results, and deleting a tool result also deletes its
    /// assistant tool-call message, so the transcript never holds orphans.
    public func deleteMessage(id: UUID) {
        guard !isStreaming else { return }
        guard let index = messages.firstIndex(where: { $0.id == id }) else { return }

        var range = index ..< messages.index(after: index)
        if messages[index].role == "assistant", messages[index].toolCalls != nil {
            var cursor = messages.index(after: index)
            while cursor < messages.endIndex, messages[cursor].role == "tool" {
                range = range.lowerBound ..< messages.index(after: cursor)
                cursor = messages.index(after: cursor)
            }
        } else if messages[index].role == "tool" {
            var cursor = index
            while cursor > messages.startIndex {
                let previous = messages.index(before: cursor)
                if messages[previous].role == "assistant", messages[previous].toolCalls != nil {
                    range = previous ..< range.upperBound
                    cursor = previous
                } else {
                    break
                }
            }
        }
        messages.removeSubrange(range)
    }

    /// Send the current `inputText` using `runtime` and stream the reply.
    public func send(runtime: any ChatRuntime) {
        guard
            !inputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
            !selectedModel.isEmpty,
            !isStreaming else { return }

        let userMessage = ChatMessage(
            role: "user",
            content: inputText,
            attachments: pendingAttachments.isEmpty ? nil : pendingAttachments
        )
        messages.append(userMessage)
        inputText = ""
        pendingAttachments = []
        isStreaming = true
        streamingContent = ""
        streamingToolCalls = []
        tokenCount = nil
        lastError = nil
        streamState.reset()

        var requestMessages: [ChatMessage] = []
        if !systemPrompt.isEmpty {
            requestMessages.append(ChatMessage(role: "system", content: systemPrompt))
        }
        requestMessages.append(contentsOf: messages)

        let request = ChatCompletionRequest(
            model: selectedModel,
            messages: requestMessages,
            maxTokens: maxTokens,
            temperature: temperature,
            stream: true,
            includeReasoning: includeReasoning
        )

        let streamID = UUID()
        activeStreamID = streamID

        streamingTask = Task { @MainActor [weak self, streamID] in
            guard let self else { return }

            var accumulated = ""
            let maxAccumulated = 100_000
            var errorChunkReceived = false
            var hasAppendedToolTranscript = false

            do {
                eventLoop: for try await event in runtime.stream(request) {
                    if Task.isCancelled || !isActiveStream(streamID) {
                        break
                    }

                    guard isActiveStream(streamID) else { break }

                    switch event {
                    case let .reasoningDelta(reasoning) where !reasoning.isEmpty:
                        streamState.isUsingStructuredReasoning = true
                        streamState.reasoning += reasoning
                        streamingContent = streamState.reasoning

                    case let .contentDelta(content) where !content.isEmpty:
                        streamingToolCalls = []
                        if accumulated.count < maxAccumulated {
                            accumulated += content
                        }
                        if streamState.rawMergedContent.count < maxAccumulated {
                            streamState.rawMergedContent += content
                        }
                        if streamState.isUsingStructuredReasoning {
                            streamState.content += content
                            streamingContent = streamState.content
                        } else {
                            streamingContent = accumulated
                        }

                    case let .usage(usage):
                        let tokens = TokenCount(
                            prompt: usage.promptTokens,
                            completion: usage.completionTokens,
                            total: usage.totalTokens
                        )
                        tokenCount = tokens
                        recordUsage(tokens)

                    case let .toolCalls(toolCalls) where !toolCalls.isEmpty:
                        if !hasAppendedToolTranscript {
                            messages.append(ChatMessage(role: "assistant", content: "", toolCalls: toolCalls))
                            hasAppendedToolTranscript = true
                        }
                        streamingToolCalls = toolCalls
                        streamingContent = ""

                    case let .toolResult(toolCall, result):
                        messages.append(ChatMessage(
                            role: "tool",
                            content: result,
                            toolCallId: toolCall.id,
                            toolName: toolCall.name
                        ))

                    case let .error(errMsg):
                        guard isActiveStream(streamID) else { break }
                        streamingContent = ""
                        streamingToolCalls = []
                        streamState.reset()
                        messages.append(ChatMessage(role: "assistant", content: "⚠️ \(errMsg)"))
                        lastError = errMsg
                        errorChunkReceived = true
                        break eventLoop

                    default:
                        continue
                    }
                }

                guard isActiveStream(streamID) else { return }

                // Finalise the message (skip if error chunk already appended a message)
                if !errorChunkReceived {
                    if streamState.isUsingStructuredReasoning {
                        finalizeStructuredMessage()
                    } else {
                        streamingContent = accumulated
                        if !streamState.rawMergedContent.isEmpty {
                            finalizeCompatibilityMessage()
                        } else if !Task.isCancelled {
                            messages.append(ChatMessage(
                                role: "assistant",
                                content: "⚠️ No response received from server."
                            ))
                            lastError = "Empty stream"
                        }
                    }
                }
            } catch {
                guard isActiveStream(streamID) else { return }
                if !(error is CancellationError) {
                    messages.append(ChatMessage(
                        role: "assistant",
                        content: "⚠️ \(error.localizedDescription)"
                    ))
                    lastError = error.localizedDescription
                }
            }

            guard isActiveStream(streamID) else { return }
            if let usage = pendingUsage {
                if let lastAssistant = messages.last(where: { $0.role == "assistant" }) {
                    usageByMessageID[lastAssistant.id] = usage
                }
                pendingUsage = nil
            }
            streamingContent = ""
            streamingToolCalls = []
            isStreaming = false
            streamingTask = nil
            streamState.reset()
            onTurnEnd?()
        }
    }

    /// Attach usage to the newest assistant message already in the transcript;
    /// kept pending until finalisation when the reply is still streaming.
    private func recordUsage(_ tokens: TokenCount) {
        if let lastAssistant = messages.last(where: { $0.role == "assistant" }) {
            usageByMessageID[lastAssistant.id] = tokens
        }
        pendingUsage = tokens
    }

    // MARK: - Conversation Management

    public func clearConversation() {
        invalidateActiveStream()
        streamingTask?.cancel()
        streamingTask = nil
        messages.removeAll()
        inputText = ""
        streamingContent = ""
        streamingToolCalls = []
        tokenCount = nil
        usageByMessageID = [:]
        pendingUsage = nil
        lastError = nil
        isStreaming = false
        streamState.reset()
    }

    public func loadModels(from models: [ModelInfo]) {
        if
            let first = models.first,
            selectedModel.isEmpty || !models.contains(where: { $0.id == selectedModel })
        {
            selectedModel = first.id
        }
    }

    /// Replace the current conversation with `messages`, optionally switching `selectedModel`.
    ///
    /// Calls `clearConversation()` internally so any in-flight stream is cancelled first.
    public func loadMessages(_ messages: [ChatMessage], selectedModel: String? = nil) {
        clearConversation()
        self.messages = messages
        if let model = selectedModel, !model.isEmpty {
            self.selectedModel = model
        }
    }
}

// MARK: - Finalisation

extension ChatViewModel {
    // MARK: - Finalisation

    private func finalizeStructuredMessage() {
        if !streamState.content.isEmpty {
            // Normal case (e.g. Phi-4-mini-reasoning):
            // reasoning_content chunks = thinking, content chunks = response.
            messages.append(ChatMessage(
                role: "assistant",
                content: streamState.content,
                reasoningContent: streamState.reasoning.isEmpty ? nil : streamState.reasoning
            ))
        } else if !streamState.rawMergedContent.isEmpty, streamState.hasReasoning {
            // Inverted case (e.g. Qwen3.5):
            // content chunks = thinking chain (arrive before the flag is set →
            // land in rawMergedContent), single reasoning_content = actual answer.
            let responseText = streamState.reasoning.trimmingCharacters(in: .whitespacesAndNewlines)
            messages.append(ChatMessage(
                role: "assistant",
                content: responseText,
                reasoningContent: streamState.rawMergedContent.isEmpty ? nil : streamState.rawMergedContent
            ))
        } else if streamState.hasReasoning {
            // Reasoning-only case: only reasoning_content, zero content chunks.
            let extracted = extractStructuredFallback(from: streamState.reasoning)
            let thinkingToStore = extracted.hasThinking ? extracted.thinking : streamState.reasoning
            let contentToStore = extracted.hasThinking ? extracted.mainContent : ""
            messages.append(ChatMessage(
                role: "assistant",
                content: contentToStore,
                reasoningContent: thinkingToStore.isEmpty ? nil : thinkingToStore
            ))
        } else if !Task.isCancelled {
            messages.append(ChatMessage(
                role: "assistant",
                content: "⚠️ No response received from server."
            ))
            lastError = "Empty stream"
        }
    }

    private func finalizeCompatibilityMessage() {
        let extracted = ThinkingContentExtractor.extract(from: streamState.rawMergedContent)
        let message = ChatMessage(
            role: "assistant",
            content: extracted.hasThinking ? extracted.mainContent : streamState.rawMergedContent,
            reasoningContent: extracted.hasThinking ? extracted.thinking : nil
        )
        if !message.content.isEmpty || message.reasoningContent != nil {
            messages.append(message)
        } else if !Task.isCancelled {
            messages.append(ChatMessage(
                role: "assistant",
                content: "⚠️ No response received from server."
            ))
            lastError = "Empty stream"
        }
    }

    private func extractStructuredFallback(from reasoning: String) -> ThinkingContentExtractor.Result {
        if let heuristic = heuristicThinkingExtract(from: reasoning) {
            return heuristic
        }
        let extracted = ThinkingContentExtractor.extract(from: reasoning)
        if extracted.hasThinking || !extracted.mainContent.isEmpty {
            return extracted
        }
        return ThinkingContentExtractor.Result(thinking: "", mainContent: reasoning, hasThinking: false)
    }

    private func heuristicThinkingExtract(from content: String) -> ThinkingContentExtractor.Result? {
        let lines = content.components(separatedBy: "\n")
        guard lines.count > 3 else { return nil }

        let firstLines = lines.prefix(5).joined(separator: "\n").lowercased()
        let thinkingStarters = [
            "thinking process:",
            "let me think",
            "step-by-step",
            "1.  **analyze",
            "1.  *analyze",
            "1. analyze"
        ]
        guard thinkingStarters.contains(where: { firstLines.contains($0) }) else {
            return nil
        }

        let strongAnswerMarkers = [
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

        for i in stride(from: lines.count - 1, through: 0, by: -1) {
            let line = lines[i].trimmingCharacters(in: .whitespaces)
            let lower = line.lowercased()
            if
                lower.hasPrefix("1.") || lower.hasPrefix("2.") || lower.hasPrefix("3.") ||
                lower.hasPrefix("4.") || lower.hasPrefix("5.")
            {
                continue
            }
            if strongAnswerMarkers.contains(where: { lower.contains($0) }) {
                let thinking = lines[0 ..< i].joined(separator: "\n")
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                let main = lines[i...].joined(separator: "\n")
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                if !main.isEmpty {
                    return ThinkingContentExtractor.Result(
                        thinking: thinking,
                        mainContent: main,
                        hasThinking: true
                    )
                }
            }
        }
        return nil
    }
}
