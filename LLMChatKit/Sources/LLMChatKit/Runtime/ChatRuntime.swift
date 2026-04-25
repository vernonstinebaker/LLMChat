import Foundation

public enum ChatRuntimeEvent: Sendable, Equatable {
    case reasoningDelta(String)
    case contentDelta(String)
    case usage(ChatUsage)
    case error(String)
}

public protocol ChatRuntime: Sendable {
    func stream(_ request: ChatCompletionRequest) -> AsyncThrowingStream<ChatRuntimeEvent, Error>
}
