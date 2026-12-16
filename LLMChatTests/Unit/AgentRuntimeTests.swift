@testable import LLMChatKit
import XCTest

final class AgentRuntimeTests: XCTestCase {
    private enum TestError: Error {
        case boom
    }

    private final class MockProvider: ChatProvider, @unchecked Sendable {
        enum Step {
            case chunks([ChatStreamChunk])
            case error(Error)
        }

        private let lock = NSLock()
        private let steps: [Step]
        private var currentStep = 0
        private var storedRequests: [ChatCompletionRequest] = []

        init(steps: [Step]) {
            self.steps = steps
        }

        var requests: [ChatCompletionRequest] {
            lock.withLock { storedRequests }
        }

        var callCount: Int {
            lock.withLock { storedRequests.count }
        }

        func stream(_ request: ChatCompletionRequest) -> AsyncThrowingStream<ChatStreamChunk, Error> {
            let step = lock.withLock { () -> Step in
                storedRequests.append(request)
                let selected = if currentStep < steps.count {
                    steps[currentStep]
                } else {
                    steps.last ?? .chunks([])
                }
                currentStep += 1
                return selected
            }

            return AsyncThrowingStream { continuation in
                switch step {
                case let .chunks(chunks):
                    for chunk in chunks {
                        continuation.yield(chunk)
                    }
                    continuation.finish()

                case let .error(error):
                    continuation.finish(throwing: error)
                }
            }
        }
    }

    private struct MockToolCatalog: ToolCatalog {
        let tools: [ToolDefinition]

        func listTools() async throws -> [ToolDefinition] {
            tools
        }
    }

    private final class MockToolExecutor: ToolExecutor, @unchecked Sendable {
        private let lock = NSLock()
        private var storedCalls: [ToolCall] = []
        private let handler: @Sendable (ToolCall) async throws -> String

        init(handler: @escaping @Sendable (ToolCall) async throws -> String) {
            self.handler = handler
        }

        convenience init(resultsByName: [String: String]) {
            self.init { toolCall in
                resultsByName[toolCall.name] ?? #"{"error":"Unhandled tool: \#(toolCall.name)"}"#
            }
        }

        var calls: [ToolCall] {
            lock.withLock { storedCalls }
        }

        func executeToolCall(_ toolCall: ToolCall) async throws -> String {
            lock.withLock {
                storedCalls.append(toolCall)
            }
            return try await handler(toolCall)
        }
    }

    private func makeRequest(messages: [ChatMessage] = [ChatMessage(role: "user", content: "Hello")])
        -> ChatCompletionRequest
    {
        ChatCompletionRequest(
            model: "test-model",
            messages: messages,
            maxTokens: 123,
            temperature: 0.4,
            stream: true,
            includeReasoning: true
        )
    }

    private func makeTool(name: String, description: String = "Tool") -> ToolDefinition {
        ToolDefinition(name: name, description: description, inputSchema: [:])
    }

    private func makeToolCall(id: String, name: String, argumentsJSON: String = "{}") -> ToolCall {
        ToolCall(id: id, name: name, argumentsJSON: argumentsJSON)
    }

    private func collectEvents(
        from runtime: any ChatRuntime,
        request: ChatCompletionRequest? = nil
    ) async throws -> [ChatRuntimeEvent] {
        var events: [ChatRuntimeEvent] = []
        for try await event in runtime.stream(request ?? makeRequest()) {
            events.append(event)
        }
        return events
    }

    func testFallsBackToSimplePathWhenNoToolsAvailable() async throws {
        let usage = ChatUsage(promptTokens: 10, completionTokens: 5, totalTokens: 15)
        let provider = MockProvider(steps: [
            .chunks([
                ChatStreamChunk(deltaReasoning: "Thinking..."),
                ChatStreamChunk(deltaContent: "Hello"),
                ChatStreamChunk(usage: usage)
            ])
        ])
        let runtime = AgentRuntime(
            base: provider,
            toolCatalog: MockToolCatalog(tools: []),
            toolExecutor: MockToolExecutor(resultsByName: [:]),
            maxIterations: 3
        )

        let events = try await collectEvents(from: runtime)

        XCTAssertEqual(events, [
            .reasoningDelta("Thinking..."),
            .contentDelta("Hello"),
            .usage(usage)
        ])
        XCTAssertEqual(provider.callCount, 1)
    }

