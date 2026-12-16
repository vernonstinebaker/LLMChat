@testable import LLMChat
import LLMChatKit
import XCTest

#if os(macOS)
    import AppKit
    import SwiftUI
#endif

@MainActor
final class AppStateTests: XCTestCase {
    private let configKey = "llmchat_connection_config"
    private let mcpServersKey = "llmchat_configured_mcp_servers"

    override func setUp() {
        super.setUp()
        UserDefaults.standard.removeObject(forKey: configKey)
        UserDefaults.standard.removeObject(forKey: mcpServersKey)
        UserDefaults.standard.removeObject(forKey: ProviderProfileStore.profilesKey)
        UserDefaults.standard.removeObject(forKey: ProviderProfileStore.activeProfileKey)
        UserDefaults.standard.removeObject(forKey: ProviderProfileStore.migratedKey)

        #if os(iOS)
            let keychain = KeychainStore()
            keychain.delete(for: .anthropicAPIKey)
            keychain.delete(for: .geminiAPIKey)
        #endif
    }

    override func tearDown() {
        UserDefaults.standard.removeObject(forKey: configKey)
        UserDefaults.standard.removeObject(forKey: mcpServersKey)

        #if os(iOS)
            let keychain = KeychainStore()
            keychain.delete(for: .anthropicAPIKey)
            keychain.delete(for: .geminiAPIKey)
        #endif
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

    func testNewConversationAlwaysCreatesAdditionalConversation() throws {
        let appState = AppState()
        let originalConversation = try requireCurrentConversation(in: appState)

        appState.newConversation()

        XCTAssertEqual(appState.conversationStore.conversations.count, 2)
        XCTAssertNotEqual(appState.currentConversationID, originalConversation.id)
        XCTAssertTrue(appState.currentConversation?.messages.isEmpty ?? false)

        appState.newConversation()

        XCTAssertEqual(appState.conversationStore.conversations.count, 3)
    }

    func testSwitchingAwayAndBackPreservesMessages() throws {
        let appState = AppState()
        let originalConversation = try requireCurrentConversation(in: appState)
        let originalViewModel = appState.chatViewModel

        originalViewModel.messages = [
            ChatMessage(role: "user", content: "Hello"),
            ChatMessage(role: "assistant", content: "Hi there")
        ]

        appState.newConversation()
        appState.loadConversation(originalConversation)

        XCTAssertTrue(
            appState.chatViewModel === originalViewModel,
            "switching back must restore the same cached view model"
        )
        XCTAssertEqual(
            appState.chatViewModel.messages.map(\.content),
            ["Hello", "Hi there"],
            "switching away and back must preserve the conversation's messages"
        )
    }

    func testSwitchingAwayKeepsTurnRunning() throws {
        let appState = AppState()
        let originalConversation = try requireCurrentConversation(in: appState)
        let originalViewModel = appState.chatViewModel

        originalViewModel.isStreaming = true
        originalViewModel.messages = [ChatMessage(role: "user", content: "Hello")]

        let otherConversation = appState.conversationStore.createConversation(selectedModel: "")
        appState.loadConversation(otherConversation)

        XCTAssertTrue(appState.chatViewModel !== originalViewModel)
        XCTAssertTrue(
            appState.chatViewModel(for: originalConversation.id).isStreaming,
            "switching away must not cancel the in-flight turn"
        )
        XCTAssertEqual(
            appState.chatViewModel(for: originalConversation.id).messages.map(\.content),
            ["Hello"]
        )
    }

    func testParallelTurnsKeepStreamingAcrossSwitches() throws {
        let appState = AppState()
        let firstConversation = try requireCurrentConversation(in: appState)
        let firstViewModel = appState.chatViewModel
        firstViewModel.isStreaming = true

        let secondConversation = appState.conversationStore.createConversation(selectedModel: "")
        appState.loadConversation(secondConversation)
        appState.chatViewModel.isStreaming = true

        let thirdConversation = appState.conversationStore.createConversation(selectedModel: "")
        appState.loadConversation(thirdConversation)

        XCTAssertTrue(appState.chatViewModel(for: firstConversation.id).isStreaming)
        XCTAssertTrue(appState.chatViewModel(for: secondConversation.id).isStreaming)
    }

    func testTurnEndPersistsTranscriptAndEvictsBackgroundViewModel() throws {
        let appState = AppState()
        let originalConversation = try requireCurrentConversation(in: appState)
        let otherConversation = appState.conversationStore.createConversation(selectedModel: "")
        appState.loadConversation(otherConversation)

        let backgroundViewModel = appState.chatViewModel(for: originalConversation.id)
        backgroundViewModel.messages = [
            ChatMessage(role: "user", content: "Hello"),
            ChatMessage(role: "assistant", content: "Hi there")
        ]

        backgroundViewModel.onTurnEnd?()

        XCTAssertEqual(
            originalConversation.messages.sorted { $0.order < $1.order }.map(\.content),
            ["Hello", "Hi there"],
            "a background turn's transcript must persist when the turn ends"
        )
        XCTAssertTrue(
            appState.chatViewModel(for: originalConversation.id) !== backgroundViewModel,
            "finished background view models must be evicted from the cache"
        )
        XCTAssertEqual(
            appState.chatViewModel(for: originalConversation.id).messages.map(\.content),
            ["Hello", "Hi there"],
            "an evicted conversation restores its messages from the record"
        )
    }

    func testTurnEndKeepsSelectedViewModelCached() throws {
        let appState = AppState()
        let current = try requireCurrentConversation(in: appState)
        let viewModel = appState.chatViewModel
        viewModel.messages = [ChatMessage(role: "user", content: "Hello")]

        viewModel.onTurnEnd?()

        XCTAssertTrue(
            appState.chatViewModel === viewModel,
            "the selected conversation's view model must survive turn end"
        )
        XCTAssertEqual(
            current.messages.sorted { $0.order < $1.order }.map(\.content),
            ["Hello"]
        )
    }

    func testNewConversationKeepsOutgoingTurnStreaming() {
        let appState = AppState()
        let originalViewModel = appState.chatViewModel
        originalViewModel.isStreaming = true

        appState.newConversation()

        XCTAssertTrue(
            originalViewModel.isStreaming,
            "creating a new conversation must not cancel the in-flight turn"
        )
        XCTAssertTrue(appState.chatViewModel !== originalViewModel)
    }

    func testDeleteConversationStopsBackgroundTurn() throws {
        let appState = AppState()
        let originalConversation = try requireCurrentConversation(in: appState)
        let otherConversation = appState.conversationStore.createConversation(selectedModel: "")
        appState.loadConversation(otherConversation)

        let backgroundViewModel = appState.chatViewModel(for: originalConversation.id)
        backgroundViewModel.isStreaming = true

        appState.deleteConversation(originalConversation)

        XCTAssertFalse(backgroundViewModel.isStreaming, "deleting a conversation stops its background turn")
    }

    func testSwitchingBetweenEmptyDraftsDoesNotBumpUpdatedAt() throws {
        let appState = AppState()
        let draft = try requireCurrentConversation(in: appState)
        let other = appState.conversationStore.createConversation(selectedModel: "")
        let before = draft.updatedAt

        appState.loadConversation(other)
        appState.loadConversation(draft)

        XCTAssertEqual(draft.updatedAt, before, "switching between empty conversations must not churn updatedAt")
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

    // MARK: - MCP Server CRUD

    func testUpsertMCPServerInsertsNewServer() {
        let appState = AppState()
        let server = MCPServerConfig(label: "Weather", transportType: .http, url: "http://localhost:9000")

        appState.upsertMCPServer(server)

        XCTAssertEqual(appState.configuredMCPServers, [server])
    }

    func testUpsertMCPServerUpdatesExistingServerInPlace() {
        let appState = AppState()
        let serverID = UUID()
        let original = MCPServerConfig(
            id: serverID,
            label: "Weather",
            transportType: .http,
            url: "http://localhost:9000"
        )
        appState.upsertMCPServer(original)

        let updated = MCPServerConfig(
            id: serverID,
            label: "Weather v2",
            transportType: .http,
            url: "http://localhost:9001"
        )
        appState.upsertMCPServer(updated)

        XCTAssertEqual(appState.configuredMCPServers.count, 1)
        XCTAssertEqual(appState.configuredMCPServers, [updated])
    }

    func testUpsertMCPServerPreservesUnrelatedServers() {
        let appState = AppState()
        let first = MCPServerConfig(label: "Weather", transportType: .http, url: "http://localhost:9000")
        let second = MCPServerConfig(label: "Search", transportType: .http, url: "http://localhost:7777")
        appState.upsertMCPServer(first)
        appState.upsertMCPServer(second)

        let updatedFirst = MCPServerConfig(
            id: first.id,
            label: "Weather v2",
            transportType: .http,
            url: "http://localhost:9001"
        )
        appState.upsertMCPServer(updatedFirst)

        XCTAssertEqual(appState.configuredMCPServers, [updatedFirst, second])
    }

    func testDeleteMCPServerRemovesServer() {
        let appState = AppState()
        let first = MCPServerConfig(label: "Weather", transportType: .http, url: "http://localhost:9000")
        let second = MCPServerConfig(label: "Search", transportType: .http, url: "http://localhost:7777")
        appState.upsertMCPServer(first)
        appState.upsertMCPServer(second)

        appState.deleteMCPServer(id: first.id)

        XCTAssertEqual(appState.configuredMCPServers, [second])
    }

    func testDeleteMCPServerUnknownIDIsNoOp() {
        let appState = AppState()
        let server = MCPServerConfig(label: "Weather", transportType: .http, url: "http://localhost:9000")
        appState.upsertMCPServer(server)

        appState.deleteMCPServer(id: UUID())

        XCTAssertEqual(appState.configuredMCPServers, [server])
    }

    func testDeleteMCPServerPrunesConversationSelection() {
        let appState = AppState()
        let server = MCPServerConfig(label: "Weather", transportType: .http, url: "http://localhost:9000")
        appState.upsertMCPServer(server)
        appState.updateMCPServerSelection([server.id])

        appState.deleteMCPServer(id: server.id)

        XCTAssertTrue(appState.configuredMCPServers.isEmpty)
        XCTAssertTrue(appState.currentConversationMCPServerIDs.isEmpty)
        XCTAssertTrue(appState.currentConversationMCPServers.isEmpty)
    }

    func testMakeChatRuntimeReturnsProviderRuntimeWhenNoActiveMCPServers() {
        let appState = AppState()

        let runtime = appState.makeChatRuntime()
        let providerRuntime = unwrapToProviderRuntime(runtime)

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
        let agentRuntime = unwrapToAgentRuntime(runtime)

        XCTAssertNotNil(agentRuntime)
        XCTAssertTrue(agentRuntime?.base is OpenAICompatibleProvider)
        XCTAssertTrue(agentRuntime?.toolCatalog is MCPToolCatalog)
        XCTAssertTrue(agentRuntime?.toolExecutor is MCPToolExecutor)
    }

    func testWorkspaceToolsAreDisabledByDefault() {
        let appState = AppState()

        XCTAssertFalse(appState.currentConversationWorkspaceToolsEnabled)
    }

    func testWorkspaceMutatingToolsAreDisabledByDefault() {
        let appState = AppState()

        XCTAssertFalse(appState.currentConversationWorkspaceMutatingToolsEnabled)
    }

    func testUpdateWorkspaceToolsEnabledPersistsOnCurrentConversation() throws {
        let appState = AppState()

        appState.updateWorkspaceToolsEnabled(true)

        XCTAssertEqual(try requireCurrentConversation(in: appState).workspaceToolsEnabled, true)
        XCTAssertTrue(appState.currentConversationWorkspaceToolsEnabled)
    }

    func testUpdateWorkspaceMutatingToolsEnabledPersistsAndEnablesWorkspaceTools() throws {
        let appState = AppState()

        appState.updateWorkspaceMutatingToolsEnabled(true)

        let conversation = try requireCurrentConversation(in: appState)
        XCTAssertTrue(conversation.workspaceToolsEnabled)
        XCTAssertTrue(conversation.workspaceMutatingToolsEnabled)
        XCTAssertTrue(appState.currentConversationWorkspaceToolsEnabled)
        XCTAssertTrue(appState.currentConversationWorkspaceMutatingToolsEnabled)
    }

    func testDisablingWorkspaceToolsClearsMutatingWorkspaceTools() throws {
        let appState = AppState()
        appState.updateWorkspaceMutatingToolsEnabled(true)

        appState.updateWorkspaceToolsEnabled(false)

        let conversation = try requireCurrentConversation(in: appState)
        XCTAssertFalse(conversation.workspaceToolsEnabled)
        XCTAssertFalse(conversation.workspaceMutatingToolsEnabled)
        XCTAssertFalse(appState.currentConversationWorkspaceMutatingToolsEnabled)
    }

    func testMakeChatRuntimeCompactsWithoutAProjectAttachment() {
        let appState = AppState()
        appState.updateWorkspaceToolsEnabled(true)

        let runtime = appState.makeChatRuntime()

        XCTAssertTrue(runtime is CompactingChatRuntime)
    }

    func testMakeChatRuntimeReturnsAgentRuntimeWhenWorkspaceToolsEnabledWithAttachedProject() {
        let appState = AppState()
        appState.updateProjectRootPath("/tmp/MyProject")
        appState.updateWorkspaceToolsEnabled(true)

        let runtime = appState.makeChatRuntime()
        XCTAssertTrue(runtime is CompactingChatRuntime)
        let agentRuntime = unwrapToAgentRuntime(runtime)

        XCTAssertNotNil(agentRuntime)
        XCTAssertTrue(agentRuntime?.toolCatalog is CompositeToolCatalog)
        XCTAssertTrue(agentRuntime?.toolExecutor is CompositeToolExecutor)
    }

    func testMakeChatRuntimeComposesWorkspaceToolsWithMCPTools() {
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
        appState.updateProjectRootPath("/tmp/MyProject")
        appState.updateWorkspaceToolsEnabled(true)

        let runtime = appState.makeChatRuntime()
        let agentRuntime = unwrapToAgentRuntime(runtime)

        XCTAssertNotNil(agentRuntime)
        XCTAssertTrue(agentRuntime?.toolCatalog is CompositeToolCatalog)
        XCTAssertTrue(agentRuntime?.toolExecutor is CompositeToolExecutor)
    }

    func testMakeChatRuntimeIncludesMutatingWorkspaceToolsWhenEnabled() async throws {
        let appState = AppState()
        appState.updateProjectRootPath("/tmp/MyProject")
        appState.updateWorkspaceMutatingToolsEnabled(true)

        let runtime = appState.makeChatRuntime()
        let agentRuntime = try XCTUnwrap(unwrapToAgentRuntime(runtime))
        let compositeCatalog = try XCTUnwrap(agentRuntime.toolCatalog as? CompositeToolCatalog)

        let toolNames = try await compositeCatalog.listTools().map(\.name)
        XCTAssertTrue(toolNames.contains("read_file"))
        XCTAssertTrue(toolNames.contains("write_file"))
        XCTAssertTrue(toolNames.contains("edit_file"))
    }

    func testMakeChatRuntimeWorkspaceReadOnlyExcludesMutatingTools() async throws {
        let appState = AppState()
        appState.updateProjectRootPath("/tmp/MyProject")
        appState.updateWorkspaceToolsEnabled(true)

        let runtime = appState.makeChatRuntime()
        let agentRuntime = try XCTUnwrap(unwrapToAgentRuntime(runtime))
        let compositeCatalog = try XCTUnwrap(agentRuntime.toolCatalog as? CompositeToolCatalog)
        let compositeExecutor = try XCTUnwrap(agentRuntime.toolExecutor as? CompositeToolExecutor)

        let toolNames = try await compositeCatalog.listTools().map(\.name)
        XCTAssertEqual(Set(toolNames), Set(WorkspaceToolCatalog.toolNames))
        XCTAssertFalse(toolNames.contains("write_file"))
        XCTAssertFalse(toolNames.contains("edit_file"))
        XCTAssertEqual(compositeExecutor.routes.count, 1)
        XCTAssertTrue(compositeExecutor.routes.first?.executor is ApprovingToolExecutor)
    }

    func testMakeChatRuntimeWorkspaceReadWriteGatesApprovalWhenNotYetGranted() throws {
        let appState = AppState()
        appState.updateProjectRootPath("/tmp/MyProject")
        appState.updateWorkspaceMutatingToolsEnabled(true)

        let runtime = appState.makeChatRuntime()
        let agentRuntime = try XCTUnwrap(unwrapToAgentRuntime(runtime))
        let compositeExecutor = try XCTUnwrap(agentRuntime.toolExecutor as? CompositeToolExecutor)

        XCTAssertEqual(compositeExecutor.routes.count, 1)
        XCTAssertTrue(compositeExecutor.routes.first?.executor is ApprovingToolExecutor)
    }

    func testMakeChatRuntimeWorkspaceReadWriteSkipsApprovalGateWhenAlreadyGranted() throws {
        let appState = AppState()
        appState.updateProjectRootPath("/tmp/MyProject")
        appState.updateWorkspaceMutatingToolsEnabled(true)
        appState.currentConversation?.mutatingToolApprovalGranted = true

        let runtime = appState.makeChatRuntime()
        let agentRuntime = try XCTUnwrap(unwrapToAgentRuntime(runtime))
        let compositeExecutor = try XCTUnwrap(agentRuntime.toolExecutor as? CompositeToolExecutor)

        XCTAssertEqual(compositeExecutor.routes.count, 1)
        XCTAssertTrue(compositeExecutor.routes.first?.executor is WorkspaceToolExecutor)
    }

    func testMakeChatRuntimeWithBaseOverrideWithoutProjectReturnsOverrideDirectly() {
        let appState = AppState()
        let recorder = RuntimeRequestRecorder()
        let override = RecordingRuntime(onStream: recorder.record)

        let runtime = appState.makeChatRuntime(baseOverride: override)

        XCTAssertTrue(runtime is RecordingRuntime)
    }

    func testMakeChatRuntimeInjectsProjectContextIntoSystemPrompt() async throws {
        let appState = AppState()
        let projectRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("LLMChatProjectRuntime_\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: projectRoot, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: projectRoot) }

        try "print(42)".write(
            to: projectRoot.appendingPathComponent("main.swift"),
            atomically: true,
            encoding: .utf8
        )

        let conversation = try requireCurrentConversation(in: appState)
        appState.conversationStore.setProjectRootPath(projectRoot.path, for: conversation)
        appState.chatViewModel.selectedModel = "test-model"
        appState.chatViewModel.inputText = "Summarize the project"

        let recorder = RuntimeRequestRecorder()
        let runtime = appState.makeChatRuntime(baseOverride: RecordingRuntime(onStream: recorder.record))

        appState.chatViewModel.send(runtime: runtime)
        try await waitForNotStreaming(appState.chatViewModel)

        let request = try XCTUnwrap(recorder.lastRequest)
        XCTAssertEqual(request.messages.first?.role, "system")
        XCTAssertTrue(request.messages.first?.content.contains(projectRoot.path) == true)
        XCTAssertTrue(request.messages.first?.content.contains("main.swift") == true)
    }

    func testUpdateProjectRootPathPersistsOnCurrentConversation() throws {
        let appState = AppState()

        appState.updateProjectRootPath("/tmp/MyProject")

        XCTAssertEqual(try requireCurrentConversation(in: appState).projectRootPath, "/tmp/MyProject")
        XCTAssertEqual(appState.currentConversationProjectRootPath, "/tmp/MyProject")
    }

    // MARK: - Chat Parameters

    // MARK: - Per-Conversation Provider Routing

    func testProviderProfileRecordedOnModelSelection() throws {
        let appState = AppState()
        let profile = ProviderProfile(
            name: "Relay",
            type: .openAICompatible,
            baseURL: "http://192.0.2.9:5801/v1",
            apiKey: ""
        )
        appState.providerProfiles = [profile]
        appState.activeProviderProfileID = profile.id

        appState.chatViewModel.selectedModel = "some-model"
        appState.currentConversation?.providerProfileID = profile.id

        XCTAssertEqual(try requireCurrentConversation(in: appState).providerProfileID, profile.id)
    }

    func testProviderRoutingFallsBackToActiveProfileWhenNothingRecorded() {
        let appState = AppState()
        appState.providerProfiles = []
        appState.activeProviderProfileID = nil
        appState.chatViewModel.selectedModel = "custom-model"

        // Nothing recorded and no catalogs: resolution falls back to the
        // active profile.
        let resolved = appState.providerProfileForCurrentModel()
        XCTAssertNil(resolved)
    }

    func testProviderProfileForCurrentModelPrefersConversationProfile() {
        let appState = AppState()
        let first = ProviderProfile(name: "First", type: .openAICompatible, baseURL: "http://first", apiKey: "")
        let second = ProviderProfile(name: "Second", type: .anthropic, baseURL: nil, apiKey: "k")
        appState.providerProfiles = [first, second]
        appState.activeProviderProfileID = first.id

        appState.chatViewModel.selectedModel = "test-model"
        appState.currentConversation?.providerProfileID = second.id

        let resolved = appState.providerProfileForCurrentModel()
        XCTAssertEqual(resolved?.id, second.id)
    }

    func testDeletingActiveProviderChoosesTheNextEnabledProfile() {
        let appState = AppState()
        let active = ProviderProfile(name: "Active", type: .openAICompatible, baseURL: "http://active")
        let disabled = ProviderProfile(
            name: "Disabled",
            type: .openAICompatible,
            baseURL: "http://disabled",
            isEnabled: false
        )
        let replacement = ProviderProfile(name: "Replacement", type: .openAICompatible, baseURL: "http://next")
        appState.providerProfiles = [active, disabled, replacement]
        appState.activeProviderProfileID = active.id
        appState.modelCatalogState.catalogs[active.id] = [ModelInfo(id: "active-model")]
        appState.modelCatalogState.health[active.id] = true

        appState.deleteProviderProfile(active)

        XCTAssertEqual(appState.providerProfiles.map(\.id), [disabled.id, replacement.id])
        XCTAssertEqual(appState.activeProviderProfileID, replacement.id)
        XCTAssertNil(appState.modelCatalogState.catalogs[active.id])
        XCTAssertNil(appState.modelCatalogState.health[active.id])
    }

    func testMCPToolGroupExpansionStateAppliesGlobalAndPerGroupChoices() {
        var state = MCPToolGroupExpansionState()

        XCTAssertTrue(state.isExpanded(groupID: "server-a/lightpanda"))

        state.setAllExpanded(false)
        XCTAssertFalse(state.isExpanded(groupID: "server-a/lightpanda"))
        XCTAssertFalse(state.isExpanded(groupID: "server-b/webdav"))

        state.setExpanded(true, for: "server-a/lightpanda")
        XCTAssertTrue(state.isExpanded(groupID: "server-a/lightpanda"))
        XCTAssertFalse(state.isExpanded(groupID: "server-b/webdav"))

        state.setAllExpanded(true)
        XCTAssertTrue(state.isExpanded(groupID: "server-a/lightpanda"))
        XCTAssertTrue(state.isExpanded(groupID: "server-b/webdav"))
    }

    func testMCPServerExpansionStateAppliesGlobalAndPerServerChoices() {
        var state = MCPServerExpansionState()
        let firstServer = UUID()
        let secondServer = UUID()

        XCTAssertFalse(state.isExpanded(serverID: firstServer))

        state.setAllExpanded(true)
        XCTAssertTrue(state.isExpanded(serverID: firstServer))
        XCTAssertTrue(state.isExpanded(serverID: secondServer))

        state.setExpanded(false, for: firstServer)
        XCTAssertFalse(state.isExpanded(serverID: firstServer))
        XCTAssertTrue(state.isExpanded(serverID: secondServer))

        state.setAllExpanded(false)
        XCTAssertFalse(state.isExpanded(serverID: firstServer))
        XCTAssertFalse(state.isExpanded(serverID: secondServer))
    }

    func testMCPToolListLayoutBoundsExpandedToolContent() {
        XCTAssertEqual(MCPToolListLayout.maximumHeight, 280)
        XCTAssertGreaterThan(MCPToolListLayout.maximumHeight, 0)
    }

    #if os(macOS)
        func testMCPToolScrollContainerBoundsAndScrollsLongContent() {
            let host = NSHostingView(
                rootView: MCPToolScrollContainer {
                    VStack(alignment: .leading) {
                        ForEach(0 ..< 64, id: \.self) { index in
                            Text("scroll demo tool \(index)")
                        }
                    }
                }
            )
            let window = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 400, height: 1000),
                styleMask: .borderless,
                backing: .buffered,
                defer: false
            )
            window.contentView = host
            host.frame = window.contentView?.bounds ?? .zero
            window.layoutIfNeeded()
            host.layoutSubtreeIfNeeded()
            RunLoop.main.run(until: Date().addingTimeInterval(0.1))

            let scrollView = firstScrollView(in: host)
            XCTAssertNotNil(scrollView)
            guard let scrollView, let documentView = scrollView.documentView else { return }

            XCTAssertLessThanOrEqual(scrollView.frame.height, MCPToolListLayout.maximumHeight)
            XCTAssertGreaterThan(documentView.frame.height, scrollView.contentView.bounds.height)

            scrollView.contentView.scroll(to: NSPoint(x: 0, y: documentView.frame.height))
            XCTAssertGreaterThan(scrollView.contentView.bounds.origin.y, 0)
        }

        private func firstScrollView(in view: NSView) -> NSScrollView? {
            if let scrollView = view as? NSScrollView {
                return scrollView
            }
            return view.subviews.lazy.compactMap(firstScrollView).first
        }
    #endif

    func testAutoCorrectRepairsStaleModelForOpenAICompatibleProfile() throws {
        let appState = AppState()
        let profile = ProviderProfile(
            name: "Local",
            type: .openAICompatible,
            baseURL: "http://127.0.0.1:5801"
        )
        appState.providerProfiles = [profile]
        appState.activeProviderProfileID = profile.id
        appState.modelCatalogState.catalogs[profile.id] = [ModelInfo(id: "available-model")]
        appState.availableModels = [ModelInfo(id: "available-model")]
        appState.chatViewModel.selectedModel = "retired-model"
        let conversation = try requireCurrentConversation(in: appState)
        conversation.selectedModel = "retired-model"
        conversation.providerProfileID = profile.id

        appState.autoCorrectSelectedModel()

        XCTAssertEqual(appState.chatViewModel.selectedModel, "available-model")
        XCTAssertEqual(conversation.selectedModel, "available-model")
        XCTAssertEqual(conversation.providerProfileID, profile.id)
    }

    func testAutoCorrectKeepsReplacementWithinConversationProfileCatalog() throws {
        let appState = AppState()
        let first = ProviderProfile(name: "First", type: .openAICompatible, baseURL: "http://first")
        let second = ProviderProfile(name: "Second", type: .openAICompatible, baseURL: "http://second")
        appState.providerProfiles = [first, second]
        appState.activeProviderProfileID = first.id
        appState.modelCatalogState.catalogs[first.id] = [ModelInfo(id: "first-model")]
        appState.modelCatalogState.catalogs[second.id] = [ModelInfo(id: "second-model")]
        appState.availableModels = [ModelInfo(id: "first-model"), ModelInfo(id: "second-model")]
        appState.chatViewModel.selectedModel = "retired-model"
        let conversation = try requireCurrentConversation(in: appState)
        conversation.selectedModel = "retired-model"
        conversation.providerProfileID = second.id

        appState.autoCorrectSelectedModel()

        XCTAssertEqual(appState.chatViewModel.selectedModel, "second-model")
        XCTAssertEqual(conversation.selectedModel, "second-model")
        XCTAssertEqual(conversation.providerProfileID, second.id)
    }

    func testNewConversationUsesDefaultChatParameters() {
        let appState = AppState()
        let vm = appState.chatViewModel

        XCTAssertEqual(vm.systemPrompt, "You are a helpful assistant.")
        XCTAssertEqual(vm.temperature, 0.7)
        XCTAssertEqual(vm.maxTokens, 8192)
        XCTAssertTrue(vm.includeReasoning)
    }

    func testUpdateChatParametersAppliesAndPersistsOnCurrentConversation() throws {
        let appState = AppState()

        appState.updateChatParameters(
            systemPrompt: "You are terse.",
            temperature: 0.2,
            maxTokens: 1024,
            includeReasoning: false
        )

        let conv = try requireCurrentConversation(in: appState)
        XCTAssertEqual(appState.chatViewModel.systemPrompt, "You are terse.")
        XCTAssertEqual(appState.chatViewModel.temperature, 0.2)
        XCTAssertEqual(appState.chatViewModel.maxTokens, 1024)
        XCTAssertFalse(appState.chatViewModel.includeReasoning)
        XCTAssertEqual(conv.systemPrompt, "You are terse.")
        XCTAssertEqual(conv.temperature, 0.2)
        XCTAssertEqual(conv.maxTokens, 1024)
        XCTAssertEqual(conv.includeReasoning, false)
    }

    func testLoadConversationAppliesPersistedChatParameters() throws {
        let appState = AppState()

        appState.chatViewModel.messages = [ChatMessage(role: "user", content: "First")]
        appState.updateChatParameters(
            systemPrompt: "You are a pirate.",
            temperature: 1.5,
            maxTokens: 4096,
            includeReasoning: false
        )
        appState.saveCurrentConversation()
        let firstConversation = try requireCurrentConversation(in: appState)

        appState.newConversation()

        XCTAssertEqual(appState.chatViewModel.systemPrompt, "You are a helpful assistant.")

        appState.loadConversation(firstConversation)

        XCTAssertEqual(appState.chatViewModel.systemPrompt, "You are a pirate.")
        XCTAssertEqual(appState.chatViewModel.temperature, 1.5)
        XCTAssertEqual(appState.chatViewModel.maxTokens, 4096)
        XCTAssertFalse(appState.chatViewModel.includeReasoning)
    }

    func testLoadConversationRestoresPerConversationProjectAndWorkspaceSettings() throws {
        let appState = AppState()

        appState.updateProjectRootPath("/tmp/FirstProject")
        appState.updateWorkspaceMutatingToolsEnabled(true)
        appState.chatViewModel.messages = [ChatMessage(role: "user", content: "First")]
        appState.saveCurrentConversation()
        let firstConversation = try requireCurrentConversation(in: appState)

        appState.newConversation()
        appState.updateProjectRootPath("/tmp/SecondProject")
        appState.updateWorkspaceToolsEnabled(true)
        let secondConversation = try requireCurrentConversation(in: appState)

        appState.loadConversation(firstConversation)

        XCTAssertEqual(appState.currentConversationProjectRootPath, "/tmp/FirstProject")
        XCTAssertTrue(appState.currentConversationWorkspaceToolsEnabled)
        XCTAssertTrue(appState.currentConversationWorkspaceMutatingToolsEnabled)

        appState.loadConversation(secondConversation)

        XCTAssertEqual(appState.currentConversationProjectRootPath, "/tmp/SecondProject")
        XCTAssertTrue(appState.currentConversationWorkspaceToolsEnabled)
        XCTAssertFalse(appState.currentConversationWorkspaceMutatingToolsEnabled)
    }

    /// Unwraps runtime decorators (compaction, project context) to reach the
    /// composed AgentRuntime under test.
    private func unwrapToAgentRuntime(_ runtime: any ChatRuntime) -> AgentRuntime? {
        var current = runtime
        for _ in 0 ..< 4 {
            if let agent = current as? AgentRuntime {
                return agent
            }
            if let compacting = current as? CompactingChatRuntime {
                current = compacting.base
            } else if let context = current as? ProjectContextChatRuntime {
                current = context.base
            } else {
                return nil
            }
        }
        return nil
    }

    private func unwrapToProviderRuntime(_ runtime: any ChatRuntime) -> ProviderChatRuntime? {
        var current = runtime
        for _ in 0 ..< 4 {
            if let provider = current as? ProviderChatRuntime {
                return provider
            }
            if let compacting = current as? CompactingChatRuntime {
                current = compacting.base
            } else if let context = current as? ProjectContextChatRuntime {
                current = context.base
            } else {
                return nil
            }
        }
        return nil
    }

    private func requireCurrentConversation(in appState: AppState) throws -> ConversationRecord {
        let currentID = try XCTUnwrap(appState.currentConversationID)
        return try XCTUnwrap(appState.conversationStore.conversations.first(where: { $0.id == currentID }))
    }

    private func waitForNotStreaming(_ vm: ChatViewModel, timeout: TimeInterval = 5) async throws {
        let deadline = Date().addingTimeInterval(timeout)
        while vm.isStreaming {
            if Date() > deadline {
                XCTFail("Timed out waiting for stream to finish")
                return
            }
            try await Task.sleep(nanoseconds: 10_000_000)
        }
    }
}

private final class RuntimeRequestRecorder: @unchecked Sendable {
    private let lock = NSLock()
    private var requests: [ChatCompletionRequest] = []

    var lastRequest: ChatCompletionRequest? {
        lock.withLock { requests.last }
    }

    func record(_ request: ChatCompletionRequest) {
        lock.withLock {
            requests.append(request)
        }
    }
}

private struct RecordingRuntime: ChatRuntime {
    var onStream: @Sendable (ChatCompletionRequest) -> Void

    func stream(_ request: ChatCompletionRequest) -> AsyncThrowingStream<ChatRuntimeEvent, Error> {
        onStream(request)
        return AsyncThrowingStream { continuation in
            continuation.yield(.contentDelta("ok"))
            continuation.finish()
        }
    }
}
