import Foundation

public extension ChatStreamChunk {
    var runtimeEvents: [ChatRuntimeEvent] {
        var events: [ChatRuntimeEvent] = []
        if let reasoning = deltaReasoning, !reasoning.isEmpty {
            events.append(.reasoningDelta(reasoning))
        }
        if let content = deltaContent, !content.isEmpty {
            events.append(.contentDelta(content))
        }
        if let toolCalls, !toolCalls.isEmpty {
            events.append(.toolCalls(toolCalls))
        }
        if let usage {
            events.append(.usage(usage))
        }
        if let errorMessage {
            events.append(.error(errorMessage))
        }
        return events
    }
}

public struct ProviderChatRuntime: ChatRuntime {
    public let provider: any ChatProvider

    public init(provider: any ChatProvider) {
        self.provider = provider
    }

    public func stream(_ request: ChatCompletionRequest) -> AsyncThrowingStream<ChatRuntimeEvent, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    for try await chunk in provider.stream(request) {
                        for event in chunk.runtimeEvents {
                            continuation.yield(event)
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
