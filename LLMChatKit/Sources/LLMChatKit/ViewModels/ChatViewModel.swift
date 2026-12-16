import Foundation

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

private struct ActiveStream {
    let id: UUID
    var task: Task<Void, Never>?
    var pendingUsage: TokenCount?
}

private enum StreamLifecycle {
    case idle
    case streaming(ActiveStream)

    var isStreaming: Bool {
        if case .streaming = self { return true }
        return false
    }

    var pendingUsage: TokenCount? {
        if case let .streaming(active) = self { return active.pendingUsage }
        return nil
    }

    func isActive(_ id: UUID) -> Bool {
        if case let .streaming(active) = self { return active.id == id }
        return false
    }

    mutating func cancel() {
        if case let .streaming(active) = self { active.task?.cancel() }
        self = .idle
    }
}

private struct StreamTurnBuffer {
    static let maxCharacters = 100_000
    var accumulated = ""
    var errorChunkReceived = false
    var hasAppendedToolTranscript = false
}

/// Drives the chat UI. `send(provider:)` accepts `any ChatProvider`, keeping
/// the ViewModel decoupled from concrete backends.
@MainActor
@Observable
public final class ChatViewModel {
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
    public var pendingAttachments: [MessageAttachment] = []
    public var onTurnEnd: (() -> Void)?
    public var streamingContent: String = ""
    public var streamingToolCalls: [ToolCall] = []
    public var tokenCount: TokenCount?
    public var lastError: String?
    public private(set) var usageByMessageID: [UUID: TokenCount] = [:]
    public var streamState = AssistantStreamState()

    public var isStreaming: Bool {
        get { lifecycle.isStreaming }
        set {
            if !newValue {
                lifecycle.cancel()
            } else if !lifecycle.isStreaming {
                lifecycle = .streaming(ActiveStream(id: UUID()))
            }
        }
    }

    private var lifecycle: StreamLifecycle = .idle

    public init() {}

    public var estimatedContextTokens: Int {
        var texts = systemPrompt.isEmpty ? [] : [systemPrompt]
        for message in messages {
            texts.append(message.content)
            if let reasoning = message.reasoningContent { texts.append(reasoning) }
        }
        if !inputText.isEmpty { texts.append(inputText) }
        return TokenEstimator.estimate(texts)
    }

    public func resetChatParameters() {
        systemPrompt = Self.defaultSystemPrompt
        temperature = Self.defaultTemperature
        maxTokens = Self.defaultMaxTokens
        includeReasoning = Self.defaultIncludeReasoning
    }

    public func clearConversation() {
        lifecycle.cancel()
        messages.removeAll()
        inputText = ""
        tokenCount = nil
        usageByMessageID = [:]
        lastError = nil
        resetStreamingBuffers()
    }

    public func loadModels(from models: [ModelInfo]) {
        guard
            let first = models.first,
            selectedModel.isEmpty || !models.contains(where: { $0.id == selectedModel }) else { return }
        selectedModel = first.id
    }

    public func loadMessages(_ messages: [ChatMessage], selectedModel: String? = nil) {
        clearConversation()
        self.messages = messages
        if let model = selectedModel, !model.isEmpty { self.selectedModel = model }
    }
}

// MARK: - Transcript Actions

public extension ChatViewModel {
    func stop() {
        let wasStreaming = isStreaming
        lifecycle.cancel()
        if let message = streamState.finalizedMessage() {
            messages.append(message)
        } else if streamState.isUsingStructuredReasoning || !streamState.rawMergedContent.isEmpty {
            if !Task.isCancelled { appendError("No response received from server.", errorText: "Empty stream") }
        } else if !streamingContent.isEmpty {
            messages.append(ChatMessage(role: .assistant, content: streamingContent))
        }
        resetStreamingBuffers()
        if wasStreaming { onTurnEnd?() }
    }

    func send(provider: any ChatProvider) {
        send(runtime: ProviderChatRuntime(provider: provider))
    }

    func editUserMessage(id: UUID, content: String, runtime: any ChatRuntime) {
        guard
            !isStreaming,
            let index = messages.firstIndex(where: { $0.id == id }),
            messages[index].messageRole == .user else { return }
        messages.removeSubrange(index...)
        inputText = content
        send(runtime: runtime)
    }

    func regenerateAssistantMessage(id: UUID, runtime: any ChatRuntime) {
        guard
            !isStreaming,
            let index = messages.firstIndex(where: { $0.id == id }),
            messages[index].messageRole == .assistant,
            let userIdx = messages[..<index].lastIndex(where: { $0.messageRole == .user }) else { return }
        inputText = messages[userIdx].content
        messages.removeSubrange(userIdx...)
        send(runtime: runtime)
    }

    func deleteMessage(id: UUID) {
        guard !isStreaming, let index = messages.firstIndex(where: { $0.id == id }) else { return }
        messages.removeSubrange(toolPairRange(around: index))
    }

    private func toolPairRange(around index: Int) -> Range<Int> {
        var lower = index
        var upper = messages.index(after: index)
        if messages[index].messageRole == .assistant, messages[index].toolCalls != nil {
            while upper < messages.endIndex, messages[upper].messageRole == .tool {
                upper = messages.index(after: upper)
            }
        } else if messages[index].messageRole == .tool {
            while lower > messages.startIndex {
                let prev = messages.index(before: lower)
                guard messages[prev].messageRole == .assistant, messages[prev].toolCalls != nil else { break }
                lower = prev
            }
        }
        return lower ..< upper
    }
}

