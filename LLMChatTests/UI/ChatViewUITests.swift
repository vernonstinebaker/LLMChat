import XCTest
import LLMChatKit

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
        XCTAssertTrue(app.navigationBars["Select Model"].waitForExistence(timeout: 2))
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

    // MARK: - Chat Settings

    func testChatSettingsSheetOpens() {
        // The slider button opens the chat settings sheet
        let sliderButton = app.navigationBars["LLMChat"].buttons["slider.horizontal.3"]
        if sliderButton.exists {
            sliderButton.tap()
        } else {
            // Fallback: first nav-bar button is leading (slider)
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
            // Gear is the trailing (last) button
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
}
