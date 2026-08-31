import Foundation
import LLMChatKit

// MARK: - Model Picker Aggregation

/// Groups the live per-profile model catalogs for the selector sheet and
/// resolves which provider profile serves a given model id.
enum ModelPickerAggregator {
    struct Entry: Equatable, Identifiable, Sendable {
        let modelID: String
        let profileID: UUID
        let profileName: String
        let shortName: String

        var id: String {
            profileID.uuidString + "/" + modelID
        }
    }

    struct Group: Equatable, Identifiable, Sendable {
        let profileID: UUID
        let profileName: String
        let models: [ModelInfo]

        var id: UUID {
            profileID
        }
    }

    /// Groups enabled profiles' catalogs in profile order.
    static func groups(
        profiles: [ProviderProfile],
        catalogs: [UUID: [ModelInfo]]
    ) -> [Group] {
        profiles.filter(\.isEnabled).compactMap { profile in
            guard let models = catalogs[profile.id], !models.isEmpty else { return nil }
            return Group(profileID: profile.id, profileName: profile.name, models: models)
        }
    }

    /// Resolves the entry for a selected model id: the owning profile when the
    /// id appears in a catalog, otherwise the active profile.
    static func entry(
        for modelID: String,
        profiles: [ProviderProfile],
        catalogs: [UUID: [ModelInfo]],
        activeProfileID: UUID?
    ) -> Entry? {
        for profile in profiles where profile.isEnabled {
            if let models = catalogs[profile.id], models.contains(where: { $0.id == modelID }) {
                return Entry(
                    modelID: modelID,
                    profileID: profile.id,
                    profileName: profile.name,
                    shortName: shortName(modelID)
                )
            }
        }
        guard
            let active = profiles.first(where: { $0.id == activeProfileID }) ?? profiles
                .first(where: \.isEnabled) ?? profiles.first else { return nil }
        return Entry(
            modelID: modelID,
            profileID: active.id,
            profileName: active.name,
            shortName: shortName(modelID)
        )
    }

    /// Returns only favorites that are still advertised by an enabled
    /// provider profile. Persisted favorites are retained for providers that
    /// are temporarily unavailable, but are never presented as live models.
    static func favoriteEntries(
        favoriteModelIDs: Set<String>,
        profiles: [ProviderProfile],
        catalogs: [UUID: [ModelInfo]]
    ) -> [Entry] {
        profiles
            .filter(\.isEnabled)
            .flatMap { profile in
                (catalogs[profile.id] ?? []).compactMap { model in
                    guard favoriteModelIDs.contains(model.id) else { return nil }
                    return Entry(
                        modelID: model.id,
                        profileID: profile.id,
                        profileName: profile.name,
                        shortName: shortName(model.id)
                    )
                }
            }
    }

    static func shortName(_ modelID: String) -> String {
        modelID.components(separatedBy: "/").last ?? modelID
    }
}
