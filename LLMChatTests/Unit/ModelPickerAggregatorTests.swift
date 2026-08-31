@testable import LLMChat
import LLMChatKit
import XCTest

// MARK: - Model Picker Aggregator Tests

final class ModelPickerAggregatorTests: XCTestCase {
    private let profiles: [ProviderProfile] = [
        ProviderProfile(name: "Relay", type: .openAICompatible, baseURL: "http://x"),
        ProviderProfile(name: "Anthropic", type: .anthropic, apiKey: "k")
    ]

    private var catalogs: [UUID: [ModelInfo]] {
        guard profiles.count == 2 else { return [:] }
        return [
            profiles[0].id: [ModelInfo(id: "llama-3"), ModelInfo(id: "qwen-2")],
            profiles[1].id: [ModelInfo(id: "claude-sonnet-4-5")]
        ]
    }

    func testGroupsModelsByProfileInProfileOrder() {
        let groups = ModelPickerAggregator.groups(profiles: profiles, catalogs: catalogs)
        XCTAssertEqual(groups.count, 2)
        XCTAssertEqual(groups[0].profileName, "Relay")
        XCTAssertEqual(groups[0].models.map(\.id), ["llama-3", "qwen-2"])
        XCTAssertEqual(groups[1].profileName, "Anthropic")
    }

    func testDisabledProfilesAreExcluded() {
        let mixed = [
            profiles[0],
            profiles[1].withIsEnabled(false)
        ]
        let groups = ModelPickerAggregator.groups(profiles: mixed, catalogs: catalogs)
        XCTAssertEqual(groups.count, 1)
        XCTAssertEqual(groups[0].profileName, "Relay")
    }

    func testSelectedEntryResolvesOwningProfile() {
        let entry = ModelPickerAggregator.entry(
            for: "claude-sonnet-4-5",
            profiles: profiles,
            catalogs: catalogs,
            activeProfileID: profiles[0].id
        )
        XCTAssertEqual(entry?.profileID, profiles[1].id)
        XCTAssertEqual(entry?.profileName, "Anthropic")
        XCTAssertEqual(entry?.shortName, "claude-sonnet-4-5")
    }

    func testUnknownModelFallsBackToActiveProfile() {
        let entry = ModelPickerAggregator.entry(
            for: "custom-id",
            profiles: profiles,
            catalogs: catalogs,
            activeProfileID: profiles[0].id
        )
        XCTAssertEqual(entry?.profileID, profiles[0].id)
        XCTAssertEqual(entry?.profileName, "Relay")
    }

    func testFavoriteEntriesExcludeModelsNoLongerAdvertisedByAProfile() {
        let entries = ModelPickerAggregator.favoriteEntries(
            favoriteModelIDs: ["llama-3", "retired-model"],
            profiles: profiles,
            catalogs: catalogs
        )

        XCTAssertEqual(entries.map(\.modelID), ["llama-3"])
        XCTAssertEqual(entries.first?.profileID, profiles[0].id)
    }

    func testShortNameStripsNamespace() {
        XCTAssertEqual(ModelPickerAggregator.shortName("mlx-community/Qwen3-8B-4bit"), "Qwen3-8B-4bit")
        XCTAssertEqual(ModelPickerAggregator.shortName("gpt-4o"), "gpt-4o")
    }
}