// MARK: - Streaming Execution

extension ChatViewModel {
    public func send(runtime: any ChatRuntime) {
        guard
            !inputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
            !selectedModel.isEmpty,
            !isStreaming else { return }

        let request = prepareOutgoingRequest()
        let streamID = UUID()
        let task = Task { @MainActor [weak self, streamID] in
            guard let self else { return }
            await runStream(runtime: runtime, request: request, streamID: streamID)
        }
        lifecycle = .streaming(ActiveStream(id: streamID, task: task))
    }

    private func prepareOutgoingRequest() -> ChatCompletionRequest {
        messages.append(ChatMessage(
            role: .user,
            content: inputText,
            attachments: pendingAttachments.isEmpty ? nil : pendingAttachments
        ))
        inputText = ""
        pendingAttachments = []
        tokenCount = nil
        lastError = nil
        resetStreamingBuffers()

        var requestMessages = systemPrompt.isEmpty ? [] : [ChatMessage(role: .system, content: systemPrompt)]
        requestMessages.append(contentsOf: messages)
        return ChatCompletionRequest(
            model: selectedModel,
            messages: requestMessages,
            maxTokens: maxTokens,
            temperature: temperature,
            stream: true,
            includeReasoning: includeReasoning
        )
    }

    private func runStream(runtime: any ChatRuntime, request: ChatCompletionRequest, streamID: UUID) async {
        var buffer = StreamTurnBuffer()
        do {
            for try await event in runtime.stream(request) {
                if Task.isCancelled || !lifecycle.isActive(streamID) { break }
                if !handleRuntimeEvent(event, buffer: &buffer) { break }
            }
            guard lifecycle.isActive(streamID) else { return }
            if !buffer.errorChunkReceived { finalizeCompletedTurn(accumulated: buffer.accumulated) }
        } catch {
            guard lifecycle.isActive(streamID) else { return }
            if !(error is CancellationError) { appendError(error.localizedDescription) }
        }
        finishActiveStream(streamID: streamID)
    }

    private func handleRuntimeEvent(_ event: ChatRuntimeEvent, buffer: inout StreamTurnBuffer) -> Bool {
        switch event {
        case let .reasoningDelta(reasoning):
            guard !reasoning.isEmpty else { return true }
            streamState.appendReasoning(reasoning)
            streamingContent = streamState.reasoning
        case let .contentDelta(content):
            applyContentDelta(content, buffer: &buffer)
        case let .usage(usage):
            let tokens = TokenCount(
                prompt: usage.promptTokens,
                completion: usage.completionTokens,
                total: usage.totalTokens
            )
            tokenCount = tokens
            recordUsage(tokens)
        case let .toolCalls(toolCalls):
            applyToolCalls(toolCalls, buffer: &buffer)
        case let .toolResult(toolCall, result):
            messages.append(ChatMessage(role: .tool, content: result, toolCallId: toolCall.id, toolName: toolCall.name))
        case let .error(errMsg):
            resetStreamingBuffers()
            appendError(errMsg)
            buffer.errorChunkReceived = true
            return false
        }
        return true
    }

    private func applyContentDelta(_ content: String, buffer: inout StreamTurnBuffer) {
        guard !content.isEmpty else { return }
        streamingToolCalls = []
        if buffer.accumulated.count < StreamTurnBuffer.maxCharacters { buffer.accumulated += content }
        streamState.appendContent(content, maxRawLength: StreamTurnBuffer.maxCharacters)
        streamingContent = streamState.isUsingStructuredReasoning ? streamState.content : buffer.accumulated
    }

    private func applyToolCalls(_ toolCalls: [ToolCall], buffer: inout StreamTurnBuffer) {
        guard !toolCalls.isEmpty else { return }
        if !buffer.hasAppendedToolTranscript {
            messages.append(ChatMessage(role: .assistant, content: "", toolCalls: toolCalls))
            buffer.hasAppendedToolTranscript = true
        }
        streamingToolCalls = toolCalls
        streamingContent = ""
    }

    private func recordUsage(_ tokens: TokenCount) {
        if let lastAssistant = messages.last(where: { $0.messageRole == .assistant }) {
            usageByMessageID[lastAssistant.id] = tokens
        }
        if case var .streaming(active) = lifecycle {
            active.pendingUsage = tokens
            lifecycle = .streaming(active)
        }
    }

    private func finishActiveStream(streamID: UUID) {
        guard lifecycle.isActive(streamID) else { return }
        if
            let usage = lifecycle.pendingUsage,
            let lastAssistant = messages.last(where: { $0.messageRole == .assistant })
        {
            usageByMessageID[lastAssistant.id] = usage
        }
        lifecycle = .idle
        resetStreamingBuffers()
        onTurnEnd?()
    }

    private func finalizeCompletedTurn(accumulated: String) {
        if !streamState.isUsingStructuredReasoning { streamingContent = accumulated }
        if let message = streamState.finalizedMessage() {
            messages.append(message)
        } else if !Task.isCancelled {
            appendError("No response received from server.", errorText: "Empty stream")
        }
    }

    private func appendError(_ message: String, errorText: String? = nil) {
        messages.append(ChatMessage(role: .assistant, content: "⚠️ \(message)"))
        lastError = errorText ?? message
    }

    private func resetStreamingBuffers() {
        streamingContent = ""
        streamingToolCalls = []
        streamState.reset()
    }
}