    func testExecutesSingleToolCallAndContinuesConversation() async throws {
        let tool = makeTool(name: "get_weather")
        let toolCall = makeToolCall(id: "call_1", name: "get_weather")
        let provider = MockProvider(steps: [
            .chunks([ChatStreamChunk(toolCalls: [toolCall], finishReason: "tool_calls")]),
            .chunks([ChatStreamChunk(deltaContent: "The weather is Sunny")])
        ])
        let executor = MockToolExecutor(resultsByName: ["get_weather": "Sunny"])
        let runtime = AgentRuntime(
            base: provider,
            toolCatalog: MockToolCatalog(tools: [tool]),
            toolExecutor: executor,
            maxIterations: 3
        )

        let events = try await collectEvents(from: runtime)

        XCTAssertEqual(events, [
            .toolCalls([toolCall]),
            .toolResult(toolCall, "Sunny"),
            .contentDelta("The weather is Sunny")
        ])
        XCTAssertEqual(executor.calls, [toolCall])
        XCTAssertEqual(provider.callCount, 2)
    }

    func testExecutesMultipleToolCallsInOneTurn() async throws {
        let weatherTool = makeTool(name: "get_weather")
        let searchTool = makeTool(name: "search")
        let weatherCall = makeToolCall(id: "call_1", name: "get_weather")
        let searchCall = makeToolCall(id: "call_2", name: "search")
        let provider = MockProvider(steps: [
            .chunks([ChatStreamChunk(toolCalls: [weatherCall, searchCall], finishReason: "tool_calls")]),
            .chunks([ChatStreamChunk(deltaContent: "Done")])
        ])
        let executor = MockToolExecutor(resultsByName: [
            "get_weather": "Sunny",
            "search": "Result"
        ])
        let runtime = AgentRuntime(
            base: provider,
            toolCatalog: MockToolCatalog(tools: [weatherTool, searchTool]),
            toolExecutor: executor,
            maxIterations: 3
        )

        let events = try await collectEvents(from: runtime)

        XCTAssertEqual(events, [
            .toolCalls([weatherCall, searchCall]),
            .toolResult(weatherCall, "Sunny"),
            .toolResult(searchCall, "Result"),
            .contentDelta("Done")
        ])
        XCTAssertEqual(executor.calls, [weatherCall, searchCall])
    }

    func testEmitsToolCallEventBeforeFinalAnswer() async throws {
        let tool = makeTool(name: "get_weather")
        let toolCall = makeToolCall(id: "call_1", name: "get_weather")
        let provider = MockProvider(steps: [
            .chunks([ChatStreamChunk(toolCalls: [toolCall], finishReason: "tool_calls")]),
            .chunks([ChatStreamChunk(deltaContent: "The weather is Sunny")])
        ])
        let runtime = AgentRuntime(
            base: provider,
            toolCatalog: MockToolCatalog(tools: [tool]),
            toolExecutor: MockToolExecutor(resultsByName: ["get_weather": "Sunny"]),
            maxIterations: 3
        )

        let events = try await collectEvents(from: runtime)

        XCTAssertEqual(events.first, .toolCalls([toolCall]))
        XCTAssertEqual(events.last, .contentDelta("The weather is Sunny"))
    }

