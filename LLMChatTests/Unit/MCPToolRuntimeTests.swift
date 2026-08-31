@testable import LLMChatKit
import XCTest

final class MCPToolRuntimeTests: XCTestCase {
    private final class ResponseCounter: @unchecked Sendable {
        private let lock = NSLock()
        private var counts: [String: Int]

        init(urls: [String]) {
            counts = urls.reduce(into: [:]) { partialResult, url in
                partialResult[url] = 0
            }
        }

        func nextIndex(for url: String) -> Int {
            lock.withLock {
                let index = counts[url, default: 0]
                counts[url] = index + 1
                return index
            }
        }
    }

    override func tearDown() {
        MockURLProtocol.requestHandler = nil
        super.tearDown()
    }

    private static let firstURL = URL(string: "http://localhost:9996/mcp")! // swiftlint:disable:this force_unwrapping
    private static let secondURL = URL(string: "http://localhost:9997/mcp")! // swiftlint:disable:this force_unwrapping

    private func makeClient(url: URL) -> MCPClient {
        MCPClient(
            transport: .http(url: url),
            sessionConfiguration: MockURLProtocol.makeSessionConfig()
        )
    }

    private func makeJSONRPCResponse(id: Int, result: String) -> Data {
        #"{"jsonrpc":"2.0","id":\#(id),"result":\#(result)}"#
            .data(using: .utf8)! // swiftlint:disable:this force_unwrapping
    }

    private func configureServerResponses(_ responsesByURL: [String: [Data]]) {
        let counter = ResponseCounter(urls: Array(responsesByURL.keys))

        MockURLProtocol.requestHandler = { request in
            let urlString = try XCTUnwrap(request.url?.absoluteString)
            let response = MockURLProtocol.makeResponse(urlString: urlString, status: 200)

            guard let responses = responsesByURL[urlString] else {
                throw NSError(
                    domain: "MCPToolRuntimeTests",
                    code: 1,
                    userInfo: [NSLocalizedDescriptionKey: "Unexpected URL: \(urlString)"]
                )
            }

            let index = counter.nextIndex(for: urlString)
            let body = responses[min(index, responses.count - 1)]
            return (response, body)
        }
    }

    func testCatalogAggregatesToolsAcrossClients() async throws {
        let firstURL = Self.firstURL.absoluteString
        let secondURL = Self.secondURL.absoluteString

        configureServerResponses([
            firstURL: [
                makeJSONRPCResponse(id: 1, result: #"{"protocolVersion":"2024-11-05","capabilities":{}}"#),
                makeJSONRPCResponse(
                    id: 2,
                    result: #"{"tools":[{"name":"weather","description":"Weather","inputSchema":{}},{"name":"calendar","description":"Calendar","inputSchema":{}}]}"#
                )
            ],
            secondURL: [
                makeJSONRPCResponse(id: 1, result: #"{"protocolVersion":"2024-11-05","capabilities":{}}"#),
                makeJSONRPCResponse(
                    id: 2,
                    result: #"{"tools":[{"name":"search","description":"Search","inputSchema":{}}]}"#
                )
            ]
        ])

        let catalog = MCPToolCatalog(clients: [
            makeClient(url: Self.firstURL),
            makeClient(url: Self.secondURL)
        ])

        let tools = try await catalog.listTools()

        XCTAssertEqual(tools.map(\.name), ["weather", "calendar", "search"])
    }

    func testCatalogKeepsFirstDefinitionForDuplicateToolNames() async throws {
        let firstURL = Self.firstURL.absoluteString
        let secondURL = Self.secondURL.absoluteString

        configureServerResponses([
            firstURL: [
                makeJSONRPCResponse(id: 1, result: #"{"protocolVersion":"2024-11-05","capabilities":{}}"#),
                makeJSONRPCResponse(
                    id: 2,
                    result: #"{"tools":[{"name":"weather","description":"First weather","inputSchema":{"source":"first"}}]}"#
                )
            ],
            secondURL: [
                makeJSONRPCResponse(id: 1, result: #"{"protocolVersion":"2024-11-05","capabilities":{}}"#),
                makeJSONRPCResponse(
                    id: 2,
                    result: #"{"tools":[{"name":"weather","description":"Second weather","inputSchema":{"source":"second"}},{"name":"search","description":"Search","inputSchema":{}}]}"#
                )
            ]
        ])

        let catalog = MCPToolCatalog(clients: [
            makeClient(url: Self.firstURL),
            makeClient(url: Self.secondURL)
        ])

        let tools = try await catalog.listTools()

        XCTAssertEqual(tools.count, 2)
        XCTAssertEqual(tools[0].name, "weather")
        XCTAssertEqual(tools[0].description, "First weather")
        XCTAssertEqual(tools[0].inputSchema["source"], JSONValue.string("first"))
        XCTAssertEqual(tools[1].name, "search")
    }

    func testExecutorRoutesToolCallToMatchingClient() async throws {
        let firstURL = Self.firstURL.absoluteString
        let secondURL = Self.secondURL.absoluteString

        configureServerResponses([
            firstURL: [
                makeJSONRPCResponse(id: 1, result: #"{"protocolVersion":"2024-11-05","capabilities":{}}"#),
                makeJSONRPCResponse(
                    id: 2,
                    result: #"{"tools":[{"name":"weather","description":"Weather","inputSchema":{}}]}"#
                )
            ],
            secondURL: [
                makeJSONRPCResponse(id: 1, result: #"{"protocolVersion":"2024-11-05","capabilities":{}}"#),
                makeJSONRPCResponse(
                    id: 2,
                    result: #"{"tools":[{"name":"search","description":"Search","inputSchema":{}}]}"#
                ),
                makeJSONRPCResponse(id: 3, result: #"{"content":[{"type":"text","text":"Search result"}]}"#)
            ]
        ])

        let executor = MCPToolExecutor(clients: [
            makeClient(url: Self.firstURL),
            makeClient(url: Self.secondURL)
        ])

        let result = try await executor.executeToolCall(
            ToolCall(id: "call_1", name: "search", argumentsJSON: #"{"query":"swift"}"#)
        )

        XCTAssertEqual(result, "Search result")
    }

    func testExecutorReturnsErrorStringForUnknownTool() async throws {
        let firstURL = Self.firstURL.absoluteString

        configureServerResponses([
            firstURL: [
                makeJSONRPCResponse(id: 1, result: #"{"protocolVersion":"2024-11-05","capabilities":{}}"#),
                makeJSONRPCResponse(
                    id: 2,
                    result: #"{"tools":[{"name":"weather","description":"Weather","inputSchema":{}}]}"#
                )
            ]
        ])

        let executor = MCPToolExecutor(clients: [makeClient(url: Self.firstURL)])

        let result = try await executor.executeToolCall(
            ToolCall(id: "call_1", name: "search", argumentsJSON: "{}")
        )

        XCTAssertEqual(result, #"{"error":"Tool not found: search"}"#)
    }
}
