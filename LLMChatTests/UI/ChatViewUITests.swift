import XCTest

@MainActor
final class ChatViewUITests: XCTestCase {
    private var app: XCUIApplication!
    private var server: MockLLMServer!

    override func setUp() async throws {
        try await super.setUp()
        continueAfterFailure = false
        server = MockLLMServer()
    }

    override func tearDown() async throws {
        app?.terminate()
        if let server {
            await server.stop()
        }
        app = nil
        server = nil
        try await super.tearDown()
    }

    func testAppLaunchesSuccessfully() async throws {
        try await launchApp(events: TestFixtures.chatCompletionStreamEvents)
        XCTAssertTrue(app.navigationBars["LLMChat"].waitForExistence(timeout: 5))
    }

    func testEmptyStateVisible() async throws {
        try await launchApp(events: TestFixtures.chatCompletionStreamEvents)
        XCTAssertTrue(app.staticTexts["chat.emptyState"].waitForExistence(timeout: 5))
    }

    func testModelSelectorExists() async throws {
        try await launchApp(events: TestFixtures.chatCompletionStreamEvents)
        XCTAssertTrue(app.buttons["chat.modelSelector"].waitForExistence(timeout: 5))
    }

    func testModelPickerOpensFromSelector() async throws {
        try await launchApp(events: TestFixtures.chatCompletionStreamEvents)

        let selector = app.buttons["chat.modelSelector"]
        XCTAssertTrue(selector.waitForExistence(timeout: 5))
        selector.tap()

        let picker = app.descendants(matching: .any)["modelPicker.root"]
        XCTAssertTrue(picker.waitForExistence(timeout: 5))
    }

    func testInputFieldHasAccessibilityId() async throws {
        try await launchApp(events: TestFixtures.chatCompletionStreamEvents)
        XCTAssertTrue(app.textFields.matching(identifier: "chat.input").firstMatch.waitForExistence(timeout: 5))
    }

    func testSendButtonHasAccessibilityId() async throws {
        try await launchApp(events: TestFixtures.chatCompletionStreamEvents)
        XCTAssertTrue(app.buttons["chat.sendButton"].waitForExistence(timeout: 5))
    }

    func testSendButtonDisabledWithNoModel() async throws {
        try await launchApp(events: TestFixtures.chatCompletionStreamEvents)

        let button = app.buttons["chat.sendButton"]
        XCTAssertTrue(button.waitForExistence(timeout: 5))
        XCTAssertFalse(button.isEnabled)
    }

    func testStructuredReasoningRendersCollapsedThinkingAndResponse() async throws {
        try await launchApp(
            events: TestFixtures.structuredReasoningStreamEvents,
            selectedModel: "mlx-community/Phi-4-mini-reasoning-MLX-4bit"
        )
        try sendMessage("Why is the sky blue?")

        let thinkingToggle = thinkingToggleButton()
        XCTAssertTrue(thinkingToggle.waitForExistence(timeout: 5))
        XCTAssertFalse(element(containing: "step 1 step 2").exists)
        XCTAssertTrue(element(containing: "final answer").waitForExistence(timeout: 5))

        thinkingToggle.tap()
        XCTAssertTrue(element(containing: "step 1 step 2").waitForExistence(timeout: 5))
    }

    func testSimpleChatStillShowsResponse() async throws {
        try await launchApp(
            events: TestFixtures.chatCompletionStreamEvents,
            selectedModel: "mlx-community/Llama-3.2-3B-4bit"
        )
        try sendMessage("Say hello")

        XCTAssertTrue(element(containing: "Hello there!").waitForExistence(timeout: 5))
    }

    func testStructuredReasoningStillShowsCollapsedThinkingAndResponse() async throws {
        try await launchApp(
            events: TestFixtures.structuredReasoningStreamEvents,
            selectedModel: "mlx-community/Phi-4-mini-reasoning-MLX-4bit"
        )
        try sendMessage("Why is the sky blue?")

        let thinkingToggle = thinkingToggleButton()
        XCTAssertTrue(thinkingToggle.waitForExistence(timeout: 5))
        XCTAssertFalse(element(containing: "step 1 step 2").exists)
        XCTAssertTrue(element(containing: "final answer").waitForExistence(timeout: 5))

        thinkingToggle.tap()
        XCTAssertTrue(element(containing: "step 1 step 2").waitForExistence(timeout: 5))
    }

