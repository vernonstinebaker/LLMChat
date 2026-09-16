import Foundation
import LLMChatKit

// MARK: - Provider Profile

/// A named, user-configurable LLM provider connection. Unlimited profiles are
/// supported; one is active at a time.
struct ProviderProfile: Codable, Identifiable, Equatable, Sendable {
    enum ProviderProfileType: String, Codable, Sendable, CaseIterable, Identifiable {
        case openAICompatible
        case anthropic
        case gemini

        var id: String {
            rawValue
        }

        var displayName: String {
            switch self {
            case .openAICompatible: "OpenAI-Compatible"
            case .anthropic: "Anthropic"
            case .gemini: "Gemini"
            }
        }

        var defaultBaseURL: String {
            switch self {
            case .openAICompatible: "https://api.openai.com/v1"
            case .anthropic: "https://api.anthropic.com/v1"
            case .gemini: "https://generativelanguage.googleapis.com/v1beta"
            }
        }

        var needsBaseURL: Bool {
            self == .openAICompatible
        }
    }

    var id: UUID
    var name: String
    var type: ProviderProfileType
    var baseURL: String?
    var apiKey: String
    var isEnabled: Bool
    var firstByteTimeout: TimeInterval?
    var totalTimeout: TimeInterval?

    init(
        id: UUID = UUID(),
        name: String,
        type: ProviderProfileType,
        baseURL: String? = nil,
        apiKey: String = "",
        isEnabled: Bool = true,
        firstByteTimeout: TimeInterval? = nil,
        totalTimeout: TimeInterval? = nil
    ) {
        self.id = id
        self.name = name
        self.type = type
        self.baseURL = baseURL
        self.apiKey = apiKey
        self.isEnabled = isEnabled
        self.firstByteTimeout = firstByteTimeout
        self.totalTimeout = totalTimeout
    }

    func withIsEnabled(_ value: Bool) -> ProviderProfile {
        var copy = self
        copy.isEnabled = value
        return copy
    }

    /// nil when neither timeout is set, so the provider keeps its own defaults.
    var sessionConfiguration: URLSessionConfiguration? {
        guard firstByteTimeout != nil || totalTimeout != nil else { return nil }
        return ProviderSessionConfiguration.make(
            firstByteTimeout: firstByteTimeout,
            totalTimeout: totalTimeout
        )
    }

    /// Profile base URL, falling back to the type's default endpoint.
    var resolvedBaseURL: String {
        let trimmed = baseURL?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmed.isEmpty ? type.defaultBaseURL : trimmed
    }
}

// MARK: - Store

/// Persistence and legacy migration for provider profiles.
enum ProviderProfileStore {
    static let profilesKey = "llmchat_provider_profiles"
    static let activeProfileKey = "llmchat_active_provider_profile"
    static let migratedKey = "llmchat_provider_profiles_migrated"

    static func load(defaults: UserDefaults = .standard) -> [ProviderProfile] {
        guard
            let data = defaults.data(forKey: profilesKey),
            let profiles = try? JSONDecoder().decode([ProviderProfile].self, from: data) else
        {
            return []
        }
        return profiles
    }

    static func save(_ profiles: [ProviderProfile], defaults: UserDefaults = .standard) {
        // API keys belong in the data-protected Keychain vault, never in
        // UserDefaults. Keep the in-memory field only for one-time migration
        // of configurations written by earlier versions.
        let sanitized = profiles.map { profile -> ProviderProfile in
            var copy = profile
            copy.apiKey = ""
            return copy
        }
        if let data = try? JSONEncoder().encode(sanitized) {
            defaults.set(data, forKey: profilesKey)
        }
    }

    static func loadActiveID(defaults: UserDefaults = .standard) -> UUID? {
        defaults.string(forKey: activeProfileKey).flatMap(UUID.init(uuidString:))
    }

    static func saveActiveID(_ id: UUID, defaults: UserDefaults = .standard) {
        defaults.set(id.uuidString, forKey: activeProfileKey)
    }

    static func clearActiveID(defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: activeProfileKey)
    }

    /// Seed initial profiles from the pre-registry single-connection config and
    /// keychain-backed cloud keys. Cloud profiles are only seeded when a key
    /// exists (an unusable keyless profile has no value).
    static func migrateLegacy(
        config: ServerConnectionConfig,
        anthropicKey: String,
        geminiKey: String
    ) -> [ProviderProfile] {
        var profiles: [ProviderProfile] = []

        let relayToken = config.authToken ?? ""
        profiles.append(ProviderProfile(
            name: "OpenAI-Compatible",
            type: .openAICompatible,
            baseURL: config.serverURL,
            apiKey: relayToken
        ))

        if !anthropicKey.isEmpty {
            profiles.append(ProviderProfile(name: "Anthropic", type: .anthropic, apiKey: anthropicKey))
        }
        if !geminiKey.isEmpty {
            profiles.append(ProviderProfile(name: "Gemini", type: .gemini, apiKey: geminiKey))
        }
        return profiles
    }
}
