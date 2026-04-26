import XCTest

@MainActor
final class CodeRenderingUITests: XCTestCase {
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

    func testAssistantCodeResponseStillAppearsInChat() async throws {
        try await launchApp(
            events: TestFixtures.codeBlockStreamEvents,
            selectedModel: "mlx-community/Llama-3.2-3B-4bit"
        )

        try sendMessage("Show me Swift code")

        XCTAssertTrue(element(containing: "Here is Swift code:").waitForExistence(timeout: 5))
        XCTAssertTrue(element(containing: "let greeting = \"Hello\"").waitForExistence(timeout: 5))
        XCTAssertTrue(element(containing: "print(greeting)").waitForExistence(timeout: 5))
    }

    private func launchApp(events: [String], selectedModel: String) async throws {
        await server.registerRoutes()
        await server.setChatStreamEvents(events)
        let port = try await server.start(onPort: 0)

        app = XCUIApplication()
        app.launchArguments = ["--uitesting"]
        app.launchEnvironment["TEST_SERVER_URL"] = "http://127.0.0.1:\(port)"
        app.launchEnvironment["TEST_SELECTED_MODEL"] = selectedModel
        app.launch()

        XCTAssertTrue(app.navigationBars["LLMChat"].waitForExistence(timeout: 5))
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

    private func element(containing text: String) -> XCUIElement {
        app.descendants(matching: .any).matching(
            NSPredicate(format: "label CONTAINS %@", text)
        ).firstMatch
    }
}
