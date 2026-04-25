@testable import LLMChat
import LLMChatKit
import XCTest

@MainActor
final class AppStateTests: XCTestCase {
    private let configKey = "llmchat_connection_config"
    private let mcpServersKey = "llmchat_configured_mcp_servers"

    override func setUp() {
        super.setUp()
        UserDefaults.standard.removeObject(forKey: configKey)
        UserDefaults.standard.removeObject(forKey: mcpServersKey)

        let keychain = KeychainStore()
        keychain.delete(for: .anthropicAPIKey)
        keychain.delete(for: .geminiAPIKey)
    }

    override func tearDown() {
        UserDefaults.standard.removeObject(forKey: configKey)
        UserDefaults.standard.removeObject(forKey: mcpServersKey)

        let keychain = KeychainStore()
        keychain.delete(for: .anthropicAPIKey)
        keychain.delete(for: .geminiAPIKey)
        super.tearDown()
    }

    func testSaveCurrentConversationPersistsSelectedModel() throws {
        let appState = AppState()

        appState.chatViewModel.selectedModel = "model-before-save"
        appState.chatViewModel.messages = [ChatMessage(role: "user", content: "Hello")]

        appState.saveCurrentConversation()

        let savedConversation = try requireCurrentConversation(in: appState)
        XCTAssertEqual(savedConversation.selectedModel, "model-before-save")
    }

    func testNewConversationReusesExistingEmptyDraft() throws {
        let appState = AppState()
        let originalConversation = try requireCurrentConversation(in: appState)

        appState.newConversation()

        XCTAssertEqual(appState.conversationStore.conversations.count, 1)
        XCTAssertEqual(appState.currentConversationID, originalConversation.id)
        XCTAssertTrue(originalConversation.messages.isEmpty)
        XCTAssertEqual(originalConversation.title, "New Conversation")
    }

    func testDeleteCurrentDraftLoadsExistingConversationWithoutCreatingDuplicateDraft() throws {
        let appState = AppState()
        let existingConversation = try requireCurrentConversation(in: appState)

        appState.chatViewModel.selectedModel = "test-model"
        appState.chatViewModel.messages = [ChatMessage(role: "user", content: "Hello")]
        appState.saveCurrentConversation()

        appState.newConversation()
        let draftConversation = try requireCurrentConversation(in: appState)

        XCTAssertNotEqual(draftConversation.id, existingConversation.id)
        XCTAssertEqual(appState.conversationStore.conversations.count, 2)

        appState.deleteConversation(draftConversation)

        XCTAssertEqual(appState.conversationStore.conversations.count, 1)
        XCTAssertEqual(appState.currentConversationID, existingConversation.id)
        XCTAssertEqual(appState.chatViewModel.messages.map(\.content), ["Hello"])
    }

    func testDeleteLastConversationCreatesSingleReplacementDraft() throws {
        let appState = AppState()
        let conversation = try requireCurrentConversation(in: appState)

        appState.deleteConversation(conversation)

        XCTAssertEqual(appState.conversationStore.conversations.count, 1)

        let replacementConversation = try requireCurrentConversation(in: appState)
        XCTAssertEqual(replacementConversation.title, "New Conversation")
        XCTAssertTrue(replacementConversation.messages.isEmpty)
        XCTAssertTrue(appState.chatViewModel.messages.isEmpty)
    }

    func testCurrentConversationMCPServersUsesConfiguredServerDetails() {
        let appState = AppState()
        let serverID = UUID()
        let initialServer = MCPServerConfig(
            id: serverID,
            label: "Weather",
            transportType: .http,
            url: "http://localhost:9000",
            command: "",
            args: [],
            environment: [:]
        )

        appState.updateConfiguredMCPServers([initialServer])
        appState.updateMCPServerSelection([serverID])

        let updatedServer = MCPServerConfig(
            id: serverID,
            label: "Weather v2",
            transportType: .http,
            url: "http://localhost:9001",
            command: "",
            args: [],
            environment: [:]
        )
        appState.updateConfiguredMCPServers([updatedServer])

        XCTAssertEqual(appState.currentConversationMCPServers, [updatedServer])
    }

    func testCurrentConversationMCPServersDropsDeletedConfiguredServers() {
        let appState = AppState()
        let server = MCPServerConfig(
            label: "Search",
            transportType: .http,
            url: "http://localhost:7777",
            command: "",
            args: [],
            environment: [:]
        )

        appState.updateConfiguredMCPServers([server])
        appState.updateMCPServerSelection([server.id])
        appState.updateConfiguredMCPServers([])

        XCTAssertTrue(appState.currentConversationMCPServers.isEmpty)
        XCTAssertTrue(appState.currentConversationMCPServerIDs.isEmpty)
    }

    func testCurrentConversationMCPServersMigratesLegacyStoredConfigs() throws {
        let appState = AppState()
        let server = MCPServerConfig(
            label: "Filesystem",
            transportType: .http,
            url: "http://localhost:8123",
            command: "",
            args: [],
            environment: [:]
        )
        let conversation = try requireCurrentConversation(in: appState)
        let data = try JSONEncoder().encode([server])
        conversation.mcpServersJSON = try XCTUnwrap(String(data: data, encoding: .utf8))
        appState.updateConfiguredMCPServers([server])

        XCTAssertEqual(appState.currentConversationMCPServerIDs, [server.id])
        XCTAssertEqual(appState.currentConversationMCPServers, [server])
    }

    func testMakeChatRuntimeReturnsProviderRuntimeWhenNoActiveMCPServers() {
        let appState = AppState()

        let runtime = appState.makeChatRuntime()
        let providerRuntime = runtime as? ProviderChatRuntime

        XCTAssertNotNil(providerRuntime)
        XCTAssertTrue(providerRuntime?.provider is OpenAICompatibleProvider)
    }

    func testMakeChatRuntimeReturnsAgentRuntimeWhenActiveMCPServersExist() {
        let appState = AppState()
        let server = MCPServerConfig(
            label: "Weather",
            transportType: .http,
            url: "http://localhost:8123/mcp",
            command: "",
            args: [],
            environment: [:]
        )

        appState.updateConfiguredMCPServers([server])
        appState.updateMCPServerSelection([server.id])

        let runtime = appState.makeChatRuntime()
        let agentRuntime = runtime as? AgentRuntime

        XCTAssertNotNil(agentRuntime)
        XCTAssertTrue(agentRuntime?.base is OpenAICompatibleProvider)
        XCTAssertTrue(agentRuntime?.toolCatalog is MCPToolCatalog)
        XCTAssertTrue(agentRuntime?.toolExecutor is MCPToolExecutor)
    }

    private func requireCurrentConversation(in appState: AppState) throws -> ConversationRecord {
        let currentID = try XCTUnwrap(appState.currentConversationID)
        return try XCTUnwrap(appState.conversationStore.conversations.first(where: { $0.id == currentID }))
    }
}
