@testable import LLMChatKit
import XCTest

final class ProviderChatRuntimeTests: XCTestCase {
    private struct MockProvider: ChatProvider {
        let chunks: [ChatStreamChunk]

        func stream(_ request: ChatCompletionRequest) -> AsyncThrowingStream<ChatStreamChunk, Error> {
            AsyncThrowingStream { continuation in
                for chunk in chunks {
                    continuation.yield(chunk)
                }
                continuation.finish()
            }
        }
    }

    private func makeRequest() -> ChatCompletionRequest {
        ChatCompletionRequest(
            model: "test-model",
            messages: [ChatMessage(role: "user", content: "Hello")]
        )
    }

    private func collectEvents(from runtime: any ChatRuntime) async throws -> [ChatRuntimeEvent] {
        var events: [ChatRuntimeEvent] = []
        for try await event in runtime.stream(makeRequest()) {
            events.append(event)
        }
        return events
    }

    func testForwardsContentDeltasInOrder() async throws {
        let runtime = ProviderChatRuntime(provider: MockProvider(chunks: [
            ChatStreamChunk(deltaContent: "Hello"),
            ChatStreamChunk(deltaContent: " world")
        ]))

        let events = try await collectEvents(from: runtime)

        XCTAssertEqual(events, [
            .contentDelta("Hello"),
            .contentDelta(" world")
        ])
    }

    func testForwardsReasoningDeltasInOrder() async throws {
        let runtime = ProviderChatRuntime(provider: MockProvider(chunks: [
            ChatStreamChunk(deltaReasoning: "step 1"),
            ChatStreamChunk(deltaReasoning: " step 2")
        ]))

        let events = try await collectEvents(from: runtime)

        XCTAssertEqual(events, [
            .reasoningDelta("step 1"),
            .reasoningDelta(" step 2")
        ])
    }

    func testForwardsUsage() async throws {
        let usage = ChatUsage(promptTokens: 10, completionTokens: 5, totalTokens: 15)
        let runtime = ProviderChatRuntime(provider: MockProvider(chunks: [
            ChatStreamChunk(usage: usage)
        ]))

        let events = try await collectEvents(from: runtime)

        XCTAssertEqual(events, [.usage(usage)])
    }

    func testForwardsToolCalls() async throws {
        let toolCall = ToolCall(id: "call_1", name: "get_weather", argumentsJSON: "{}")
        let runtime = ProviderChatRuntime(provider: MockProvider(chunks: [
            ChatStreamChunk(toolCalls: [toolCall])
        ]))

        let events = try await collectEvents(from: runtime)

        XCTAssertEqual(events, [.toolCalls([toolCall])])
    }

    func testForwardsErrorChunkAsRuntimeErrorEvent() async throws {
        let runtime = ProviderChatRuntime(provider: MockProvider(chunks: [
            ChatStreamChunk(errorMessage: "Rate limit exceeded")
        ]))

        let events = try await collectEvents(from: runtime)

        XCTAssertEqual(events, [.error("Rate limit exceeded")])
    }

    func testForwardsMixedReasoningAndContentWithoutDroppingEither() async throws {
        let usage = ChatUsage(promptTokens: 4, completionTokens: 2, totalTokens: 6)
        let runtime = ProviderChatRuntime(provider: MockProvider(chunks: [
            ChatStreamChunk(deltaReasoning: "Thinking..."),
            ChatStreamChunk(deltaContent: "Answer"),
            ChatStreamChunk(usage: usage)
        ]))

        let events = try await collectEvents(from: runtime)

        XCTAssertEqual(events, [
            .reasoningDelta("Thinking..."),
            .contentDelta("Answer"),
            .usage(usage)
        ])
    }
}