    func testAppendsAssistantToolCallMessageToTranscript() async throws {
        let tool = makeTool(name: "get_weather")
        let toolCall = makeToolCall(id: "call_1", name: "get_weather")
        let provider = MockProvider(steps: [
            .chunks([
                ChatStreamChunk(deltaReasoning: "Thinking..."),
                ChatStreamChunk(deltaContent: "Let me check."),
                ChatStreamChunk(toolCalls: [toolCall], finishReason: "tool_calls")
            ]),
            .chunks([ChatStreamChunk(deltaContent: "It is Sunny")])
        ])
        let runtime = AgentRuntime(
            base: provider,
            toolCatalog: MockToolCatalog(tools: [tool]),
            toolExecutor: MockToolExecutor(resultsByName: ["get_weather": "Sunny"]),
            maxIterations: 3
        )

        _ = try await collectEvents(from: runtime)

        XCTAssertEqual(provider.callCount, 2)
        let secondRequest = try XCTUnwrap(provider.requests.dropFirst().first)
        let assistantMessage = secondRequest.messages[1]
        XCTAssertEqual(assistantMessage.role, "assistant")
        XCTAssertEqual(assistantMessage.content, "Let me check.")
        XCTAssertEqual(assistantMessage.reasoningContent, "Thinking...")
        XCTAssertEqual(assistantMessage.toolCalls, [toolCall])
    }

    func testAppendsToolResultMessageWithToolCallIDAndToolName() async throws {
        let tool = makeTool(name: "get_weather")
        let toolCall = makeToolCall(id: "call_1", name: "get_weather")
        let provider = MockProvider(steps: [
            .chunks([ChatStreamChunk(toolCalls: [toolCall], finishReason: "tool_calls")]),
            .chunks([ChatStreamChunk(deltaContent: "It is Sunny")])
        ])
        let runtime = AgentRuntime(
            base: provider,
            toolCatalog: MockToolCatalog(tools: [tool]),
            toolExecutor: MockToolExecutor(resultsByName: ["get_weather": "Sunny"]),
            maxIterations: 3
        )

        _ = try await collectEvents(from: runtime)

        let secondRequest = try XCTUnwrap(provider.requests.dropFirst().first)
        let toolMessage = secondRequest.messages[2]
        XCTAssertEqual(toolMessage.role, "tool")
        XCTAssertEqual(toolMessage.content, "Sunny")
        XCTAssertEqual(toolMessage.toolCallId, "call_1")
        XCTAssertEqual(toolMessage.toolName, "get_weather")
    }

    func testSuppressesAssistantNarrationWhenTurnEndsInToolCalls() async throws {
        let tool = makeTool(name: "get_weather")
        let toolCall = makeToolCall(id: "call_1", name: "get_weather")
        let provider = MockProvider(steps: [
            .chunks([
                ChatStreamChunk(deltaReasoning: "Thinking..."),
                ChatStreamChunk(deltaContent: "Let me check."),
                ChatStreamChunk(toolCalls: [toolCall], finishReason: "tool_calls")
            ]),
            .chunks([ChatStreamChunk(deltaContent: "It is Sunny")])
        ])
        let runtime = AgentRuntime(
            base: provider,
            toolCatalog: MockToolCatalog(tools: [tool]),
            toolExecutor: MockToolExecutor(resultsByName: ["get_weather": "Sunny"]),
            maxIterations: 3
        )

        let events = try await collectEvents(from: runtime)
        let content = events.compactMap { event -> String? in
            guard case let .contentDelta(text) = event else { return nil }
            return text
        }
        let reasoning = events.compactMap { event -> String? in
            guard case let .reasoningDelta(text) = event else { return nil }
            return text
        }

        XCTAssertFalse(content.contains("Let me check."))
        XCTAssertFalse(reasoning.contains("Thinking..."))
        XCTAssertFalse(content.contains("Calling tool: get_weather"))
        XCTAssertTrue(content.contains("It is Sunny"))
    }

