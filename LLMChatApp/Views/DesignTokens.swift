import SwiftUI

// MARK: - Design Tokens

/// Shared visual constants for chat surfaces, mirroring ZeroControl's
/// DesignTokens system.
enum DesignTokens {
    enum CornerRadius {
        static let bubble: CGFloat = 16
        static let card: CGFloat = 16
        static let button: CGFloat = 12
        static let chip: CGFloat = 10
    }

    enum Spacing {
        static let xs: CGFloat = 4
        static let sm: CGFloat = 8
        static let md: CGFloat = 14
        static let lg: CGFloat = 16
        static let xl: CGFloat = 24
    }
}

// MARK: - Glass Card

extension View {
    /// Liquid Glass surface: system material behind a continuous-corner
    /// rounded rect. Use for cards and grouped content on both platforms.
    func glassCard(cornerRadius: CGFloat = DesignTokens.CornerRadius.card) -> some View {
        background(.regularMaterial, in: .rect(cornerRadius: cornerRadius, style: .continuous))
    }
}
