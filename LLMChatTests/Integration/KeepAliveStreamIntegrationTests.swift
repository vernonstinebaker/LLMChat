@testable import LLMChat
import LLMChatKit
import XCTest

/// Regression tests for SSE keep-alive tolerance.
///
/// LLMServerPlus streams `: keep-alive` comment lines while a local model is
/// loading (the cold-start window: a freshly selected model can think for
/// tens of seconds before its first content token). Per the SSE spec, comment
/// lines must be ignored and must never corrupt the buffered event — a
/// keep-alive arriving inside an event's line window previously OVERWROTE the
/// buffered `data:` line, silently dropping the event (observed as missing
/// reply text for cold models like Inkling-2-Mini).
@MainActor
final class KeepAliveStreamIntegrationTests: XCTestCase {
    private let configKey = "llmchat_connection_config"
    private let mcpServersKey = "llmchat_configured_mcp_servers"

    private var server: MockLLMServer?
    private var serverPort: UInt16?

    override func setUp() async throws {
        try await super.setUp()
        UserDefaults.standard.removeObject(forKey: configKey)
        UserDefaults.standard.removeObject(forKey: mcpServersKey)

        let server = MockLLMServer()
        let port = try await server.start(onPort: 0)
        await server.registerRoutes()
        self.server = server
        serverPort = port
    }

    override func tearDown() async throws {
        if let server {
            await server.stop()
        }
        UserDefaults.standard.removeObject(forKey: configKey)
        UserDefaults.standard.removeObject(forKey: mcpServersKey)
        try await super.tearDown()
    }

    /// Cold-load pattern from LLMServerPlus: keep-alive comments before any
    /// data and interleaved between events.
    func testKeepAliveCommentsBeforeAndBetweenEventsAreIgnored() async throws {
        let serverPort = try XCTUnwrap(serverPort)
        let serverURL = "http://127.0.0.1:\(serverPort)"
        let configData = try JSONEncoder().encode(ServerConnectionConfig(serverURL: serverURL))
        UserDefaults.standard.set(configData, forKey: configKey)

        let unwrapped = try XCTUnwrap(server)
        await unwrapped.setChatStreamEvents([
            ": keep-alive\n\n",
            ": keep-alive\n\n",
            keepAliveChunk(deltaContent: "Hel"),
            ": keep-alive\n\n",
            keepAliveChunk(deltaContent: "lo!"),
            keepAliveChunk(deltaContent: nil, finishReason: "stop"),
            "data: [DONE]\n\n"
        ])

        let provider = try OpenAICompatibleProvider(baseURL: XCTUnwrap(URL(string: "\(serverURL)/v1")))
        let vm = ChatViewModel()
        vm.selectedModel = "test-model"
        vm.inputText = "hello?"

        vm.send(provider: provider)
        try await waitForNotStreaming(vm)

        XCTAssertEqual(vm.lastError, nil)
        let assistant = vm.messages.last
        XCTAssertEqual(assistant?.role, "assistant")
        XCTAssertEqual(assistant?.content, "Hello!")
    }

    /// A keep-alive arriving between a data line and its event boundary must
    /// not swallow the buffered event (the loss case that motivated this
    /// regression suite).
    func testKeepAliveInsideEventWindowDoesNotDropData() async throws {
        let serverPort = try XCTUnwrap(serverPort)
        let serverURL = "http://127.0.0.1:\(serverPort)"
        let configData = try JSONEncoder().encode(ServerConnectionConfig(serverURL: serverURL))
        UserDefaults.standard.set(configData, forKey: configKey)

        let dataLine = keepAliveChunk(deltaContent: "survivor", finishReason: nil)
        // Splice the comment between the data line and its terminating blank
        // line: `data: {...}\n` + `: keep-alive\n` + `\n`.
        let spliced = dataLine.replacingOccurrences(of: "\n\n", with: "\n: keep-alive\n\n")

        let unwrapped = try XCTUnwrap(server)
        await unwrapped.setChatStreamEvents([
            spliced,
            keepAliveChunk(deltaContent: nil, finishReason: "stop"),
            "data: [DONE]\n\n"
        ])

        let provider = try OpenAICompatibleProvider(baseURL: XCTUnwrap(URL(string: "\(serverURL)/v1")))
        let vm = ChatViewModel()
        vm.selectedModel = "test-model"
        vm.inputText = "hello?"

        vm.send(provider: provider)
        try await waitForNotStreaming(vm)

        XCTAssertEqual(vm.lastError, nil)
        XCTAssertEqual(vm.messages.last?.content, "survivor")
    }

    // MARK: - Helpers

    private func keepAliveChunk(deltaContent: String?, finishReason: String? = nil) -> String {
        var delta: [String: String] = [:]
        if let deltaContent {
            delta["content"] = deltaContent
        }
        let finish = if let finishReason {
            ",\"finish_reason\":\"\(finishReason)\""
        } else {
            ""
        }
        let deltaJSON = delta
            .map { "\"\($0.key)\":\"\($0.value)\"" }
            .joined(separator: ",")
        return "data: {\"id\":\"chatcmpl-keepalive\",\"object\":\"chat.completion.chunk\","
            + "\"created\":1700000000,\"model\":\"test-model\","
            + "\"choices\":[{\"index\":0,\"delta\":{\(deltaJSON)}\(finish)}]}\n\n"
    }

    private func waitForNotStreaming(_ vm: ChatViewModel, timeout: TimeInterval = 10) async throws {
        let deadline = Date().addingTimeInterval(timeout)
        while vm.isStreaming {
            if Date() > deadline {
                throw NSError(
                    domain: "KeepAliveStreamIntegrationTests",
                    code: 1,
                    userInfo: [NSLocalizedDescriptionKey: "Timed out waiting for stream to finish"]
                )
            }
            try await Task.sleep(nanoseconds: 20_000_000)
        }
    }
}
