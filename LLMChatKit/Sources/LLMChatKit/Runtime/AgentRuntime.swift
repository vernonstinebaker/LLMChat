import Foundation

private struct AgentTurnCapture {
    var bufferedEvents: [ChatRuntimeEvent] = []
    var assistantContent = ""
    var assistantReasoning = ""
    var toolCalls: [ToolCall] = []
    var errorMessage: String?

    mutating func absorb(_ event: ChatRuntimeEvent) {
        switch event {
        case let .reasoningDelta(reasoning):
            assistantReasoning += reasoning
            bufferedEvents.append(event)
        case let .contentDelta(content):
            assistantContent += content
            bufferedEvents.append(event)
        case let .toolCalls(calls):
            toolCalls.append(contentsOf: calls)
        case .usage:
            bufferedEvents.append(event)
        case let .error(message):
            errorMessage = message
        case .toolResult:
            break
        }
    }
}

public struct AgentRuntime: ChatRuntime {
    public static let narratedToolRepairPrompt = [
        "You said you would use a tool. Do not describe the plan again.",
        "If a tool is needed, call it now.",
        "Otherwise answer directly without mentioning tool use."
    ].joined(separator: " ")

    public let base: any ChatProvider
    public let toolCatalog: any ToolCatalog
    public let toolExecutor: any ToolExecutor
    public let maxIterations: Int

    public init(
        base: any ChatProvider,
        toolCatalog: any ToolCatalog,
        toolExecutor: any ToolExecutor,
        maxIterations: Int = 10
    ) {
        self.base = base
        self.toolCatalog = toolCatalog
        self.toolExecutor = toolExecutor
        self.maxIterations = maxIterations
    }

    public func stream(_ request: ChatCompletionRequest) -> AsyncThrowingStream<ChatRuntimeEvent, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    try await runStream(request, continuation: continuation)
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }

            continuation.onTermination = { _ in
                task.cancel()
            }
        }
    }

    private func runStream(
        _ request: ChatCompletionRequest,
        continuation: AsyncThrowingStream<ChatRuntimeEvent, Error>.Continuation
    ) async throws {
        let availableTools = try await toolCatalog.listTools()
        if availableTools.isEmpty {
            try await forwardDirectStream(request, continuation: continuation)
            return
        }

        var messages = request.messages
        var hasAttemptedNarratedToolRepair = false

        for _ in 0 ..< maxIterations {
            if Task.isCancelled { break }
            let capture = try await captureTurn(request: request, messages: messages, tools: availableTools)
            if Task.isCancelled { break }

            if let errorMessage = capture.errorMessage {
                yieldAll(capture.bufferedEvents, to: continuation)
                continuation.yield(.error(errorMessage))
                return
            }

            if capture.toolCalls.isEmpty {
                let trimmed = capture.assistantContent.trimmingCharacters(in: .whitespacesAndNewlines)
                if
                    !hasAttemptedNarratedToolRepair,
                    Self.looksLikeNarratedToolPlan(trimmed, knownTools: availableTools)
                {
                    hasAttemptedNarratedToolRepair = true
                    messages.append(ChatMessage(
                        role: ChatMessageRole.user.rawValue,
                        content: Self.narratedToolRepairPrompt
                    ))
                    continue
                }
                yieldAll(capture.bufferedEvents, to: continuation)
                return
            }

            try await handleToolTurn(capture: capture, messages: &messages, continuation: continuation)
            hasAttemptedNarratedToolRepair = false
        }
    }

    private func forwardDirectStream(
        _ request: ChatCompletionRequest,
        continuation: AsyncThrowingStream<ChatRuntimeEvent, Error>.Continuation
    ) async throws {
        for try await event in ProviderChatRuntime(provider: base).stream(request) {
            if Task.isCancelled { break }
            continuation.yield(event)
        }
    }

    private func captureTurn(
        request: ChatCompletionRequest,
        messages: [ChatMessage],
        tools: [ToolDefinition]
    ) async throws -> AgentTurnCapture {
        var updatedRequest = request
        updatedRequest.messages = messages
        updatedRequest.tools = tools

        var capture = AgentTurnCapture()
        for try await chunk in base.stream(updatedRequest) {
            if Task.isCancelled { break }
            for event in chunk.runtimeEvents {
                capture.absorb(event)
            }
            if capture.errorMessage != nil { break }
        }
        return capture
    }

    private func handleToolTurn(
        capture: AgentTurnCapture,
        messages: inout [ChatMessage],
        continuation: AsyncThrowingStream<ChatRuntimeEvent, Error>.Continuation
    ) async throws {
        for event in capture.bufferedEvents {
            if case .usage = event {
                continuation.yield(event)
            }
        }

        messages.append(ChatMessage(
            role: ChatMessageRole.assistant.rawValue,
            content: capture.assistantContent,
            reasoningContent: capture.assistantReasoning.isEmpty ? nil : capture.assistantReasoning,
            toolCalls: capture.toolCalls
        ))
        continuation.yield(.toolCalls(capture.toolCalls))

        for toolCall in capture.toolCalls {
            if Task.isCancelled { break }
            let result = try await toolExecutor.executeToolCall(toolCall)
            continuation.yield(.toolResult(toolCall, result))
            messages.append(ChatMessage(
                role: ChatMessageRole.tool.rawValue,
                content: result,
                toolCallId: toolCall.id,
                toolName: toolCall.name
            ))
        }
    }

    private func yieldAll(
        _ events: [ChatRuntimeEvent],
        to continuation: AsyncThrowingStream<ChatRuntimeEvent, Error>.Continuation
    ) {
        for event in events {
            continuation.yield(event)
        }
    }

    private static func looksLikeNarratedToolPlan(_ content: String, knownTools: [ToolDefinition]) -> Bool {
        guard !content.isEmpty else { return false }

        let lowercasedContent = content.lowercased()
        let narrationMarkers = [
            "i'll use",
            "i will use",
            "let me use",
            "i should use",
            "i need to use",
            "i can use",
            "using the"
        ]

        guard narrationMarkers.contains(where: { lowercasedContent.contains($0) }) else {
            return false
        }

        return knownTools.contains { tool in
            lowercasedContent.contains(tool.name.lowercased())
        }
    }
}
