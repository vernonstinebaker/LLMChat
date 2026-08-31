@testable import LLMChatKit
import XCTest

// MARK: - Model Catalog Fetcher Tests

final class ModelCatalogFetcherTests: XCTestCase {
    func testAnthropicFetchModelsParsesList() async throws {
        MockURLProtocol.requestHandler = { request in
            XCTAssertEqual(request.value(forHTTPHeaderField: "x-api-key"), "test-key")
            XCTAssertEqual(request.value(forHTTPHeaderField: "anthropic-version"), AnthropicProvider.anthropicVersion)
            let response = MockURLProtocol.makeResponse(
                urlString: "https://api.anthropic.com/v1/models",
                status: 200
            )
            let body = """
            {"data":[{"id":"claude-sonnet-4-5","display_name":"Claude Sonnet 4.5"},{"id":"claude-opus-4-5"}]}
            """
            return (response, body.data(using: .utf8))
        }
        let provider = AnthropicProvider(
            apiKey: "test-key",
            sessionConfiguration: MockURLProtocol.makeSessionConfig()
        )

        let models = try await provider.fetchModels()

        XCTAssertEqual(models.map(\.id), ["claude-sonnet-4-5", "claude-opus-4-5"])
    }

    func testAnthropicFetchModelsFailureThrows() async {
        MockURLProtocol.requestHandler = { _ in
            let response = MockURLProtocol.makeResponse(
                urlString: "https://api.anthropic.com/v1/models",
                status: 401
            )
            return (response, Data())
        }
        let provider = AnthropicProvider(
            apiKey: "bad-key",
            sessionConfiguration: MockURLProtocol.makeSessionConfig()
        )

        do {
            _ = try await provider.fetchModels()
            XCTFail("Expected throw")
        } catch {
            // expected
        }
    }

    func testGeminiFetchModelsParsesList() async throws {
        MockURLProtocol.requestHandler = { _ in
            let response = MockURLProtocol.makeResponse(
                urlString: "https://generativelanguage.googleapis.com/v1beta/models?pageSize=200",
                status: 200
            )
            let body = """
            {"models":[{"name":"models/gemini-2.5-pro","supportedGenerationMethods":["generateContent"]}]}
            """
            return (response, body.data(using: .utf8))
        }
        let provider = GeminiProvider(
            apiKey: "test-key",
            sessionConfiguration: MockURLProtocol.makeSessionConfig()
        )

        let models = try await provider.fetchModels()

        XCTAssertEqual(models.map(\.id), ["models/gemini-2.5-pro"])
    }
}

// MARK: - Model Auto-Correct Tests

final class ModelAutoCorrectorTests: XCTestCase {
    private let available = ["gemini-2.5-pro", "claude-sonnet-4-5", "local-llama"]

    func testValidSelectionUntouched() {
        let corrected = ModelAutoCorrector.correct(
            selected: "claude-sonnet-4-5",
            available: available,
            favorites: ["gemini-2.5-pro"]
        )
        XCTAssertNil(corrected)
    }

    func testStaleSelectionFallsBackToFavorite() {
        let corrected = ModelAutoCorrector.correct(
            selected: "retired-model",
            available: available,
            favorites: ["gemini-2.5-pro"]
        )
        XCTAssertEqual(corrected, "gemini-2.5-pro")
    }

    func testStaleSelectionFallsBackToFirstAvailable() {
        let corrected = ModelAutoCorrector.correct(
            selected: "retired-model",
            available: available,
            favorites: []
        )
        XCTAssertEqual(corrected, "gemini-2.5-pro")
    }

    func testEmptyAvailableReturnsNil() {
        let corrected = ModelAutoCorrector.correct(
            selected: "anything",
            available: [],
            favorites: ["x"]
        )
        XCTAssertNil(corrected)
    }
}