    func testUnknownToolCallCompletesWithErrorMessageResult() async throws {
        let unknownCall = makeToolCall(id: "call_1", name: "unknown_tool")
        let provider = MockProvider(steps: [
            .chunks([ChatStreamChunk(toolCalls: [unknownCall], finishReason: "tool_calls")]),
            .chunks([ChatStreamChunk(deltaContent: "done")])
        ])
        let executor = MockToolExecutor(resultsByName: [:])
        let runtime = AgentRuntime(
            base: provider,
            toolCatalog: MockToolCatalog(tools: [makeTool(name: "different_tool")]),
            toolExecutor: executor,
            maxIterations: 3
        )

        let events = try await collectEvents(from: runtime)

        XCTAssertTrue(events.contains(.toolResult(unknownCall, #"{"error":"Unhandled tool: unknown_tool"}"#)))
        XCTAssertTrue(events.contains(.contentDelta("done")))
        XCTAssertEqual(provider.callCount, 2)
    }

    func testPassesThroughDirectAnswerWhenNoToolCallIsRequested() async throws {
        let tool = makeTool(name: "get_weather")
        let provider = MockProvider(steps: [
            .chunks([
                ChatStreamChunk(deltaReasoning: "Thinking..."),
                ChatStreamChunk(deltaContent: "Direct answer")
            ])
        ])
        let runtime = AgentRuntime(
            base: provider,
            toolCatalog: MockToolCatalog(tools: [tool]),
            toolExecutor: MockToolExecutor(resultsByName: [:]),
            maxIterations: 3
        )

        let events = try await collectEvents(from: runtime)

        XCTAssertEqual(events, [
            .reasoningDelta("Thinking..."),
            .contentDelta("Direct answer")
        ])
        XCTAssertEqual(provider.callCount, 1)
        XCTAssertEqual(provider.requests.first?.tools, [tool])
    }

    func testStopsAfterMaxIterations() async throws {
        let tool = makeTool(name: "loop_tool")
        let toolCall = makeToolCall(id: "call_1", name: "loop_tool")
        let provider = MockProvider(steps: [
            .chunks([ChatStreamChunk(toolCalls: [toolCall], finishReason: "tool_calls")])
        ])
        let executor = MockToolExecutor(resultsByName: ["loop_tool": "ok"])
        let runtime = AgentRuntime(
            base: provider,
            toolCatalog: MockToolCatalog(tools: [tool]),
            toolExecutor: executor,
            maxIterations: 2
        )

        let events = try await collectEvents(from: runtime)
        let statusEvents = events.compactMap { event -> String? in
            guard case let .contentDelta(text) = event else { return nil }
            return text
        }
        let toolEvents = events.compactMap { event -> [ToolCall]? in
            guard case let .toolCalls(calls) = event else { return nil }
            return calls
        }

        XCTAssertTrue(statusEvents.isEmpty)
        XCTAssertEqual(toolEvents, [[toolCall], [toolCall]])
        XCTAssertEqual(executor.calls.count, 2)
        XCTAssertEqual(provider.callCount, 2)
    }

    func testForwardsUsageEvents() async throws {
        let tool = makeTool(name: "get_weather")
        let toolCall = makeToolCall(id: "call_1", name: "get_weather")
        let firstUsage = ChatUsage(promptTokens: 10, completionTokens: 5, totalTokens: 15)
        let secondUsage = ChatUsage(promptTokens: 20, completionTokens: 8, totalTokens: 28)
        let provider = MockProvider(steps: [
            .chunks([
                ChatStreamChunk(usage: firstUsage),
                ChatStreamChunk(toolCalls: [toolCall], finishReason: "tool_calls")
            ]),
            .chunks([
                ChatStreamChunk(usage: secondUsage),
                ChatStreamChunk(deltaContent: "Done")
            ])
        ])
        let runtime = AgentRuntime(
            base: provider,
            toolCatalog: MockToolCatalog(tools: [tool]),
            toolExecutor: MockToolExecutor(resultsByName: ["get_weather": "Sunny"]),
            maxIterations: 3
        )

        let events = try await collectEvents(from: runtime)

        XCTAssertEqual(events, [
            .usage(firstUsage),
            .toolCalls([toolCall]),
            .toolResult(toolCall, "Sunny"),
            .usage(secondUsage),
            .contentDelta("Done")
        ])
    }

    func testRetriesWhenAssistantPromisesNamedToolWithoutCallingIt() async throws {
        let tool = makeTool(name: "get_weather")
        let toolCall = makeToolCall(id: "call_1", name: "get_weather")
        let provider = MockProvider(steps: [
            .chunks([ChatStreamChunk(deltaContent: "I'll use the get_weather tool to check that.")]),
            .chunks([ChatStreamChunk(toolCalls: [toolCall], finishReason: "tool_calls")]),
            .chunks([ChatStreamChunk(deltaContent: "The weather is Sunny")])
        ])
        let runtime = AgentRuntime(
            base: provider,
            toolCatalog: MockToolCatalog(tools: [tool]),
            toolExecutor: MockToolExecutor(resultsByName: ["get_weather": "Sunny"]),
            maxIterations: 5
        )

        let events = try await collectEvents(from: runtime)
        let content = events.compactMap { event -> String? in
            guard case let .contentDelta(text) = event else { return nil }
            return text
        }

        XCTAssertFalse(content.contains("I'll use the get_weather tool to check that."))
        XCTAssertFalse(content.contains("Calling tool: get_weather"))
        XCTAssertTrue(content.contains("The weather is Sunny"))
        XCTAssertTrue(events.contains(.toolCalls([toolCall])))
        XCTAssertEqual(provider.callCount, 3)

        let repairRequest = try XCTUnwrap(provider.requests.dropFirst().first)
        XCTAssertEqual(repairRequest.messages.last?.role, "user")
        XCTAssertEqual(repairRequest.messages.last?.content, AgentRuntime.narratedToolRepairPrompt)
    }

    func testDoesNotRetryWhenAssistantAnswersDirectly() async throws {
        let tool = makeTool(name: "get_weather")
        let provider = MockProvider(steps: [
            .chunks([ChatStreamChunk(deltaContent: "Reddit is buzzing about the meme.")])
        ])
        let runtime = AgentRuntime(
            base: provider,
            toolCatalog: MockToolCatalog(tools: [tool]),
            toolExecutor: MockToolExecutor(resultsByName: [:]),
            maxIterations: 3
        )

        let events = try await collectEvents(from: runtime)

        XCTAssertEqual(events, [.contentDelta("Reddit is buzzing about the meme.")])
        XCTAssertEqual(provider.callCount, 1)
    }

    func testNarratedRepairTextDoesNotAppearInOutput() async throws {
        let tool = makeTool(name: "get_weather")
        let provider = MockProvider(steps: [
            .chunks([ChatStreamChunk(deltaContent: "I'll use the get_weather tool to check that.")]),
            .chunks([ChatStreamChunk(deltaContent: "Direct answer after retry")])
        ])
        let runtime = AgentRuntime(
            base: provider,
            toolCatalog: MockToolCatalog(tools: [tool]),
            toolExecutor: MockToolExecutor(resultsByName: [:]),
            maxIterations: 3
        )

        let events = try await collectEvents(from: runtime)
        let content = events.compactMap { event -> String? in
            guard case let .contentDelta(text) = event else { return nil }
            return text
        }

        XCTAssertFalse(content.contains("I'll use the get_weather tool to check that."))
        XCTAssertFalse(content.contains(AgentRuntime.narratedToolRepairPrompt))
        XCTAssertEqual(content, ["Direct answer after retry"])
    }

    func testRealToolCallDoesNotTriggerRepairRetry() async throws {
        let tool = makeTool(name: "get_weather")
        let toolCall = makeToolCall(id: "call_1", name: "get_weather")
        let provider = MockProvider(steps: [
            .chunks([ChatStreamChunk(toolCalls: [toolCall], finishReason: "tool_calls")]),
            .chunks([ChatStreamChunk(deltaContent: "The weather is Sunny")])
        ])
        let runtime = AgentRuntime(
            base: provider,
            toolCatalog: MockToolCatalog(tools: [tool]),
            toolExecutor: MockToolExecutor(resultsByName: ["get_weather": "Sunny"]),
            maxIterations: 3
        )

        _ = try await collectEvents(from: runtime)

        XCTAssertEqual(provider.callCount, 2)
        XCTAssertFalse(provider.requests.contains {
            $0.messages.last?.content == AgentRuntime.narratedToolRepairPrompt
        })
    }

    func testPropagatesProviderThrownError() async throws {
        let tool = makeTool(name: "get_weather")
        let provider = MockProvider(steps: [.error(TestError.boom)])
        let runtime = AgentRuntime(
            base: provider,
            toolCatalog: MockToolCatalog(tools: [tool]),
            toolExecutor: MockToolExecutor(resultsByName: [:]),
            maxIterations: 3
        )

        do {
            _ = try await collectEvents(from: runtime)
            XCTFail("Expected stream to throw")
        } catch TestError.boom {
            XCTAssertTrue(true)
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    func testCancellationStopsLoop() async {
        let started = expectation(description: "executor started")
        let cancelled = expectation(description: "executor cancelled")

        let tool = makeTool(name: "get_weather")
        let toolCall = makeToolCall(id: "call_1", name: "get_weather")
        let provider = MockProvider(steps: [
            .chunks([ChatStreamChunk(toolCalls: [toolCall], finishReason: "tool_calls")])
        ])
        let executor = MockToolExecutor { _ in
            started.fulfill()
            do {
                try await Task.sleep(nanoseconds: 60_000_000_000)
                return "late result"
            } catch {
                cancelled.fulfill()
                throw error
            }
        }
        let runtime = AgentRuntime(
            base: provider,
            toolCatalog: MockToolCatalog(tools: [tool]),
            toolExecutor: executor,
            maxIterations: 3
        )
        let request = makeRequest()

        let consumer = Task {
            do {
                for try await _ in runtime.stream(request) {}
            } catch {}
        }

        await fulfillment(of: [started], timeout: 1)
        consumer.cancel()
        await fulfillment(of: [cancelled], timeout: 1)
        _ = await consumer.result
    }

    func testChatStreamChunkRuntimeEventsUnpacksInOrderAndSkipsEmptyFields() {
        let toolCall = makeToolCall(id: "call_1", name: "get_weather")
        let usage = ChatUsage(promptTokens: 3, completionTokens: 4, totalTokens: 7)

        let fullChunk = ChatStreamChunk(
            deltaReasoning: "think",
            deltaContent: "say",
            usage: usage,
            errorMessage: "err",
            toolCalls: [toolCall],
            finishReason: "stop"
        )
        XCTAssertEqual(fullChunk.runtimeEvents, [
            .reasoningDelta("think"),
            .contentDelta("say"),
            .toolCalls([toolCall]),
            .usage(usage),
            .error("err")
        ])

        let emptyChunk = ChatStreamChunk(
            deltaReasoning: "",
            deltaContent: "",
            toolCalls: []
        )
        XCTAssertEqual(emptyChunk.runtimeEvents, [])
    }

    func testErrorChunkAfterBufferedContentFlushesBufferedEventsThenError() async throws {
        let tool = makeTool(name: "get_weather")
        let provider = MockProvider(steps: [
            .chunks([
                ChatStreamChunk(deltaReasoning: "step 1"),
                ChatStreamChunk(deltaContent: "partial"),
                ChatStreamChunk(errorMessage: "Rate limit")
            ])
        ])
        let runtime = AgentRuntime(
            base: provider,
            toolCatalog: MockToolCatalog(tools: [tool]),
            toolExecutor: MockToolExecutor(resultsByName: [:]),
            maxIterations: 3
        )

        let events = try await collectEvents(from: runtime)

        XCTAssertEqual(events, [
            .reasoningDelta("step 1"),
            .contentDelta("partial"),
            .error("Rate limit")
        ])
    }
}
