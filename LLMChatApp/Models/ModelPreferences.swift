import Foundation
import LLMChatKit
import Observation

/// Persisted user preferences for individual models (e.g. favorites).
@MainActor
@Observable
final class ModelPreferences {
    private let defaultsKey = "llmchat_favorite_models"
    private(set) var favoriteModelIDs: Set<String> = []

    init() {
        load()
    }

    func toggleFavorite(modelID: String) {
        if favoriteModelIDs.contains(modelID) {
            favoriteModelIDs.remove(modelID)
        } else {
            favoriteModelIDs.insert(modelID)
        }
        save()
    }

    func isFavorite(_ modelID: String) -> Bool {
        favoriteModelIDs.contains(modelID)
    }

    /// Returns the given models sorted so that favorites appear first,
    /// followed by the remainder ordered by display name.
    func sorted(_ models: [ModelInfo]) -> [ModelInfo] {
        models.sorted {
            let lhsFavorite = isFavorite($0.id)
            let rhsFavorite = isFavorite($1.id)
            if lhsFavorite != rhsFavorite {
                return lhsFavorite && !rhsFavorite
            }
            let nameCompare = $0.displayName.localizedStandardCompare($1.displayName)
            if nameCompare != .orderedSame {
                return nameCompare == .orderedAscending
            }
            return $0.id.localizedStandardCompare($1.id) == .orderedAscending
        }
    }

    // MARK: - Persistence

    private func save() {
        UserDefaults.standard.set(Array(favoriteModelIDs), forKey: defaultsKey)
    }

    private func load() {
        if let ids = UserDefaults.standard.array(forKey: defaultsKey) as? [String] {
            favoriteModelIDs = Set(ids)
        }
    }
}
