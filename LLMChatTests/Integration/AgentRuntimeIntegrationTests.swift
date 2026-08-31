@testable import LLMChat
import LLMChatKit
import XCTest

@MainActor
final class AgentRuntimeIntegrationTests: XCTestCase {
    private let configKey = "llmchat_connection_config"
    private let mcpServersKey = "llmchat_configured_mcp_servers"

    private var server: MockLLMServer?
    private var serverPort: UInt16?

    override func setUp() async throws {
        try await super.setUp()
        clearPersistentState()

        let server = MockLLMServer()
        let serverPort = try await server.start(onPort: 0)
        await server.registerRoutes()

        self.server = server
        self.serverPort = serverPort
    }

    override func tearDown() async throws {
        if let server {
            await server.stop()
        }
        clearPersistentState()
        try await super.tearDown()
    }

    func testChatViewModelWithAppStateRuntimeExecutesToolLoop() async throws {
        let serverPort = try XCTUnwrap(serverPort)
        let serverURL = "http://127.0.0.1:\(serverPort)"
        let configData = try JSONEncoder().encode(ServerConnectionConfig(serverURL: serverURL))
        UserDefaults.standard.set(configData, forKey: configKey)

        let server = try XCTUnwrap(server)
        await server.setChatStreamEventBatches([
            toolCallStreamEvents,
            finalAnswerStreamEvents
        ])

        let appState = AppState()
        let mcpServer = MCPServerConfig(
            label: "Weather",
            transportType: .http,
            url: "\(serverURL)/mcp",
            command: "",
            args: [],
            environment: [:]
        )

        appState.updateConfiguredMCPServers([mcpServer])
        appState.updateMCPServerSelection([mcpServer.id])
        appState.chatViewModel.selectedModel = "test-model"
        appState.chatViewModel.inputText = "What is the weather?"

        appState.chatViewModel.send(runtime: appState.makeChatRuntime())
        try await waitForNotStreaming(appState.chatViewModel)

        XCTAssertEqual(appState.chatViewModel.messages.count, 4)

        let toolCallMessage = try XCTUnwrap(appState.chatViewModel.messages.dropFirst().first)
        XCTAssertEqual(toolCallMessage.role, "assistant")
        XCTAssertEqual(toolCallMessage.toolCalls?.map(\.name), ["get_weather"])

        let toolResultMessage = try XCTUnwrap(appState.chatViewModel.messages.dropFirst(2).first)
        XCTAssertEqual(toolResultMessage.role, "tool")
        XCTAssertEqual(toolResultMessage.toolCallId, "call_weather")
        XCTAssertEqual(toolResultMessage.toolName, "get_weather")
        XCTAssertEqual(toolResultMessage.content, "Sunny")

        let assistant = try XCTUnwrap(appState.chatViewModel.messages.last)
        XCTAssertEqual(assistant.role, "assistant")
        XCTAssertEqual(assistant.content, "The weather is Sunny")
        XCTAssertTrue(appState.chatViewModel.streamingToolCalls.isEmpty)
        XCTAssertNil(appState.chatViewModel.lastError)
    }

    func testChatViewModelTracksLiveToolActivityBeforeFinalAnswer() async throws {
        let serverPort = try XCTUnwrap(serverPort)
        let serverURL = "http://127.0.0.1:\(serverPort)"
        let configData = try JSONEncoder().encode(ServerConnectionConfig(serverURL: serverURL))
        UserDefaults.standard.set(configData, forKey: configKey)

        let server = try XCTUnwrap(server)
        await server.setChatStreamEventBatches([
            toolCallStreamEvents,
            finalAnswerStreamEvents
        ])
        await server.setChatStreamResponseDelay(milliseconds: 1500)

        let appState = AppState()
        let mcpServer = MCPServerConfig(
            label: "Weather",
            transportType: .http,
            url: "\(serverURL)/mcp",
            command: "",
            args: [],
            environment: [:]
        )

        appState.updateConfiguredMCPServers([mcpServer])
        appState.updateMCPServerSelection([mcpServer.id])
        appState.chatViewModel.selectedModel = "test-model"
        appState.chatViewModel.inputText = "What is the weather?"

        appState.chatViewModel.send(runtime: appState.makeChatRuntime())
        try await waitForToolCalls(appState.chatViewModel)

        XCTAssertEqual(appState.chatViewModel.streamingToolCalls.map(\.name), ["get_weather"])

        try await waitForNotStreaming(appState.chatViewModel)

        XCTAssertTrue(appState.chatViewModel.streamingToolCalls.isEmpty)
        XCTAssertEqual(appState.chatViewModel.messages.last?.content, "The weather is Sunny")
    }

