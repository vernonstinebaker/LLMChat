@testable import LLMChatKit
import XCTest

// MARK: - Thread-safe Counter (test helper)

private final class Counter: @unchecked Sendable {
    private let lock = NSLock()
    private var _value = 0

    var value: Int {
        lock.withLock { _value }
    }

    /// Returns the current value, then increments.
    @discardableResult
    func next() -> Int {
        lock.withLock {
            defer { _value += 1 }
            return _value
        }
    }
}

// MARK: - MCPClient HTTP Transport Tests

final class MCPClientTests: XCTestCase {
    // MARK: - Lifecycle

    override func tearDown() {
        MockURLProtocol.requestHandler = nil
        super.tearDown()
    }

    // MARK: - Helpers

    private static let serverURL = URL(string: "http://localhost:9999/mcp")! // swiftlint:disable:this force_unwrapping

    private func makeClient() -> MCPClient {
        MCPClient(
            transport: .http(url: Self.serverURL),
            sessionConfiguration: MockURLProtocol.makeSessionConfig()
        )
    }

    private func json(_ string: String) -> Data {
        string
            .data(using: .utf8)!
    } // swiftlint:disable:this force_unwrapping

    private func respondSequence(_ responses: [String]) {
        let counter = Counter()
        let urlString = Self.serverURL.absoluteString
        let response = MockURLProtocol.makeResponse(urlString: urlString, status: 200)
        MockURLProtocol.requestHandler = { _ in
            let body = responses[min(counter.next(), responses.count - 1)]
            return (response, body.data(using: .utf8))
        }
    }

    // MARK: - Initialize + ListTools

    func testListToolsPerformsHandshakeAndReturnsDefs() async throws {
        respondSequence([
            // initialize response
            #"{"jsonrpc":"2.0","id":1,"result":{"protocolVersion":"2024-11-05","capabilities":{}}}"#,
            // tools/list response
            """
            {"jsonrpc":"2.0","id":2,"result":{"tools":[
                {"name":"get_weather","description":"Get weather","inputSchema":{"type":"object"}},
                {"name":"echo","description":"Echo input","inputSchema":{}}
            ]}}
            """
        ])

        let client = makeClient()
        let tools = try await client.listTools()
        XCTAssertEqual(tools.count, 2)
        XCTAssertEqual(tools[0].name, "get_weather")
        XCTAssertEqual(tools[0].description, "Get weather")
        XCTAssertEqual(tools[0].inputSchema["type"], .string("object"))
        XCTAssertEqual(tools[1].name, "echo")
    }

    func testListToolsCachesAfterFirstCall() async throws {
        let counter = Counter()
        let url = Self.serverURL.absoluteString
        let response = MockURLProtocol.makeResponse(urlString: url, status: 200)
        MockURLProtocol.requestHandler = { _ in
            let count = counter.next()
            let body = if count == 0 {
                #"{"jsonrpc":"2.0","id":1,"result":{"protocolVersion":"2024-11-05","capabilities":{}}}"#
            } else {
                #"{"jsonrpc":"2.0","id":2,"result":{"tools":[{"name":"foo","description":"bar","inputSchema":{}}]}}"#
            }
            return (response, body.data(using: .utf8))
        }

        let client = makeClient()
        _ = try await client.listTools()
        let callCountAfterFirst = counter.value
        _ = try await client.listTools()
        // Second call should not make new HTTP requests
        XCTAssertEqual(counter.value, callCountAfterFirst, "Second listTools() should use cache")
    }

    func testListToolsFetchesEveryPaginatedPageAndKeepsUndocumentedTools() async throws {
        respondSequence([
            #"{"jsonrpc":"2.0","id":1,"result":{"protocolVersion":"2024-11-05","capabilities":{}}}"#,
            #"{"jsonrpc":"2.0","id":2,"result":{"tools":[{"name":"first","description":"First tool","inputSchema":{}}],"nextCursor":"page-2"}}"#,
            #"{"jsonrpc":"2.0","id":3,"result":{"tools":[{"name":"undocumented","inputSchema":{}}]}}"#
        ])

        let client = makeClient()
        let tools = try await client.listTools()

        XCTAssertEqual(tools.map(\.name), ["first", "undocumented"])
        XCTAssertEqual(tools[1].description, "")
    }

    // MARK: - Call Tool

    func testCallToolReturnsParsedText() async throws {
        respondSequence([
            // initialize
            #"{"jsonrpc":"2.0","id":1,"result":{"protocolVersion":"2024-11-05","capabilities":{}}}"#,
            // tools/list
            #"{"jsonrpc":"2.0","id":2,"result":{"tools":[{"name":"get_weather","description":"weather","inputSchema":{}}]}}"#,
            // tools/call
            #"{"jsonrpc":"2.0","id":3,"result":{"content":[{"type":"text","text":"Sunny, 72°F"}]}}"#
        ])

        let client = makeClient()
        let result = try await client.callTool(name: "get_weather", argumentsJSON: #"{"location":"SF"}"#)
        XCTAssertEqual(result, "Sunny, 72°F")
    }

    func testCallToolHandlesMultipleContentBlocks() async throws {
        respondSequence([
            #"{"jsonrpc":"2.0","id":1,"result":{"protocolVersion":"2024-11-05","capabilities":{}}}"#,
            #"{"jsonrpc":"2.0","id":2,"result":{"tools":[{"name":"search","description":"search","inputSchema":{}}]}}"#,
            #"{"jsonrpc":"2.0","id":3,"result":{"content":[{"type":"text","text":"Result 1"},{"type":"text","text":"Result 2"}]}}"#
        ])

        let client = makeClient()
        let result = try await client.callTool(name: "search", argumentsJSON: "{}")
        XCTAssertTrue(result.contains("Result 1"))
        XCTAssertTrue(result.contains("Result 2"))
    }

    // MARK: - Error Handling

    func testThrowsOnJSONRPCError() async throws {
        respondSequence([
            #"{"jsonrpc":"2.0","id":1,"error":{"code":-32600,"message":"Invalid Request"}}"#
        ])

        let client = makeClient()
        do {
            _ = try await client.listTools()
            XCTFail("Expected ProviderError.mcpError")
        } catch let ProviderError.mcpError(msg) {
            XCTAssertTrue(msg.contains("Invalid Request"))
        }
    }

    func testThrowsOnHTTPError() async throws {
        let url = Self.serverURL.absoluteString
        let errorResponse = MockURLProtocol.makeResponse(urlString: url, status: 500)
        MockURLProtocol.requestHandler = { _ in (errorResponse, "Internal Server Error".data(using: .utf8)) }

        let client = makeClient()
        do {
            _ = try await client.listTools()
            XCTFail("Expected ProviderError.mcpError")
        } catch let ProviderError.mcpError(msg) {
            XCTAssertTrue(msg.contains("500"))
        }
    }
}
