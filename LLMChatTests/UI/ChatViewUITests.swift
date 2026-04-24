import LLMChatKit
import XCTest

// MARK: - ChatView UI Tests

final class ChatViewUITests: XCTestCase {
    var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["--uitesting"]
        app.launch()
    }

    override func tearDownWithError() throws {
        app = nil
    }

    // MARK: - Launch

    func testAppLaunchesSuccessfully() {
        XCTAssertTrue(app.navigationBars["LLMChat"].exists)
    }

    // MARK: - Empty State

    func testEmptyStateVisible() {
        let emptyState = app.staticTexts["chat.emptyState"]
        XCTAssertTrue(emptyState.waitForExistence(timeout: 2))
    }

    // MARK: - Model Selector

    func testModelSelectorExists() {
        let selector = app.buttons["chat.modelSelector"]
        XCTAssertTrue(selector.waitForExistence(timeout: 2))
    }

    func testModelPickerOpensFromSelector() {
        let selector = app.buttons["chat.modelSelector"]
        XCTAssertTrue(selector.waitForExistence(timeout: 2))
        selector.tap()
        let picker = app.descendants(matching: .any)["modelPicker.root"]
        XCTAssertTrue(picker.waitForExistence(timeout: 5))
    }

    // MARK: - Input & Send

    func testInputFieldHasAccessibilityId() {
        let input = app.textFields.matching(identifier: "chat.input").firstMatch
        XCTAssertTrue(input.waitForExistence(timeout: 2))
    }

    func testSendButtonHasAccessibilityId() {
        let button = app.buttons["chat.sendButton"]
        XCTAssertTrue(button.waitForExistence(timeout: 2))
    }

    func testSendButtonDisabledWithNoModel() {
        // No model selected on fresh launch → send button disabled
        let button = app.buttons["chat.sendButton"]
        XCTAssertTrue(button.waitForExistence(timeout: 2))
        XCTAssertFalse(button.isEnabled)
    }

    // MARK: - New Conversation

    func testNewConversationButtonDisabledWhenEmpty() {
        // On fresh launch with no messages, new-conversation button should be disabled
        let newConvButton = app.navigationBars["LLMChat"].buttons["square.and.pencil"]
        if newConvButton.exists {
            XCTAssertFalse(newConvButton.isEnabled)
        } else {
            // Check by index (leading button is new-conv, trailing is gear)
            let leading = app.navigationBars["LLMChat"].buttons.element(boundBy: 0)
            XCTAssertFalse(leading.isEnabled)
        }
    }

    // MARK: - Chat Settings (left sidebar)

    func testChatSettingsSheetOpens() {
        let sliderButton = app.navigationBars["LLMChat"].buttons["slider.horizontal.3"]
        if sliderButton.exists {
            sliderButton.tap()
        } else {
            app.navigationBars["LLMChat"].buttons.element(boundBy: 0).tap()
        }
        XCTAssertTrue(app.navigationBars["Chat Settings"].waitForExistence(timeout: 2))
    }

    func testChatSettingsSheetDismisses() {
        let sliderButton = app.navigationBars["LLMChat"].buttons["slider.horizontal.3"]
        if sliderButton.exists {
            sliderButton.tap()
        } else {
            app.navigationBars["LLMChat"].buttons.element(boundBy: 0).tap()
        }
        XCTAssertTrue(app.navigationBars["Chat Settings"].waitForExistence(timeout: 2))
        app.navigationBars["Chat Settings"].buttons["Done"].tap()
        XCTAssertTrue(app.navigationBars["LLMChat"].waitForExistence(timeout: 2))
    }

    // MARK: - Settings

    func testSettingsSheetOpens() {
        let gearButton = app.navigationBars["LLMChat"].buttons["gear"]
        if gearButton.exists {
            gearButton.tap()
        } else {
            app.navigationBars["LLMChat"].buttons.element(boundBy: 1).tap()
        }
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 2))
    }

    func testSettingsSheetDismisses() {
        let gearButton = app.navigationBars["LLMChat"].buttons["gear"]
        if gearButton.exists {
            gearButton.tap()
        } else {
            app.navigationBars["LLMChat"].buttons.element(boundBy: 1).tap()
        }
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 2))
        app.navigationBars["Settings"].buttons["Done"].tap()
        XCTAssertTrue(app.navigationBars["LLMChat"].waitForExistence(timeout: 2))
    }

    func testConfiguredMCPServerCanBeActivatedForConversation() {
        let serverName = "WeatherServer"

        openSettings()

        let configuredServers = app.buttons["settings.configuredMCPServers"]
        XCTAssertTrue(configuredServers.waitForExistence(timeout: 2))
        configuredServers.tap()

        let addServerButton = app.buttons["mcp.addServer"]
        XCTAssertTrue(addServerButton.waitForExistence(timeout: 2))
        addServerButton.tap()

        let labelField = app.textFields["mcp.edit.label"]
        XCTAssertTrue(labelField.waitForExistence(timeout: 2))
        labelField.tap()
        labelField.typeText(serverName)

        let urlField = app.textFields["mcp.edit.url"]
        XCTAssertTrue(urlField.waitForExistence(timeout: 2))
        urlField.tap()
        urlField.typeText("http://localhost:8123")

        let saveButton = app.buttons["mcp.edit.save"]
        XCTAssertTrue(saveButton.waitForExistence(timeout: 2))
        saveButton.tap()

        XCTAssertTrue(app.buttons["mcp.configured.\(serverName)"].waitForExistence(timeout: 2))
        app.navigationBars["MCP Servers"].buttons["Done"].tap()
        app.navigationBars["Settings"].buttons["Done"].tap()

        let sliderButton = app.navigationBars["LLMChat"].buttons["slider.horizontal.3"]
        if sliderButton.exists {
            sliderButton.tap()
        } else {
            app.navigationBars["LLMChat"].buttons.element(boundBy: 0).tap()
        }

        XCTAssertTrue(app.navigationBars["Chat Settings"].waitForExistence(timeout: 2))

        let mcpToolsButton = app.buttons["chatSettings.mcpTools"]
        XCTAssertTrue(mcpToolsButton.waitForExistence(timeout: 2))
        mcpToolsButton.tap()

        XCTAssertTrue(app.navigationBars["MCP Tools"].waitForExistence(timeout: 2))

        let activateButton = app.buttons["mcp.activate.\(serverName)"]
        XCTAssertTrue(activateButton.waitForExistence(timeout: 2))
        activateButton.tap()

        let activeCount = app.staticTexts["mcp.activeCount"]
        XCTAssertTrue(activeCount.waitForExistence(timeout: 2))
        let predicate = NSPredicate(format: "label == %@", "Active Servers: 1")
        let expectation = XCTNSPredicateExpectation(predicate: predicate, object: activeCount)
        XCTAssertEqual(XCTWaiter.wait(for: [expectation], timeout: 2), .completed)
    }

    private func openSettings() {
        let gearButton = app.navigationBars["LLMChat"].buttons["gear"]
        if gearButton.exists {
            gearButton.tap()
        } else {
            app.navigationBars["LLMChat"].buttons.element(boundBy: 1).tap()
        }
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 2))
    }
}