    func testToolTranscriptMessagesPersistWhenConversationIsSaved() async throws {
        let serverPort = try XCTUnwrap(serverPort)
        let serverURL = "http://127.0.0.1:\(serverPort)"
        let configData = try JSONEncoder().encode(ServerConnectionConfig(serverURL: serverURL))
        UserDefaults.standard.set(configData, forKey: configKey)

        let server = try XCTUnwrap(server)
        await server.setChatStreamEventBatches([
            toolCallStreamEvents,
            finalAnswerStreamEvents
        ])

        let appState = AppState()
        let mcpServer = MCPServerConfig(
            label: "Weather",
            transportType: .http,
            url: "\(serverURL)/mcp",
            command: "",
            args: [],
            environment: [:]
        )

        appState.updateConfiguredMCPServers([mcpServer])
        appState.updateMCPServerSelection([mcpServer.id])
        appState.chatViewModel.selectedModel = "test-model"
        appState.chatViewModel.inputText = "What is the weather?"

        appState.chatViewModel.send(runtime: appState.makeChatRuntime())
        try await waitForNotStreaming(appState.chatViewModel)
        appState.saveCurrentConversation()

        let conversationID = try XCTUnwrap(appState.currentConversationID)
        let savedConversation = try XCTUnwrap(
            appState.conversationStore.conversations.first(where: { $0.id == conversationID })
        )
        let restoredMessages = savedConversation.messages
            .sorted { $0.order < $1.order }
            .map(\.asChatMessage)

        XCTAssertEqual(restoredMessages.count, 4)
        XCTAssertEqual(restoredMessages[1].toolCalls?.map(\.name), ["get_weather"])
        XCTAssertEqual(restoredMessages[2].role, "tool")
        XCTAssertEqual(restoredMessages[2].toolName, "get_weather")
        XCTAssertEqual(restoredMessages[2].content, "Sunny")
    }

    func testNarratedToolRepairTextNeverAppearsInChat() async throws {
        let serverPort = try XCTUnwrap(serverPort)
        let serverURL = "http://127.0.0.1:\(serverPort)"
        let configData = try JSONEncoder().encode(ServerConnectionConfig(serverURL: serverURL))
        UserDefaults.standard.set(configData, forKey: configKey)

        let server = try XCTUnwrap(server)
        await server.setChatStreamEventBatches([
            narratedToolPlanStreamEvents,
            toolCallStreamEvents,
            finalAnswerStreamEvents
        ])

        let appState = AppState()
        let mcpServer = MCPServerConfig(
            label: "Weather",
            transportType: .http,
            url: "\(serverURL)/mcp",
            command: "",
            args: [],
            environment: [:]
        )

        appState.updateConfiguredMCPServers([mcpServer])
        appState.updateMCPServerSelection([mcpServer.id])
        appState.chatViewModel.selectedModel = "test-model"
        appState.chatViewModel.inputText = "What is the weather?"

        appState.chatViewModel.send(runtime: appState.makeChatRuntime())
        try await waitForNotStreaming(appState.chatViewModel)

        let assistant = try XCTUnwrap(appState.chatViewModel.messages.last)
        XCTAssertEqual(assistant.role, "assistant")
        XCTAssertEqual(assistant.content, "The weather is Sunny")
        XCTAssertFalse(assistant.content.contains("I'll use get_weather"))
        XCTAssertFalse(assistant.content.contains(AgentRuntime.narratedToolRepairPrompt))
        XCTAssertNil(appState.chatViewModel.lastError)
    }

