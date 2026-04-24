@testable import LLMChat
import LLMChatKit
import XCTest

// MARK: - ModelPreferences Unit Tests

@MainActor
final class ModelPreferencesTests: XCTestCase {
    private let defaultsKey = "llmchat_favorite_models"

    override func setUp() {
        super.setUp()
        UserDefaults.standard.removeObject(forKey: defaultsKey)
    }

    override func tearDown() {
        UserDefaults.standard.removeObject(forKey: defaultsKey)
        super.tearDown()
    }

    // MARK: - Toggling

    func testToggleFavoriteAddsModel() {
        let prefs = ModelPreferences()
        XCTAssertFalse(prefs.isFavorite("gpt-4"))
        prefs.toggleFavorite(modelID: "gpt-4")
        XCTAssertTrue(prefs.isFavorite("gpt-4"))
    }

    func testToggleFavoriteRemovesModel() {
        let prefs = ModelPreferences()
        prefs.toggleFavorite(modelID: "gpt-4")
        XCTAssertTrue(prefs.isFavorite("gpt-4"))
        prefs.toggleFavorite(modelID: "gpt-4")
        XCTAssertFalse(prefs.isFavorite("gpt-4"))
    }

    func testMultipleFavorites() {
        let prefs = ModelPreferences()
        prefs.toggleFavorite(modelID: "a")
        prefs.toggleFavorite(modelID: "b")
        XCTAssertTrue(prefs.isFavorite("a"))
        XCTAssertTrue(prefs.isFavorite("b"))
        XCTAssertFalse(prefs.isFavorite("c"))
    }

    // MARK: - Sorting

    func testSortedPutsFavoritesFirst() {
        let prefs = ModelPreferences()
        prefs.toggleFavorite(modelID: "model-b")
        let models = [
            ModelInfo(id: "model-a"),
            ModelInfo(id: "model-b"),
            ModelInfo(id: "model-c")
        ]
        let sorted = prefs.sorted(models)
        XCTAssertEqual(sorted.map(\.id), ["model-b", "model-a", "model-c"])
    }

    func testSortedFallsBackToDisplayName() {
        let prefs = ModelPreferences()
        let models = [
            ModelInfo(id: "z/model"),
            ModelInfo(id: "a/model"),
            ModelInfo(id: "m/model")
        ]
        let sorted = prefs.sorted(models)
        XCTAssertEqual(sorted.map(\.id), ["a/model", "m/model", "z/model"])
    }

    func testSortedFavoritesOrderedByDisplayName() {
        let prefs = ModelPreferences()
        prefs.toggleFavorite(modelID: "z/fav")
        prefs.toggleFavorite(modelID: "a/fav")
        let models = [
            ModelInfo(id: "z/fav"),
            ModelInfo(id: "a/fav"),
            ModelInfo(id: "m/other")
        ]
        let sorted = prefs.sorted(models)
        XCTAssertEqual(sorted.map(\.id), ["a/fav", "z/fav", "m/other"])
    }

    // MARK: - Persistence

    func testPersistsAcrossInstances() {
        var prefs = ModelPreferences()
        prefs.toggleFavorite(modelID: "gpt-4")
        prefs = ModelPreferences()
        XCTAssertTrue(prefs.isFavorite("gpt-4"))
    }
}
