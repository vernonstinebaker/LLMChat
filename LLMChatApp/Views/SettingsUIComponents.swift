import SwiftUI

// MARK: - Settings Detail Components (LLMServerPlus style)

/// Large title + description header at the top of every settings detail page.
struct SettingsDetailHeader: View {
    let title: String
    let subtitle: String

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.title2.bold())
            Text(subtitle)
                .font(.callout)
                .foregroundStyle(.secondary)
        }
        .padding(.bottom, 6)
    }
}

/// Tracked uppercase micro-label used for subsection titles
/// (LLMServerPlus `SettingsSubsection` style).
struct SettingsSectionLabel: View {
    let title: String

    var body: some View {
        Text(title.uppercased())
            .font(.caption.weight(.semibold))
            .tracking(1.1)
            .foregroundStyle(.secondary)
    }
}

// MARK: - Glass Surface

extension View {
    /// LLMServerPlus `GlassSurface`: thin material with a hairline stroke and
    /// continuous rounded corners.
    func glassSurface(cornerRadius: CGFloat = DesignTokens.CornerRadius.card) -> some View {
        background(.thinMaterial, in: .rect(cornerRadius: cornerRadius, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.07), lineWidth: 1)
            }
    }
}
