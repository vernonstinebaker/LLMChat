@testable import LLMChat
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

// MARK: - ModelCatalogState Status Tests

@MainActor
final class ModelCatalogStateTests: XCTestCase {
    func testStatusTransitionsSynchronizeCatalogsAndHealth() {
        let state = ModelCatalogState()
        let profileID = UUID()
        let models = [ModelInfo(id: "gpt-4o"), ModelInfo(id: "claude-sonnet-4-5")]

        XCTAssertEqual(state.status(for: profileID), .idle)
        XCTAssertNil(state.catalogs[profileID])
        XCTAssertNil(state.health[profileID])

        state.statuses[profileID] = .loading
        XCTAssertEqual(state.status(for: profileID), .loading)
        XCTAssertNil(state.catalogs[profileID])
        XCTAssertNil(state.health[profileID])

        state.statuses[profileID] = .loaded(models)
        XCTAssertEqual(state.status(for: profileID), .loaded(models))
        XCTAssertEqual(state.catalogs[profileID], models)
        XCTAssertEqual(state.health[profileID], true)

        state.statuses[profileID] = .failed("Connection refused")
        XCTAssertEqual(state.status(for: profileID), .failed("Connection refused"))
        XCTAssertNil(state.catalogs[profileID])
        XCTAssertEqual(state.health[profileID], false)

        state.statuses[profileID] = .idle
        XCTAssertEqual(state.status(for: profileID), .idle)
        XCTAssertNil(state.catalogs[profileID])
        XCTAssertNil(state.health[profileID])
    }

    func testLegacyCatalogsAndHealthWritersUpdateStatuses() {
        let state = ModelCatalogState()
        let profileID = UUID()
        let models = [ModelInfo(id: "local-model")]

        state.catalogs[profileID] = models
        XCTAssertEqual(state.status(for: profileID), .loaded(models))
        XCTAssertEqual(state.health[profileID], true)

        state.health[profileID] = true
        XCTAssertEqual(state.status(for: profileID), .loaded(models))

        state.health[profileID] = false
        XCTAssertEqual(state.health[profileID], false)
        if case .failed = state.status(for: profileID) {
            // expected
        } else {
            XCTFail("Expected .failed status after health = false")
        }

        state.catalogs[profileID] = nil
        state.health[profileID] = nil
        XCTAssertEqual(state.status(for: profileID), .idle)
    }

    func testCatalogsSetterPreservesOtherProviderLoadingAndFailedStatuses() {
        let state = ModelCatalogState()
        let loadingID = UUID()
        let failedID = UUID()
        let loadedID = UUID()

        state.statuses[loadingID] = .loading
        state.statuses[failedID] = .failed("timeout")
        state.catalogs[loadedID] = [ModelInfo(id: "m1")]

        XCTAssertEqual(state.status(for: loadingID), .loading)
        XCTAssertEqual(state.status(for: failedID), .failed("timeout"))
        XCTAssertEqual(state.status(for: loadedID), .loaded([ModelInfo(id: "m1")]))
    }

    func testFetchModelsFailureRecordsFailedStatus() async {
        let appState = AppState()
        let profile = ProviderProfile(
            name: "Unreachable",
            type: .openAICompatible,
            baseURL: "http://127.0.0.1:1"
        )
        appState.providerProfiles = [profile]

        do {
            _ = try await appState.fetchModels(for: profile)
            XCTFail("Expected fetchModels to fail for unreachable port")
        } catch {
            // expected
        }

        if case let .failed(message) = appState.modelCatalogState.status(for: profile.id) {
            XCTAssertFalse(message.isEmpty)
        } else {
            XCTFail("Expected .failed status")
        }
        XCTAssertEqual(appState.providerHealthForActiveProfile, false)
    }
}