    func testActiveMCPConversationCanStillReceiveDirectAnswerWithoutToolCall() async throws {
        let serverPort = try XCTUnwrap(serverPort)
        let serverURL = "http://127.0.0.1:\(serverPort)"
        let configData = try JSONEncoder().encode(ServerConnectionConfig(serverURL: serverURL))
        UserDefaults.standard.set(configData, forKey: configKey)

        let server = try XCTUnwrap(server)
        await server.setChatStreamEvents(directAnswerStreamEvents)

        let appState = AppState()
        let mcpServer = MCPServerConfig(
            label: "Weather",
            transportType: .http,
            url: "\(serverURL)/mcp",
            command: "",
            args: [],
            environment: [:]
        )

        appState.updateConfiguredMCPServers([mcpServer])
        appState.updateMCPServerSelection([mcpServer.id])
        appState.chatViewModel.selectedModel = "test-model"
        appState.chatViewModel.inputText = "Answer directly"

        appState.chatViewModel.send(runtime: appState.makeChatRuntime())
        try await waitForNotStreaming(appState.chatViewModel)

        let assistant = try XCTUnwrap(appState.chatViewModel.messages.last)
        XCTAssertEqual(assistant.role, "assistant")
        XCTAssertEqual(assistant.content, "Here is a direct answer.")
        XCTAssertFalse(assistant.content.contains("Calling tool:"))
        XCTAssertNil(appState.chatViewModel.lastError)
    }

