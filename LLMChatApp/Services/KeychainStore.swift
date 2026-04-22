import Foundation
import Security

// MARK: - Keychain Store

/// Stores and retrieves API keys from the system Keychain.
///
/// Uses `kSecClassGenericPassword` with a fixed service identifier so that
/// keys survive app restarts.  All methods are synchronous and non-throwing —
/// errors are silently ignored to keep call-sites clean.
final class KeychainStore {
    // MARK: - Key Identifiers

    enum Key: String {
        case anthropicAPIKey = "anthropic_api_key"
        case geminiAPIKey = "gemini_api_key"
    }

    // MARK: - Constants

    private static let service = "plus.agility.llmchat.apikeys"

    // MARK: - Store

    func store(_ value: String, for key: Key) {
        guard let data = value.data(using: .utf8) else { return }

        // Try to update an existing item first.
        let query = makeQuery(for: key)
        let attributes: [CFString: Any] = [kSecValueData: data]
        let updateStatus = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)

        if updateStatus == errSecItemNotFound {
            // Item does not exist yet — add it.
            var addQuery = query
            addQuery[kSecValueData as String] = data
            addQuery[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlocked
            SecItemAdd(addQuery as CFDictionary, nil)
        }
    }

    // MARK: - Retrieve

    func retrieve(for key: Key) -> String? {
        var query = makeQuery(for: key)
        query[kSecReturnData as String] = kCFBooleanTrue
        query[kSecMatchLimit as String] = kSecMatchLimitOne

        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        guard status == errSecSuccess, let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    // MARK: - Delete

    func delete(for key: Key) {
        let query = makeQuery(for: key)
        SecItemDelete(query as CFDictionary)
    }

    // MARK: - Private

    private func makeQuery(for key: Key) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: KeychainStore.service,
            kSecAttrAccount as String: key.rawValue
        ]
    }
}
