import Foundation

// MARK: - Model Auto-Corrector

/// Startup safety net: when the persisted selected model no longer appears in
/// the live catalog, silently repair it to a favorite or the first available.
public enum ModelAutoCorrector {
    /// Returns the replacement model id, or `nil` when the current selection
    /// is still valid (or nothing can replace it).
    public static func correct(
        selected: String,
        available: [String],
        favorites: [String]
    ) -> String? {
        guard !available.isEmpty else { return nil }
        guard !available.contains(selected) else { return nil }
        if let favorite = favorites.first(where: { available.contains($0) }) {
            return favorite
        }
        return available.first
    }
}