    func testWorkspaceToolsCanExecuteReadOnlyLoopWithoutMCP() async throws {
        let serverPort = try XCTUnwrap(serverPort)
        let serverURL = "http://127.0.0.1:\(serverPort)"
        let configData = try JSONEncoder().encode(ServerConnectionConfig(serverURL: serverURL))
        UserDefaults.standard.set(configData, forKey: configKey)

        let projectRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("LLMChatWorkspaceRuntime_\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: projectRoot, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: projectRoot) }
        try "print(42)".write(
            to: projectRoot.appendingPathComponent("main.swift"),
            atomically: true,
            encoding: .utf8
        )

        let server = try XCTUnwrap(server)
        await server.setChatStreamEventBatches([
            localReadToolCallStreamEvents,
            finalReadAnswerStreamEvents
        ])

        let appState = AppState()
        appState.updateProjectRootPath(projectRoot.path)
        appState.updateWorkspaceToolsEnabled(true)
        appState.chatViewModel.selectedModel = "test-model"
        appState.chatViewModel.inputText = "Read the main swift file"

        appState.chatViewModel.send(runtime: appState.makeChatRuntime())
        try await waitForNotStreaming(appState.chatViewModel)

        XCTAssertEqual(appState.chatViewModel.messages.count, 4)
        XCTAssertEqual(appState.chatViewModel.messages[1].toolCalls?.map(\.name), ["read_file"])
        XCTAssertEqual(appState.chatViewModel.messages[2].role, "tool")
        XCTAssertEqual(appState.chatViewModel.messages[2].toolName, "read_file")
        XCTAssertEqual(appState.chatViewModel.messages[2].content, "print(42)")
        XCTAssertEqual(appState.chatViewModel.messages[3].content, "The file prints 42")
        XCTAssertNil(appState.chatViewModel.lastError)
    }

    func testWorkspaceMutatingToolsCanWriteFilesWhenExplicitlyEnabled() async throws {
        let serverPort = try XCTUnwrap(serverPort)
        let serverURL = "http://127.0.0.1:\(serverPort)"
        let configData = try JSONEncoder().encode(ServerConnectionConfig(serverURL: serverURL))
        UserDefaults.standard.set(configData, forKey: configKey)

        let projectRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("LLMChatWorkspaceWrite_\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: projectRoot, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: projectRoot) }

        let server = try XCTUnwrap(server)
        await server.setChatStreamEventBatches([
            localWriteToolCallStreamEvents,
            finalWriteAnswerStreamEvents
        ])

        let appState = AppState()
        appState.updateProjectRootPath(projectRoot.path)
        appState.updateWorkspaceMutatingToolsEnabled(true)
        appState.chatViewModel.selectedModel = "test-model"
        appState.chatViewModel.inputText = "Create a todo file"

        appState.chatViewModel.send(runtime: appState.makeChatRuntime())
        try await waitForNotStreaming(appState.chatViewModel)

        XCTAssertEqual(appState.chatViewModel.messages[1].toolCalls?.map(\.name), ["write_file"])
        XCTAssertEqual(appState.chatViewModel.messages[2].toolName, "write_file")
        XCTAssertEqual(appState.chatViewModel.messages[2].content, "Wrote 7 bytes to todo.txt")
        XCTAssertEqual(appState.chatViewModel.messages.last?.content, "Created todo.txt")

        let fileContents = try String(
            contentsOf: projectRoot.appendingPathComponent("todo.txt"),
            encoding: .utf8
        )
        XCTAssertEqual(fileContents, "ship it")
    }

    func testWorkspaceMutatingToolFailureSurfacesInTranscriptAndFinalAnswer() async throws {
        let serverPort = try XCTUnwrap(serverPort)
        let serverURL = "http://127.0.0.1:\(serverPort)"
        let configData = try JSONEncoder().encode(ServerConnectionConfig(serverURL: serverURL))
        UserDefaults.standard.set(configData, forKey: configKey)

        let projectRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("LLMChatWorkspaceWriteFail_\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: projectRoot, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: projectRoot) }

        let server = try XCTUnwrap(server)
        await server.setChatStreamEventBatches([
            failedLocalWriteToolCallStreamEvents,
            finalWriteFailureAnswerStreamEvents
        ])

        let appState = AppState()
        appState.updateProjectRootPath(projectRoot.path)
        appState.updateWorkspaceMutatingToolsEnabled(true)
        appState.chatViewModel.selectedModel = "test-model"
        appState.chatViewModel.inputText = "Try to write outside the workspace"

        appState.chatViewModel.send(runtime: appState.makeChatRuntime())
        try await waitForNotStreaming(appState.chatViewModel)

        XCTAssertEqual(appState.chatViewModel.messages[1].toolCalls?.map(\.name), ["write_file"])
        XCTAssertEqual(appState.chatViewModel.messages[2].toolName, "write_file")
        XCTAssertEqual(
            appState.chatViewModel.messages[2].content,
            #"{"error":"Path is outside the attached project"}"#
        )
        XCTAssertEqual(
            appState.chatViewModel.messages.last?.content,
            "The write failed because the path is outside the attached project"
        )
        XCTAssertFalse(FileManager.default
            .fileExists(atPath: projectRoot.deletingLastPathComponent().appendingPathComponent("escape.txt").path))
        XCTAssertNil(appState.chatViewModel.lastError)
    }

    private var narratedToolPlanStreamEvents: [String] {
        [
            "data: {\"id\":\"chatcmpl-tool-plan\",\"object\":\"chat.completion.chunk\",\"created\":1700000000,\"model\":\"test-model\",\"choices\":[{\"index\":0,\"delta\":{\"role\":\"assistant\"},\"finish_reason\":null}]}\n\n",
            "data: {\"id\":\"chatcmpl-tool-plan\",\"object\":\"chat.completion.chunk\",\"created\":1700000000,\"model\":\"test-model\",\"choices\":[{\"index\":0,\"delta\":{\"content\":\"I'll use get_weather to check.\"},\"finish_reason\":null}]}\n\n",
            "data: {\"id\":\"chatcmpl-tool-plan\",\"object\":\"chat.completion.chunk\",\"created\":1700000000,\"model\":\"test-model\",\"choices\":[{\"index\":0,\"delta\":{},\"finish_reason\":\"stop\"}]}\n\n",
            "data: [DONE]\n\n"
        ]
    }

    private var directAnswerStreamEvents: [String] {
        [
            "data: {\"id\":\"chatcmpl-direct\",\"object\":\"chat.completion.chunk\",\"created\":1700000000,\"model\":\"test-model\",\"choices\":[{\"index\":0,\"delta\":{\"role\":\"assistant\"},\"finish_reason\":null}]}\n\n",
            "data: {\"id\":\"chatcmpl-direct\",\"object\":\"chat.completion.chunk\",\"created\":1700000000,\"model\":\"test-model\",\"choices\":[{\"index\":0,\"delta\":{\"content\":\"Here is a direct answer.\"},\"finish_reason\":null}]}\n\n",
            "data: {\"id\":\"chatcmpl-direct\",\"object\":\"chat.completion.chunk\",\"created\":1700000000,\"model\":\"test-model\",\"choices\":[{\"index\":0,\"delta\":{},\"finish_reason\":\"stop\"}]}\n\n",
            "data: [DONE]\n\n"
        ]
    }

    private var toolCallStreamEvents: [String] {
        [
            "data: {\"id\":\"chatcmpl-tool-1\",\"object\":\"chat.completion.chunk\",\"created\":1700000000,\"model\":\"test-model\",\"choices\":[{\"index\":0,\"delta\":{\"role\":\"assistant\"},\"finish_reason\":null}]}\n\n",
            "data: {\"id\":\"chatcmpl-tool-1\",\"object\":\"chat.completion.chunk\",\"created\":1700000000,\"model\":\"test-model\",\"choices\":[{\"index\":0,\"delta\":{\"tool_calls\":[{\"index\":0,\"id\":\"call_weather\",\"type\":\"function\",\"function\":{\"name\":\"get_weather\",\"arguments\":\"\"}}]},\"finish_reason\":null}]}\n\n",
            "data: {\"id\":\"chatcmpl-tool-1\",\"object\":\"chat.completion.chunk\",\"created\":1700000000,\"model\":\"test-model\",\"choices\":[{\"index\":0,\"delta\":{\"tool_calls\":[{\"index\":0,\"function\":{\"arguments\":\"{}\"}}]},\"finish_reason\":null}]}\n\n",
            "data: {\"id\":\"chatcmpl-tool-1\",\"object\":\"chat.completion.chunk\",\"created\":1700000000,\"model\":\"test-model\",\"choices\":[{\"index\":0,\"delta\":{},\"finish_reason\":\"tool_calls\"}]}\n\n",
            "data: [DONE]\n\n"
        ]
    }

    private var finalAnswerStreamEvents: [String] {
        [
            "data: {\"id\":\"chatcmpl-tool-2\",\"object\":\"chat.completion.chunk\",\"created\":1700000000,\"model\":\"test-model\",\"choices\":[{\"index\":0,\"delta\":{\"role\":\"assistant\"},\"finish_reason\":null}]}\n\n",
            "data: {\"id\":\"chatcmpl-tool-2\",\"object\":\"chat.completion.chunk\",\"created\":1700000000,\"model\":\"test-model\",\"choices\":[{\"index\":0,\"delta\":{\"content\":\"The weather is Sunny\"},\"finish_reason\":null}]}\n\n",
            "data: {\"id\":\"chatcmpl-tool-2\",\"object\":\"chat.completion.chunk\",\"created\":1700000000,\"model\":\"test-model\",\"choices\":[{\"index\":0,\"delta\":{},\"finish_reason\":\"stop\"}]}\n\n",
            "data: [DONE]\n\n"
        ]
    }

    private var localReadToolCallStreamEvents: [String] {
        [
            "data: {\"id\":\"chatcmpl-local-read-1\",\"object\":\"chat.completion.chunk\",\"created\":1700000000,\"model\":\"test-model\",\"choices\":[{\"index\":0,\"delta\":{\"role\":\"assistant\"},\"finish_reason\":null}]}\n\n",
            "data: {\"id\":\"chatcmpl-local-read-1\",\"object\":\"chat.completion.chunk\",\"created\":1700000000,\"model\":\"test-model\",\"choices\":[{\"index\":0,\"delta\":{\"tool_calls\":[{\"index\":0,\"id\":\"call_read\",\"type\":\"function\",\"function\":{\"name\":\"read_file\",\"arguments\":\"\"}}]},\"finish_reason\":null}]}\n\n",
            "data: {\"id\":\"chatcmpl-local-read-1\",\"object\":\"chat.completion.chunk\",\"created\":1700000000,\"model\":\"test-model\",\"choices\":[{\"index\":0,\"delta\":{\"tool_calls\":[{\"index\":0,\"function\":{\"arguments\":\"{\\\"filePath\\\":\\\"main.swift\\\"}\"}}]},\"finish_reason\":null}]}\n\n",
            "data: {\"id\":\"chatcmpl-local-read-1\",\"object\":\"chat.completion.chunk\",\"created\":1700000000,\"model\":\"test-model\",\"choices\":[{\"index\":0,\"delta\":{},\"finish_reason\":\"tool_calls\"}]}\n\n",
            "data: [DONE]\n\n"
        ]
    }

    private var finalReadAnswerStreamEvents: [String] {
        [
            "data: {\"id\":\"chatcmpl-local-read-2\",\"object\":\"chat.completion.chunk\",\"created\":1700000000,\"model\":\"test-model\",\"choices\":[{\"index\":0,\"delta\":{\"role\":\"assistant\"},\"finish_reason\":null}]}\n\n",
            "data: {\"id\":\"chatcmpl-local-read-2\",\"object\":\"chat.completion.chunk\",\"created\":1700000000,\"model\":\"test-model\",\"choices\":[{\"index\":0,\"delta\":{\"content\":\"The file prints 42\"},\"finish_reason\":null}]}\n\n",
            "data: {\"id\":\"chatcmpl-local-read-2\",\"object\":\"chat.completion.chunk\",\"created\":1700000000,\"model\":\"test-model\",\"choices\":[{\"index\":0,\"delta\":{},\"finish_reason\":\"stop\"}]}\n\n",
            "data: [DONE]\n\n"
        ]
    }

    private var localWriteToolCallStreamEvents: [String] {
        [
            "data: {\"id\":\"chatcmpl-local-write-1\",\"object\":\"chat.completion.chunk\",\"created\":1700000000,\"model\":\"test-model\",\"choices\":[{\"index\":0,\"delta\":{\"role\":\"assistant\"},\"finish_reason\":null}]}\n\n",
            "data: {\"id\":\"chatcmpl-local-write-1\",\"object\":\"chat.completion.chunk\",\"created\":1700000000,\"model\":\"test-model\",\"choices\":[{\"index\":0,\"delta\":{\"tool_calls\":[{\"index\":0,\"id\":\"call_write\",\"type\":\"function\",\"function\":{\"name\":\"write_file\",\"arguments\":\"\"}}]},\"finish_reason\":null}]}\n\n",
            "data: {\"id\":\"chatcmpl-local-write-1\",\"object\":\"chat.completion.chunk\",\"created\":1700000000,\"model\":\"test-model\",\"choices\":[{\"index\":0,\"delta\":{\"tool_calls\":[{\"index\":0,\"function\":{\"arguments\":\"{\\\"filePath\\\":\\\"todo.txt\\\",\\\"content\\\":\\\"ship it\\\"}\"}}]},\"finish_reason\":null}]}\n\n",
            "data: {\"id\":\"chatcmpl-local-write-1\",\"object\":\"chat.completion.chunk\",\"created\":1700000000,\"model\":\"test-model\",\"choices\":[{\"index\":0,\"delta\":{},\"finish_reason\":\"tool_calls\"}]}\n\n",
            "data: [DONE]\n\n"
        ]
    }

    private var finalWriteAnswerStreamEvents: [String] {
        [
            "data: {\"id\":\"chatcmpl-local-write-2\",\"object\":\"chat.completion.chunk\",\"created\":1700000000,\"model\":\"test-model\",\"choices\":[{\"index\":0,\"delta\":{\"role\":\"assistant\"},\"finish_reason\":null}]}\n\n",
            "data: {\"id\":\"chatcmpl-local-write-2\",\"object\":\"chat.completion.chunk\",\"created\":1700000000,\"model\":\"test-model\",\"choices\":[{\"index\":0,\"delta\":{\"content\":\"Created todo.txt\"},\"finish_reason\":null}]}\n\n",
            "data: {\"id\":\"chatcmpl-local-write-2\",\"object\":\"chat.completion.chunk\",\"created\":1700000000,\"model\":\"test-model\",\"choices\":[{\"index\":0,\"delta\":{},\"finish_reason\":\"stop\"}]}\n\n",
            "data: [DONE]\n\n"
        ]
    }

    private var failedLocalWriteToolCallStreamEvents: [String] {
        [
            "data: {\"id\":\"chatcmpl-local-write-fail-1\",\"object\":\"chat.completion.chunk\",\"created\":1700000000,\"model\":\"test-model\",\"choices\":[{\"index\":0,\"delta\":{\"role\":\"assistant\"},\"finish_reason\":null}]}\n\n",
            "data: {\"id\":\"chatcmpl-local-write-fail-1\",\"object\":\"chat.completion.chunk\",\"created\":1700000000,\"model\":\"test-model\",\"choices\":[{\"index\":0,\"delta\":{\"tool_calls\":[{\"index\":0,\"id\":\"call_write_fail\",\"type\":\"function\",\"function\":{\"name\":\"write_file\",\"arguments\":\"\"}}]},\"finish_reason\":null}]}\n\n",
            "data: {\"id\":\"chatcmpl-local-write-fail-1\",\"object\":\"chat.completion.chunk\",\"created\":1700000000,\"model\":\"test-model\",\"choices\":[{\"index\":0,\"delta\":{\"tool_calls\":[{\"index\":0,\"function\":{\"arguments\":\"{\\\"filePath\\\":\\\"../escape.txt\\\",\\\"content\\\":\\\"ship it\\\"}\"}}]},\"finish_reason\":null}]}\n\n",
            "data: {\"id\":\"chatcmpl-local-write-fail-1\",\"object\":\"chat.completion.chunk\",\"created\":1700000000,\"model\":\"test-model\",\"choices\":[{\"index\":0,\"delta\":{},\"finish_reason\":\"tool_calls\"}]}\n\n",
            "data: [DONE]\n\n"
        ]
    }

    private var finalWriteFailureAnswerStreamEvents: [String] {
        [
            "data: {\"id\":\"chatcmpl-local-write-fail-2\",\"object\":\"chat.completion.chunk\",\"created\":1700000000,\"model\":\"test-model\",\"choices\":[{\"index\":0,\"delta\":{\"role\":\"assistant\"},\"finish_reason\":null}]}\n\n",
            "data: {\"id\":\"chatcmpl-local-write-fail-2\",\"object\":\"chat.completion.chunk\",\"created\":1700000000,\"model\":\"test-model\",\"choices\":[{\"index\":0,\"delta\":{\"content\":\"The write failed because the path is outside the attached project\"},\"finish_reason\":null}]}\n\n",
            "data: {\"id\":\"chatcmpl-local-write-fail-2\",\"object\":\"chat.completion.chunk\",\"created\":1700000000,\"model\":\"test-model\",\"choices\":[{\"index\":0,\"delta\":{},\"finish_reason\":\"stop\"}]}\n\n",
            "data: [DONE]\n\n"
        ]
    }

    private func waitForNotStreaming(_ viewModel: ChatViewModel, timeout: TimeInterval = 10) async throws {
        let deadline = Date().addingTimeInterval(timeout)
        while viewModel.isStreaming {
            if Date() > deadline {
                XCTFail("Timed out waiting for stream to finish")
                return
            }
            try await Task.sleep(nanoseconds: 10_000_000)
        }
    }

    private func waitForToolCalls(_ viewModel: ChatViewModel, timeout: TimeInterval = 10) async throws {
        let deadline = Date().addingTimeInterval(timeout)
        while viewModel.streamingToolCalls.isEmpty {
            if Date() > deadline {
                XCTFail("Timed out waiting for live tool activity")
                return
            }
            try await Task.sleep(nanoseconds: 10_000_000)
        }
    }

    private func clearPersistentState() {
        UserDefaults.standard.removeObject(forKey: configKey)
        UserDefaults.standard.removeObject(forKey: mcpServersKey)
        UserDefaults.standard.removeObject(forKey: ProviderProfileStore.profilesKey)
        UserDefaults.standard.removeObject(forKey: ProviderProfileStore.activeProfileKey)
        UserDefaults.standard.removeObject(forKey: ProviderProfileStore.migratedKey)

        // Keychain reads require authentication UI (userPresence vault); only
        // the iOS test host can exercise them headlessly.
        #if os(iOS)
            let keychain = KeychainStore()
            keychain.delete(for: .anthropicAPIKey)
            keychain.delete(for: .geminiAPIKey)
        #endif
    }
}
