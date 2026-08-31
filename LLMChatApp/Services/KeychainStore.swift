import Foundation
import LocalAuthentication
import Security

// MARK: - Keychain Store

/// Stores all provider API keys in ONE data-protection keychain item guarded
/// by `.userPresence` access control, so unlocking asks for Face ID (or the
/// password when biometrics are unavailable) exactly once per launch; the
/// decoded vault is cached in memory afterwards. Mirrors PiChat's
/// `KeychainProviderCredentialStore` design.
///
/// On first use it migrates the legacy one-item-per-key entries into the
/// vault and deletes them, which also stops their per-item access prompts.
final class KeychainStore: @unchecked Sendable {
    // MARK: - Key Identifiers

    enum Key: String {
        case anthropicAPIKey = "anthropic_api_key"
        case geminiAPIKey = "gemini_api_key"
    }

    // MARK: - Constants

    private let service = "plus.agility.llmchat.tokens.vault"
    private let account = "provider-tokens"
    private let legacyService = "plus.agility.llmchat.apikeys"
    private static let migratedDefaultsKey = "credentialVaultMigrated"

    private let lock = NSLock()
    private var cachedVault: CredentialVault?
    private var migrationDone = false

    init() {}

    // MARK: - Public API

    func store(_ value: String, for key: Key) {
        store(value, for: key.rawValue)
    }

    func store(_ value: String, for key: String) {
        lock.lock()
        defer { lock.unlock() }
        var vault = loadVault()
        vault.set(value, for: key)
        saveVault(vault)
        cachedVault = vault
    }

    func retrieve(for key: Key) -> String? {
        retrieve(for: key.rawValue)
    }

    func retrieve(for key: String) -> String? {
        lock.lock()
        defer { lock.unlock() }
        return loadVault().token(for: key)
    }

    func delete(for key: Key) {
        delete(for: key.rawValue)
    }

    func delete(for key: String) {
        lock.lock()
        defer { lock.unlock() }
        var vault = loadVault()
        vault.set(nil, for: key)
        saveVault(vault)
        cachedVault = vault
    }

    // MARK: - Internals (call with lock held)

    private func loadVault() -> CredentialVault {
        if let cachedVault {
            return cachedVault
        }
        migrateIfNeeded()
        if
            let data = readVaultItem(),
            let vault = CredentialVault.decode(data)
        {
            cachedVault = vault
            return vault
        }
        let empty = CredentialVault()
        cachedVault = empty
        return empty
    }

    private func migrateIfNeeded() {
        guard !migrationDone else { return }
        migrationDone = true
        let defaults = UserDefaults.standard
        guard !defaults.bool(forKey: Self.migratedDefaultsKey) else { return }

        let legacy = readLegacyItems()
        guard !legacy.isEmpty else {
            defaults.set(true, forKey: Self.migratedDefaultsKey)
            return
        }

        var vault = readVaultItem().flatMap(CredentialVault.decode) ?? CredentialVault()
        vault.mergeLegacy(legacy)
        saveVault(vault)
        cachedVault = vault
        for key in legacy.keys {
            deleteLegacyItem(key)
        }
        defaults.set(true, forKey: Self.migratedDefaultsKey)
    }

    private func vaultQuery() -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecUseDataProtectionKeychain as String: true
        ]
    }

    /// Reads the vault item. The first read in a process triggers the system's
    /// Face ID / password authentication for the access-controlled item; later
    /// reads hit the in-memory cache instead.
    private func readVaultItem() -> Data? {
        var query = vaultQuery()
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        let context = LAContext()
        context.localizedReason = "LLMChat needs to unlock your provider API keys."
        context.localizedFallbackTitle = "Use Password"
        query[kSecUseAuthenticationContext as String] = context

        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess, let data = item as? Data else {
            return nil
        }
        return data
    }

    private func saveVault(_ vault: CredentialVault) {
        let data = vault.encode()
        let update = [kSecValueData as String: data]
        let status = SecItemUpdate(vaultQuery() as CFDictionary, update as CFDictionary)
        guard status == errSecItemNotFound else { return }

        var insert = vaultQuery()
        insert[kSecValueData as String] = data
        insert[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        if
            let control = SecAccessControlCreateWithFlags(
                nil,
                kSecAttrAccessibleWhenUnlockedThisDeviceOnly,
                .userPresence,
                nil
            )
        {
            insert[kSecAttrAccessControl as String] = control
        }
        SecItemAdd(insert as CFDictionary, nil)
    }

    private func readLegacyItems() -> [String: String] {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: legacyService,
            kSecMatchLimit as String: kSecMatchLimitAll,
            kSecReturnAttributes as String: true,
            kSecReturnData as String: true
        ]
        var items: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &items) == errSecSuccess else { return [:] }
        guard let list = items as? [[String: Any]] else { return [:] }

        var result: [String: String] = [:]
        for item in list {
            guard
                let key = item[kSecAttrAccount as String] as? String,
                let data = item[kSecValueData as String] as? Data,
                let value = String(data: data, encoding: .utf8) else { continue }
            result[key] = value
        }
        return result
    }

    private func deleteLegacyItem(_ key: String) {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: legacyService,
            kSecAttrAccount as String: key
        ]
        SecItemDelete(query as CFDictionary)
    }
}
