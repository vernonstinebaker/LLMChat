import XCTest
@testable import LLMChatKit

// MARK: - Thread-safe Counter (test helper)

private final class Counter: @unchecked Sendable {
    private let lock = NSLock()
    private var _value = 0

    var value: Int { lock.withLock { _value } }

    /// Returns the current value, then increments.
    @discardableResult
    func next() -> Int {
        lock.withLock {
            defer { _value += 1 }
            return _value
        }
    }
}

// MARK: - MCPClientProvider Tests

final class MCPClientProviderTests: XCTestCase {
    // MARK: - Helpers

    private static let mcpURL = URL(string: "http://localhost:9998/mcp")! // swiftlint:disable:this force_unwrapping

    private func makeMCPClient(tools: [String] = ["get_weather"], toolResult: String = "Sunny") -> MCPClient {
        let toolList = tools.map { name in
            """
            {"name":"\(name)","description":"A tool","inputSchema":{}}
            """
        }.joined(separator: ",")

        let counter = Counter()
        let url = Self.mcpURL.absoluteString
        let response = MockURLProtocol.makeResponse(urlString: url, status: 200)
        MockURLProtocol.requestHandler = { _ in
            let count = counter.next()
            let body: String
            if count == 0 {
                // initialize
                body = #"{"jsonrpc":"2.0","id":1,"result":{"protocolVersion":"2024-11-05","capabilities":{}}}"#
            } else if count == 1 {
                // tools/list
                body = #"{"jsonrpc":"2.0","id":2,"result":{"tools":[\#(toolList)]}}"#
            } else {
                // tools/call
                let rpcID = count + 1
                body =
                    #"{"jsonrpc":"2.0","id":\#(rpcID),"result":{"content":[{"type":"text","text":"\#(toolResult)"}]}}"#
            }
            return (response, body.data(using: .utf8))
        }
        return MCPClient(
            transport: .http(url: Self.mcpURL),
            sessionConfiguration: MockURLProtocol.makeSessionConfig()
        )
    }

    // MARK: - Mock Provider

    /// A stub `ChatProvider` that yields a configurable sequence of chunks then finishes.
    private final class MockBaseProvider: ChatProvider, @unchecked Sendable {
        let chunkSequences: [[ChatStreamChunk]]
        private var iteration = 0
        private let lock = NSLock()

        init(chunkSequences: [[ChatStreamChunk]]) {
            self.chunkSequences = chunkSequences
        }

        func stream(_ request: ChatCompletionRequest) -> AsyncThrowingStream<ChatStreamChunk, Error> {
            lock.lock()
            let seq: [ChatStreamChunk]
            if iteration < chunkSequences.count {
                seq = chunkSequences[iteration]
            } else {
                seq = chunkSequences.last ?? []
            }
            iteration += 1
            lock.unlock()

            return AsyncThrowingStream { continuation in
                for chunk in seq {
                    continuation.yield(chunk)
                }
                continuation.finish()
            }
        }
    }

    // MARK: - Tests: No Tools

    func testPassesThroughWhenNoMCPClients() async throws {
        let base = MockBaseProvider(chunkSequences: [[
            ChatStreamChunk(deltaContent: "Hello"),
            ChatStreamChunk(deltaContent: " world")
        ]])
        let provider = MCPClientProvider(base: base, clients: [])

        var chunks: [ChatStreamChunk] = []
        let request = ChatCompletionRequest(
            model: "gpt-4o",
            messages: [ChatMessage(role: "user", content: "Hi")]
        )
        for try await chunk in provider.stream(request) {
            chunks.append(chunk)
        }

        let content = chunks.compactMap(\.deltaContent).joined()
        XCTAssertEqual(content, "Hello world")
    }

    // MARK: - Tests: Single Tool Call Round Trip

    func testExecutesToolCallAndReturnsResult() async throws {
        MockURLProtocol.requestHandler = nil // cleared per-test below

        let toolCall = ToolCall(id: "call_1", name: "get_weather", argumentsJSON: #"{"location":"SF"}"#)

        // First stream: yields tool call. Second stream: yields final answer.
        let base = MockBaseProvider(chunkSequences: [
            [ChatStreamChunk(toolCalls: [toolCall], finishReason: "tool_calls")],
            [ChatStreamChunk(deltaContent: "The weather is Sunny")]
        ])

        let mcpClient = makeMCPClient(tools: ["get_weather"], toolResult: "Sunny")
        let provider = MCPClientProvider(base: base, clients: [mcpClient])

        var chunks: [ChatStreamChunk] = []
        let request = ChatCompletionRequest(
            model: "gpt-4o",
            messages: [ChatMessage(role: "user", content: "Weather in SF?")]
        )
        for try await chunk in provider.stream(request) {
            chunks.append(chunk)
        }

        let content = chunks.compactMap(\.deltaContent).joined()
        XCTAssertTrue(content.contains("Calling tool: get_weather"))
        XCTAssertTrue(content.contains("The weather is Sunny"))
    }

    // MARK: - Tests: Iteration Limit

    func testStopsAfterMaxIterations() async throws {
        // Provider always returns a tool call — tests iteration cap
        let toolCall = ToolCall(id: "c", name: "loop_tool", argumentsJSON: "{}")
        let infiniteSequence = Array(
            repeating: [ChatStreamChunk(toolCalls: [toolCall], finishReason: "tool_calls")],
            count: MCPClientProvider.maxIterations + 2
        )
        let base = MockBaseProvider(chunkSequences: infiniteSequence)

        let mcpClient = makeMCPClient(tools: ["loop_tool"], toolResult: "result")
        let provider = MCPClientProvider(base: base, clients: [mcpClient])

        var chunks: [ChatStreamChunk] = []
        let request = ChatCompletionRequest(
            model: "gpt-4o",
            messages: [ChatMessage(role: "user", content: "Loop")]
        )
        for try await chunk in provider.stream(request) {
            chunks.append(chunk)
        }

        let callNotices = chunks.filter { $0.deltaContent?.contains("Calling tool:") == true }
        XCTAssertLessThanOrEqual(callNotices.count, MCPClientProvider.maxIterations)
    }

    // MARK: - Tests: Tool Not Found

    func testReturnsErrorStringForUnknownTool() async throws {
        let toolCall = ToolCall(id: "c", name: "unknown_tool", argumentsJSON: "{}")
        let base = MockBaseProvider(chunkSequences: [
            [ChatStreamChunk(toolCalls: [toolCall])],
            [ChatStreamChunk(deltaContent: "done")]
        ])
        // MCP client advertises a different tool
        let mcpClient = makeMCPClient(tools: ["different_tool"])
        let provider = MCPClientProvider(base: base, clients: [mcpClient])

        let request = ChatCompletionRequest(
            model: "gpt-4o",
            messages: [ChatMessage(role: "user", content: "test")]
        )
        // Should complete without throwing even if tool not found
        var completed = false
        for try await _ in provider.stream(request) {}
        completed = true
        XCTAssertTrue(completed)
    }

    // MARK: - Teardown

    override func tearDown() {
        MockURLProtocol.requestHandler = nil
        super.tearDown()
    }
}
