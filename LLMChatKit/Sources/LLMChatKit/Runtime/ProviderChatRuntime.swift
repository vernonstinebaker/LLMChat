import Foundation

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
                        if let reasoning = chunk.deltaReasoning {
                            continuation.yield(.reasoningDelta(reasoning))
                        }
                        if let content = chunk.deltaContent {
                            continuation.yield(.contentDelta(content))
                        }
                        if let toolCalls = chunk.toolCalls, !toolCalls.isEmpty {
                            continuation.yield(.toolCalls(toolCalls))
                        }
                        if let usage = chunk.usage {
                            continuation.yield(.usage(usage))
                        }
                        if let errorMessage = chunk.errorMessage {
                            continuation.yield(.error(errorMessage))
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
