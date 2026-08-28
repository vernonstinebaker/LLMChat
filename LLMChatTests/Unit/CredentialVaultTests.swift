@testable import LLMChat
import XCTest

// MARK: - CredentialVault Model Tests

final class CredentialVaultTests: XCTestCase {
    // MARK: - Round Trip

    func testEncodeDecodeRoundTrip() {
        var vault = CredentialVault()
        vault.set("sk-ant-test", for: "anthropic_api_key")
        vault.set("AIza-test", for: "gemini_api_key")

        let decoded = CredentialVault.decode(vault.encode())

        XCTAssertEqual(decoded, vault)
        XCTAssertEqual(decoded?.token(for: "anthropic_api_key"), "sk-ant-test")
        XCTAssertEqual(decoded?.token(for: "gemini_api_key"), "AIza-test")
    }

    // MARK: - Set / Remove

    func testEmptyTokenRemovesEntry() {
        var vault = CredentialVault()
        vault.set("sk-ant-test", for: "anthropic_api_key")
        vault.set("", for: "anthropic_api_key")
        XCTAssertNil(vault.token(for: "anthropic_api_key"))

        vault.set("sk-ant-test", for: "anthropic_api_key")
        vault.set(nil, for: "anthropic_api_key")
        XCTAssertNil(vault.token(for: "anthropic_api_key"))
    }

    // MARK: - Decode Failures

    func testDecodingGarbageYieldsNil() {
        XCTAssertNil(CredentialVault.decode(Data("{not json".utf8)))
        XCTAssertNil(CredentialVault.decode(Data()))
    }

    // MARK: - Legacy Merge

    func testMergeLegacyNeverOverridesVaultValues() {
        var vault = CredentialVault()
        vault.set("new-key", for: "anthropic_api_key")

        vault.mergeLegacy([
            "anthropic_api_key": "old-key",
            "gemini_api_key": "legacy-key"
        ])

        XCTAssertEqual(vault.token(for: "anthropic_api_key"), "new-key")
        XCTAssertEqual(vault.token(for: "gemini_api_key"), "legacy-key")
    }
}
