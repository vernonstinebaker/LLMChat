@testable import LLMChat
import LLMChatKit
import XCTest

// MARK: - Provider Profile Tests

final class ProviderProfileTests: XCTestCase {
    func testCodableRoundTrip() throws {
        let profile = ProviderProfile(
            name: "Work Relay",
            type: .openAICompatible,
            baseURL: "http://127.0.0.1:5801/v1",
            apiKey: "sk-test"
        )
        let data = try JSONEncoder().encode([profile])
        let decoded = try JSONDecoder().decode([ProviderProfile].self, from: data)
        XCTAssertEqual(decoded, [profile])
    }

    func testBaseURLResolution() {
        var profile = ProviderProfile(name: "A", type: .openAICompatible, baseURL: nil, apiKey: "")
        XCTAssertEqual(profile.resolvedBaseURL, "https://api.openai.com/v1")

        profile.type = .anthropic
        XCTAssertEqual(profile.resolvedBaseURL, "https://api.anthropic.com/v1")

        profile.type = .gemini
        XCTAssertEqual(profile.resolvedBaseURL, "https://generativelanguage.googleapis.com/v1beta")

        profile.baseURL = "http://127.0.0.1:5801/v1"
        XCTAssertEqual(profile.resolvedBaseURL, "http://127.0.0.1:5801/v1")
    }

    func testStoreDoesNotPersistAPIKeysInUserDefaults() throws {
        let suiteName = "ProviderProfileTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let profile = ProviderProfile(name: "Private", type: .anthropic, apiKey: "secret-value")

        ProviderProfileStore.save([profile], defaults: defaults)

        let data = try XCTUnwrap(defaults.data(forKey: ProviderProfileStore.profilesKey))
        XCTAssertFalse(String(decoding: data, as: UTF8.self).contains("secret-value"))
        XCTAssertEqual(try XCTUnwrap(ProviderProfileStore.load(defaults: defaults).first).apiKey, "")
    }

    // MARK: - Migration

    @MainActor
    func testMigrationSeedsProfilesFromLegacyConfig() {
        let config = ServerConnectionConfig(
            serverURL: "http://10.0.0.5:5801/v1",
            authToken: "relay-token",
            providerType: .openAICompatible
        )

        let profiles = ProviderProfileStore.migrateLegacy(
            config: config,
            anthropicKey: "sk-ant-legacy",
            geminiKey: "aiza-legacy"
        )

        XCTAssertEqual(profiles.count, 3)
        XCTAssertEqual(profiles[0].name, "OpenAI-Compatible")
        XCTAssertEqual(profiles[0].baseURL, "http://10.0.0.5:5801/v1")
        XCTAssertEqual(profiles[0].apiKey, "relay-token")
        XCTAssertTrue(profiles[0].isEnabled)
        XCTAssertEqual(profiles[1].name, "Anthropic")
        XCTAssertEqual(profiles[1].type, .anthropic)
        XCTAssertEqual(profiles[1].apiKey, "sk-ant-legacy")
        XCTAssertEqual(profiles[2].name, "Gemini")
        XCTAssertEqual(profiles[2].type, .gemini)
    }

    @MainActor
    func testMigrationSkipsEmptyCloudKeys() {
        let config = ServerConnectionConfig(serverURL: "http://127.0.0.1:5801/v1")
        let profiles = ProviderProfileStore.migrateLegacy(config: config, anthropicKey: "", geminiKey: "")
        XCTAssertEqual(profiles.count, 1)
        XCTAssertEqual(profiles[0].type, .openAICompatible)
    }
}
