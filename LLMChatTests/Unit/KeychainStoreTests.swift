@testable import LLMChat
import XCTest

// MARK: - KeychainStore Integration Tests

//
// The store keeps all keys in ONE vault item guarded by `.userPresence` access
// control. Reads require authentication UI, which headless macOS test runners
// cannot provide, so these adapter tests run only in the iOS test host app.
// The vault model logic is covered cross-platform by `CredentialVaultTests`;
// the SecItem adapter mirrors PiChat's `KeychainProviderCredentialStore` and
// is exercised through the app itself.
#if os(iOS)
    final class KeychainStoreTests: XCTestCase {
        private var store: KeychainStore!

        override func setUp() {
            super.setUp()
            store = KeychainStore()
            // Clean slate before each test
            store.delete(for: .anthropicAPIKey)
            store.delete(for: .geminiAPIKey)
        }

        override func tearDown() {
            store.delete(for: .anthropicAPIKey)
            store.delete(for: .geminiAPIKey)
            store = nil
            super.tearDown()
        }

        // MARK: - Store & Retrieve

        func testStoreAndRetrieveAnthropicKey() {
            store.store("sk-ant-test", for: .anthropicAPIKey)
            XCTAssertEqual(store.retrieve(for: .anthropicAPIKey), "sk-ant-test")
        }

        func testStoreAndRetrieveGeminiKey() {
            store.store("AIza-test", for: .geminiAPIKey)
            XCTAssertEqual(store.retrieve(for: .geminiAPIKey), "AIza-test")
        }

        func testRetrieveNonExistentKeyReturnsNil() {
            XCTAssertNil(store.retrieve(for: .anthropicAPIKey))
        }

        // MARK: - Update

        func testUpdateReplacesExistingValue() {
            store.store("first-value", for: .anthropicAPIKey)
            store.store("second-value", for: .anthropicAPIKey)
            XCTAssertEqual(store.retrieve(for: .anthropicAPIKey), "second-value")
        }

        // MARK: - Delete

        func testDeleteRemovesKey() {
            store.store("sk-ant-test", for: .anthropicAPIKey)
            store.delete(for: .anthropicAPIKey)
            XCTAssertNil(store.retrieve(for: .anthropicAPIKey))
        }

        func testDeleteNonExistentKeyDoesNotCrash() {
            // Should be a no-op, not a crash
            store.delete(for: .geminiAPIKey)
        }

        // MARK: - Independence

        func testKeysAreStoredIndependently() {
            store.store("anthropic-key", for: .anthropicAPIKey)
            store.store("gemini-key", for: .geminiAPIKey)
            XCTAssertEqual(store.retrieve(for: .anthropicAPIKey), "anthropic-key")
            XCTAssertEqual(store.retrieve(for: .geminiAPIKey), "gemini-key")
        }
    }
#endif
