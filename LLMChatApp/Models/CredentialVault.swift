import Foundation

/// In-memory model of the single keychain item that holds every provider API
/// key. One item means one unlock prompt per launch instead of one per key.
/// Mirrors PiChat's `ProviderTokenVault` design.
struct CredentialVault: Sendable, Equatable {
    private(set) var tokens: [String: String] = [:]

    func token(for key: String) -> String? {
        tokens[key]
    }

    mutating func set(_ token: String?, for key: String) {
        if let token, !token.isEmpty {
            tokens[key] = token
        } else {
            tokens.removeValue(forKey: key)
        }
    }

    /// Legacy per-key items never override values already in the vault.
    mutating func mergeLegacy(_ legacy: [String: String]) {
        for (key, token) in legacy where tokens[key] == nil {
            tokens[key] = token
        }
    }

    static func decode(_ data: Data) -> CredentialVault? {
        guard let tokens = try? JSONDecoder().decode([String: String].self, from: data) else {
            return nil
        }
        return CredentialVault(tokens: tokens)
    }

    func encode() -> Data {
        (try? JSONEncoder().encode(tokens)) ?? Data()
    }
}