    func testGenericReasoningOnlyShowsExpandedThinkingWithoutToggle() async throws {
        try await launchApp(
            events: TestFixtures.genericReasoningOnlyStreamEvents,
            selectedModel: "mlx-community/Phi-4-mini-reasoning-MLX-4bit"
        )
        try sendMessage("Say Hi!")

        let visibleThinking = element(containing: "Okay, so the user wants me to say hi.")
        XCTAssertTrue(visibleThinking.waitForExistence(timeout: 5))
        XCTAssertFalse(thinkingToggleButton().exists)
    }

    func testInvertedReasoningShowsCollapsedThinkingAndSeparateResponse() async throws {
        try await launchApp(
            events: TestFixtures.invertedReasoningStreamEvents,
            selectedModel: "mlx-community/Qwen3.5-9B-MLX-4bit"
        )
        try sendMessage("What is 2+2?")

        let thinkingToggle = thinkingToggleButton()
        XCTAssertTrue(thinkingToggle.waitForExistence(timeout: 5))
        XCTAssertTrue(exactLabelElement("4").waitForExistence(timeout: 5))

        thinkingToggle.tap()
        let thinkingText = element(containing: "Thinking Process")
        XCTAssertTrue(thinkingText.waitForExistence(timeout: 5))
    }

    func testNewConversationButtonDisabledWhenEmpty() async throws {
        try await launchApp(events: TestFixtures.chatCompletionStreamEvents)

        let newConvButton = app.navigationBars["LLMChat"].buttons["square.and.pencil"]
        if newConvButton.exists {
            XCTAssertFalse(newConvButton.isEnabled)
        } else {
            let leading = app.navigationBars["LLMChat"].buttons.element(boundBy: 0)
            XCTAssertFalse(leading.isEnabled)
        }
    }

    func testChatSettingsSheetOpens() async throws {
        try await launchApp(events: TestFixtures.chatCompletionStreamEvents)
        openChatSettings()
        XCTAssertTrue(app.navigationBars["Chat Settings"].waitForExistence(timeout: 5))
    }

    func testChatSettingsSheetDismisses() async throws {
        try await launchApp(events: TestFixtures.chatCompletionStreamEvents)
        openChatSettings()
        XCTAssertTrue(app.navigationBars["Chat Settings"].waitForExistence(timeout: 5))
        app.navigationBars["Chat Settings"].buttons["Done"].tap()
        XCTAssertTrue(app.navigationBars["LLMChat"].waitForExistence(timeout: 5))
    }

