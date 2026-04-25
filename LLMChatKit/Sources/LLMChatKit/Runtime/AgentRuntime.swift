import Foundation

public struct AgentRuntime: ChatRuntime {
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
                    let availableTools = try await toolCatalog.listTools()
                    if availableTools.isEmpty {
                        for try await event in ProviderChatRuntime(provider: base).stream(request) {
                            if Task.isCancelled { break }
                            continuation.yield(event)
                        }
                        continuation.finish()
                        return
                    }

                    var messages = request.messages
                    var iteration = 0

                    outerLoop: while iteration < maxIterations {
                        if Task.isCancelled { break }
                        iteration += 1

                        var updatedRequest = request
                        updatedRequest.messages = messages
                        updatedRequest.tools = availableTools

                        var bufferedEvents: [ChatRuntimeEvent] = []
                        var assistantContent = ""
                        var assistantReasoning = ""
                        var toolCalls: [ToolCall] = []

                        for try await chunk in base.stream(updatedRequest) {
                            if Task.isCancelled { break outerLoop }

                            if let reasoning = chunk.deltaReasoning, !reasoning.isEmpty {
                                assistantReasoning += reasoning
                                bufferedEvents.append(.reasoningDelta(reasoning))
                            }

                            if let content = chunk.deltaContent, !content.isEmpty {
                                assistantContent += content
                                bufferedEvents.append(.contentDelta(content))
                            }

                            if let usage = chunk.usage {
                                bufferedEvents.append(.usage(usage))
                            }

                            if let errorMessage = chunk.errorMessage {
                                for event in bufferedEvents {
                                    continuation.yield(event)
                                }
                                continuation.yield(.error(errorMessage))
                                continuation.finish()
                                return
                            }

                            if let emittedToolCalls = chunk.toolCalls {
                                toolCalls.append(contentsOf: emittedToolCalls)
                            }
                        }

                        if Task.isCancelled { break }

                        if toolCalls.isEmpty {
                            for event in bufferedEvents {
                                continuation.yield(event)
                            }
                            break
                        }

                        for event in bufferedEvents {
                            if case .usage = event {
                                continuation.yield(event)
                            }
                        }

                        messages.append(ChatMessage(
                            role: "assistant",
                            content: assistantContent,
                            reasoningContent: assistantReasoning.isEmpty ? nil : assistantReasoning,
                            toolCalls: toolCalls
                        ))

                        for toolCall in toolCalls {
                            if Task.isCancelled { break outerLoop }

                            continuation.yield(.contentDelta("Calling tool: \(toolCall.name)"))

                            let result = try await toolExecutor.executeToolCall(toolCall)
                            messages.append(ChatMessage(
                                role: "tool",
                                content: result,
                                toolCallId: toolCall.id,
                                toolName: toolCall.name
                            ))
                        }
                    }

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
}