    func testSettingsSheetOpens() async throws {
        try await launchApp(events: TestFixtures.chatCompletionStreamEvents)
        openSettings()
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 5))
    }

    func testSettingsSheetDismisses() async throws {
        try await launchApp(events: TestFixtures.chatCompletionStreamEvents)
        openSettings()
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 5))
        app.navigationBars["Settings"].buttons["Done"].tap()
        XCTAssertTrue(app.navigationBars["LLMChat"].waitForExistence(timeout: 5))
    }

    func testConfiguredMCPServerCanBeActivatedForConversation() async throws {
        try await launchApp(events: TestFixtures.chatCompletionStreamEvents)

        let serverName = "WeatherServer"
        let mcpURL = "http://127.0.0.1:\(await server.port)/mcp"

        openSettings()

        let configuredServers = app.buttons["settings.configuredMCPServers"]
        XCTAssertTrue(configuredServers.waitForExistence(timeout: 5))
        configuredServers.tap()

        let addServerButton = app.buttons["mcp.addServer"]
        XCTAssertTrue(addServerButton.waitForExistence(timeout: 5))
        addServerButton.tap()

        let labelField = app.textFields["mcp.edit.label"]
        XCTAssertTrue(labelField.waitForExistence(timeout: 5))
        labelField.tap()
        labelField.typeText(serverName)

        let urlField = app.textFields["mcp.edit.url"]
        XCTAssertTrue(urlField.waitForExistence(timeout: 5))
        urlField.tap()
        urlField.typeText(mcpURL)

        let testConnectionButton = app.buttons["Test Connection"]
        XCTAssertTrue(testConnectionButton.waitForExistence(timeout: 5))
        testConnectionButton.tap()

        let connectionSucceeded = app.staticTexts.containing(
            NSPredicate(format: "label CONTAINS %@", "Connected successfully")
        ).firstMatch
        XCTAssertTrue(connectionSucceeded.waitForExistence(timeout: 5))

        let saveButton = app.buttons["mcp.edit.save"]
        XCTAssertTrue(saveButton.waitForExistence(timeout: 5))
        XCTAssertTrue(saveButton.isEnabled)
        saveButton.tap()

        XCTAssertTrue(app.buttons["mcp.configured.\(serverName)"].waitForExistence(timeout: 5))
        app.navigationBars["MCP Servers"].buttons["Done"].tap()
        app.navigationBars["Settings"].buttons["Done"].tap()

        openChatSettings()

        let mcpToolsButton = app.buttons["chatSettings.mcpTools"]
        XCTAssertTrue(mcpToolsButton.waitForExistence(timeout: 5))
        mcpToolsButton.tap()

        XCTAssertTrue(app.navigationBars["MCP Tools"].waitForExistence(timeout: 5))

        let activateButton = app.buttons["mcp.activate.\(serverName)"]
        XCTAssertTrue(activateButton.waitForExistence(timeout: 5))
        activateButton.tap()

        let activeCount = app.staticTexts["mcp.activeCount"]
        XCTAssertTrue(activeCount.waitForExistence(timeout: 5))
        let predicate = NSPredicate(format: "label == %@", "Active Servers: 1")
        let expectation = XCTNSPredicateExpectation(predicate: predicate, object: activeCount)
        XCTAssertEqual(XCTWaiter.wait(for: [expectation], timeout: 5), .completed)
    }

    func testAgentToolCallShowsToolStatusThenFinalAnswer() async throws {
        try await launchApp(
            eventBatches: [toolCallStreamEvents, finalAnswerStreamEvents],
            selectedModel: "mlx-community/Llama-3.2-3B-4bit"
        )

        try await configureAndActivateMCPServer(named: "WeatherServer")
        try sendMessage("What is the weather?")

        XCTAssertTrue(element(containing: "Calling tool: get_weather").waitForExistence(timeout: 5))
        XCTAssertTrue(element(containing: "The weather is Sunny").waitForExistence(timeout: 5))
    }

    func testNarratedToolRepairTextNeverAppearsInChat() async throws {
        try await launchApp(
            eventBatches: [narratedToolPlanStreamEvents, toolCallStreamEvents, finalAnswerStreamEvents],
            selectedModel: "mlx-community/Llama-3.2-3B-4bit"
        )

        try await configureAndActivateMCPServer(named: "WeatherServer")
        try sendMessage("What is the weather?")

        XCTAssertTrue(element(containing: "The weather is Sunny").waitForExistence(timeout: 5))
        XCTAssertFalse(element(containing: "I'll use get_weather").exists)
        XCTAssertFalse(element(containing: "Do not describe the plan again").exists)
    }

    func testActiveMCPConversationCanStillReceiveDirectAnswerWithoutToolCall() async throws {
        try await launchApp(
            events: directAnswerStreamEvents,
            selectedModel: "mlx-community/Llama-3.2-3B-4bit"
        )

        try await configureAndActivateMCPServer(named: "WeatherServer")
        try sendMessage("Answer directly")

        XCTAssertTrue(element(containing: "Here is a direct answer.").waitForExistence(timeout: 5))
        XCTAssertFalse(element(containing: "Calling tool:").exists)
    }

    private func launchApp(
        events: [String] = TestFixtures.chatCompletionStreamEvents,
        eventBatches: [[String]]? = nil,
        selectedModel: String? = nil
    ) async throws {
        await server.registerRoutes()
        if let eventBatches {
            await server.setChatStreamEventBatches(eventBatches)
        } else {
            await server.setChatStreamEvents(events)
        }
        let port = try await server.start(onPort: 0)

        app = XCUIApplication()
        app.launchArguments = ["--uitesting"]
        app.launchEnvironment["TEST_SERVER_URL"] = "http://127.0.0.1:\(port)"
        if let selectedModel {
            app.launchEnvironment["TEST_SELECTED_MODEL"] = selectedModel
        }
        app.launch()

        XCTAssertTrue(app.navigationBars["LLMChat"].waitForExistence(timeout: 5))
    }

    private func configureAndActivateMCPServer(named serverName: String) async throws {
        let mcpURL = "http://127.0.0.1:\(await server.port)/mcp"

        openSettings()

        let configuredServers = app.buttons["settings.configuredMCPServers"]
        XCTAssertTrue(configuredServers.waitForExistence(timeout: 5))
        configuredServers.tap()

        let addServerButton = app.buttons["mcp.addServer"]
        XCTAssertTrue(addServerButton.waitForExistence(timeout: 5))
        addServerButton.tap()

        let labelField = app.textFields["mcp.edit.label"]
        XCTAssertTrue(labelField.waitForExistence(timeout: 5))
        labelField.tap()
        labelField.typeText(serverName)

        let urlField = app.textFields["mcp.edit.url"]
        XCTAssertTrue(urlField.waitForExistence(timeout: 5))
        urlField.tap()
        urlField.typeText(mcpURL)

        let testConnectionButton = app.buttons["Test Connection"]
        XCTAssertTrue(testConnectionButton.waitForExistence(timeout: 5))
        testConnectionButton.tap()

        let connectionSucceeded = app.staticTexts.containing(
            NSPredicate(format: "label CONTAINS %@", "Connected successfully")
        ).firstMatch
        XCTAssertTrue(connectionSucceeded.waitForExistence(timeout: 5))

        let saveButton = app.buttons["mcp.edit.save"]
        XCTAssertTrue(saveButton.waitForExistence(timeout: 5))
        XCTAssertTrue(saveButton.isEnabled)
        saveButton.tap()

        XCTAssertTrue(app.buttons["mcp.configured.\(serverName)"].waitForExistence(timeout: 5))
        app.navigationBars["MCP Servers"].buttons["Done"].tap()
        app.navigationBars["Settings"].buttons["Done"].tap()

        openChatSettings()

        let mcpToolsButton = app.buttons["chatSettings.mcpTools"]
        XCTAssertTrue(mcpToolsButton.waitForExistence(timeout: 5))
        mcpToolsButton.tap()

        XCTAssertTrue(app.navigationBars["MCP Tools"].waitForExistence(timeout: 5))

        let activateButton = app.buttons["mcp.activate.\(serverName)"]
        XCTAssertTrue(activateButton.waitForExistence(timeout: 5))
        activateButton.tap()

        let activeCount = app.staticTexts["mcp.activeCount"]
        XCTAssertTrue(activeCount.waitForExistence(timeout: 5))
        let predicate = NSPredicate(format: "label == %@", "Active Servers: 1")
        let expectation = XCTNSPredicateExpectation(predicate: predicate, object: activeCount)
        XCTAssertEqual(XCTWaiter.wait(for: [expectation], timeout: 5), .completed)

        app.navigationBars["MCP Tools"].buttons["Done"].tap()
        app.navigationBars["Chat Settings"].buttons["Done"].tap()
    }

    private func sendMessage(_ text: String) throws {
        let inputField = app.textFields["chat.input"]
        XCTAssertTrue(inputField.waitForExistence(timeout: 5))
        inputField.tap()
        inputField.typeText(text)

        let sendButton = app.buttons["chat.sendButton"]
        XCTAssertTrue(sendButton.waitForExistence(timeout: 5))
        XCTAssertTrue(sendButton.isEnabled)
        sendButton.tap()
    }

    private func thinkingToggleButton() -> XCUIElement {
        app.buttons.matching(
            NSPredicate(format: "identifier == %@ OR label == %@", "chat.thinkingToggle", "Thinking")
        ).firstMatch
    }

    private func element(containing text: String) -> XCUIElement {
        app.descendants(matching: .any).matching(
            NSPredicate(format: "label CONTAINS %@", text)
        ).firstMatch
    }

    private func exactLabelElement(_ text: String) -> XCUIElement {
        app.descendants(matching: .any).matching(
            NSPredicate(format: "label == %@", text)
        ).firstMatch
    }

    private func openChatSettings() {
        let sliderButton = app.navigationBars["LLMChat"].buttons["slider.horizontal.3"]
        if sliderButton.exists {
            sliderButton.tap()
        } else {
            app.navigationBars["LLMChat"].buttons.element(boundBy: 0).tap()
        }
    }

    private func openSettings() {
        let gearButton = app.navigationBars["LLMChat"].buttons["gear"]
        if gearButton.exists {
            gearButton.tap()
        } else {
            app.navigationBars["LLMChat"].buttons.element(boundBy: 1).tap()
        }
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

    private var narratedToolPlanStreamEvents: [String] {
        [
            "data: {\"id\":\"chatcmpl-plan\",\"object\":\"chat.completion.chunk\",\"created\":1700000000,\"model\":\"test-model\",\"choices\":[{\"index\":0,\"delta\":{\"role\":\"assistant\"},\"finish_reason\":null}]}\n\n",
            "data: {\"id\":\"chatcmpl-plan\",\"object\":\"chat.completion.chunk\",\"created\":1700000000,\"model\":\"test-model\",\"choices\":[{\"index\":0,\"delta\":{\"content\":\"I'll use get_weather to check.\"},\"finish_reason\":null}]}\n\n",
            "data: {\"id\":\"chatcmpl-plan\",\"object\":\"chat.completion.chunk\",\"created\":1700000000,\"model\":\"test-model\",\"choices\":[{\"index\":0,\"delta\":{},\"finish_reason\":\"stop\"}]}\n\n",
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
}
