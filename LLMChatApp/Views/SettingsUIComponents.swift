import LLMChatKit
import SwiftUI

// MARK: - LLMServerPlus Settings Style System (ported) + LLMChat helpers

// MARK: SettingsHeader

struct SettingsHeader<Trailing: View>: View {
    let title: String
    let description: String
    let trailing: Trailing

    init(
        title: String,
        description: String,
        @ViewBuilder trailing: () -> Trailing = { EmptyView() }
    ) {
        self.title = title
        self.description = description
        self.trailing = trailing()
    }

    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.system(size: 21, weight: .semibold, design: .rounded))
                if !description.isEmpty {
                    Text(description)
                        .font(.system(size: 13))
                        .foregroundStyle(.secondary)
                }
            }

            Spacer(minLength: 0)

            trailing
        }
        .padding(.horizontal, 22)
        .padding(.vertical, 18)
        .background {
            Rectangle()
                .fill(backgroundColor)
                .overlay(alignment: .bottom) {
                    Rectangle()
                        .fill(Color.primary.opacity(0.08))
                        .frame(height: 1)
                }
        }
    }

    private var backgroundColor: Color {
        #if os(macOS)
            Color(nsColor: .windowBackgroundColor)
        #else
            Color(uiColor: .systemBackground)
        #endif
    }
}

// MARK: SettingsSectionCard

struct SettingsSectionCard<Content: View>: View {
    let title: String
    let icon: String
    let description: String?
    @ViewBuilder let content: () -> Content

    init(
        title: String,
        icon: String,
        description: String? = nil,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.title = title
        self.icon = icon
        self.description = description
        self.content = content
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Color.accentColor)
                Text(title.uppercased())
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(.secondary)
                    .tracking(0.5)
            }

            if let description {
                Text(description)
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }

            content()
        }
        .padding(18)
        .background {
            GlassSurface(cornerRadius: 16)
        }
    }
}

// MARK: SettingsField

struct SettingsField<Content: View>: View {
    let label: String
    var hint: String?
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(label)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.secondary)
            content()
            if let hint {
                Text(hint)
                    .font(.system(size: 11))
                    .foregroundStyle(.tertiary)
            }
        }
    }
}

// MARK: SettingsSubsection

struct SettingsSubsection<Content: View>: View {
    let label: String
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 7) {
                Capsule()
                    .fill(Color.accentColor)
                    .frame(width: 4, height: 14)
                Text(label.uppercased())
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(.tertiary)
                    .tracking(0.55)
            }

            content()
                .padding(.leading, 11)
        }
    }
}

// MARK: SettingsDivider

struct SettingsDivider: View {
    var body: some View {
        Rectangle()
            .fill(Color.primary.opacity(0.08))
            .frame(height: 1)
    }
}

// MARK: SettingsEmptyState

struct SettingsEmptyState: View {
    let title: String
    let subtitle: String
    let systemImage: String

    var body: some View {
        ContentUnavailableView {
            Label(title, systemImage: systemImage)
        } description: {
            Text(subtitle)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .background {
            InputSurface(cornerRadius: 14)
        }
    }
}

// MARK: TagBadge

struct TagBadge: View {
    let text: String

    var body: some View {
        Text(text.uppercased())
            .font(.system(size: 10, weight: .bold))
            .foregroundStyle(.secondary)
            .tracking(0.5)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background {
                Capsule()
                    .fill(Color.primary.opacity(0.06))
            }
    }
}

// MARK: GlassSurface / InputSurface

struct GlassSurface: View {
    let cornerRadius: CGFloat
    var emphasis = false

    var body: some View {
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            .fill(emphasis ? AnyShapeStyle(.regularMaterial) : AnyShapeStyle(.thinMaterial))
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .stroke(Color.white.opacity(emphasis ? 0.16 : 0.1), lineWidth: 1)
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .stroke(Color.primary.opacity(0.06), lineWidth: 1)
            )
            .shadow(color: Color.black.opacity(0.08), radius: emphasis ? 16 : 10, x: 0, y: emphasis ? 8 : 4)
    }
}

struct InputSurface: View {
    let cornerRadius: CGFloat

    var body: some View {
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            .fill(.thinMaterial)
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .stroke(Color.primary.opacity(0.08), lineWidth: 1)
            )
    }
}

// MARK: SettingsButtonStyle

struct SettingsButtonStyle: ButtonStyle {
    let isPrimary: Bool

    init(isPrimary: Bool = false) {
        self.isPrimary = isPrimary
    }

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle(isPrimary ? Color.white : Color.primary)
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(isPrimary ? AnyShapeStyle(Color.accentColor.gradient) : AnyShapeStyle(.thinMaterial))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .stroke(
                                isPrimary ? Color.accentColor.opacity(0.15) : Color.primary.opacity(0.08),
                                lineWidth: 1
                            )
                    )
            }
            .opacity(configuration.isPressed ? 0.82 : 1)
            .scaleEffect(configuration.isPressed ? 0.985 : 1)
            .animation(.snappy(duration: 0.16), value: configuration.isPressed)
    }
}

// MARK: Styled text fields

struct StyledSettingsTextField: View {
    @Binding var text: String
    let placeholder: String

    var body: some View {
        TextField("", text: $text, prompt: Text(placeholder).foregroundStyle(.tertiary))
            .textFieldStyle(.plain)
            .font(.system(size: 13, weight: .regular))
            .padding(.horizontal, 12)
            .padding(.vertical, 11)
            .background {
                InputSurface(cornerRadius: 12)
            }
    }
}

struct StyledSecureSettingsTextField: View {
    @Binding var text: String
    let placeholder: String
    @State private var revealText = false

    var body: some View {
        HStack(spacing: 8) {
            Group {
                if revealText {
                    TextField("", text: $text, prompt: Text(placeholder).foregroundStyle(.tertiary))
                } else {
                    SecureField("", text: $text, prompt: Text(placeholder).foregroundStyle(.tertiary))
                }
            }
            .textFieldStyle(.plain)
            .font(.system(size: 13, weight: .regular))

            Button {
                revealText.toggle()
            } label: {
                Image(systemName: revealText ? "eye.slash" : "eye")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .help(revealText ? "Hide API key" : "Show API key")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 11)
        .background {
            InputSurface(cornerRadius: 12)
        }
    }
}

// MARK: CircularIconButton

struct CircularIconButton: View {
    let systemName: String
    let help: String?
    let action: () -> Void

    @State private var isHovered = false

    init(systemName: String, help: String? = nil, action: @escaping () -> Void) {
        self.systemName = systemName
        self.help = help
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            ZStack {
                Circle()
                    .fill(.ultraThinMaterial.opacity(isHovered ? 0.95 : 0.8))

                if isHovered {
                    Circle()
                        .fill(
                            LinearGradient(
                                colors: [Color.accentColor.opacity(0.1), Color.clear],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                }

                Image(systemName: systemName)
                    .font(.system(size: 14))
                    .foregroundStyle(isHovered ? Color.accentColor : .primary)
            }
            .frame(width: 28, height: 28)
            .overlay(
                Circle()
                    .strokeBorder(
                        LinearGradient(
                            colors: [
                                Color.white.opacity(isHovered ? 0.2 : 0.12),
                                Color.primary.opacity(isHovered ? 0.15 : 0.1)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 1
                    )
            )
            .shadow(
                color: isHovered ? Color.accentColor.opacity(0.15) : .clear,
                radius: 4, x: 0, y: 1
            )
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            withAnimation(.easeOut(duration: 0.15)) {
                isHovered = hovering
            }
        }
        .help(help ?? "")
    }
}

// MARK: ServiceIndicatorState + dots/pills

enum ServiceIndicatorState {
    case healthy
    case degraded
    case unhealthy
    case unknown
    case unavailable

    var label: String {
        switch self {
        case .healthy: "Healthy"
        case .degraded: "Degraded"
        case .unhealthy: "Unreachable"
        case .unknown: "Unknown"
        case .unavailable: "Unavailable"
        }
    }
}

struct ServiceDot: View {
    let state: ServiceIndicatorState

    private var color: Color {
        switch state {
        case .healthy: .green
        case .degraded: .yellow
        case .unhealthy: .red
        case .unknown: .orange
        case .unavailable: .secondary
        }
    }

    var body: some View {
        Circle()
            .fill(color)
            .frame(width: 7, height: 7)
            .shadow(
                color: state == .healthy ? .green.opacity(0.5) : state == .degraded ? .yellow.opacity(0.5) : .clear,
                radius: 3
            )
    }
}

struct ServiceHealthPill: View {
    let label: String
    let state: ServiceIndicatorState

    private var color: Color {
        switch state {
        case .healthy: .green
        case .degraded: .yellow
        case .unhealthy: .red
        case .unknown: .orange
        case .unavailable: .secondary
        }
    }

    var body: some View {
        HStack(spacing: 5) {
            ServiceDot(state: state)
            Text(label)
                .font(.system(size: 11, weight: .medium))
            Text(state.label)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background {
            Capsule()
                .fill(color.opacity(0.08))
                .overlay(Capsule().stroke(color.opacity(0.18), lineWidth: 1))
        }
    }
}

// MARK: InsightStatCard

struct InsightStatCard: View {
    let label: String
    let value: String
    let secondary: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(value)
                .font(.system(size: 20, weight: .bold, design: .rounded))
                .lineLimit(1)
            Text(label)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.secondary)
            Text(secondary)
                .font(.system(size: 11))
                .foregroundStyle(.tertiary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background { InputSurface(cornerRadius: 12) }
    }
}

// MARK: SettingsSectionLabel (LLMChat helper)

struct SettingsSectionLabel: View {
    let title: String

    var body: some View {
        Text(title.uppercased())
            .font(.system(size: 10, weight: .bold))
            .foregroundStyle(.tertiary)
            .tracking(0.55)
    }
}

// MARK: glassSurface (LLMChat helper)

extension View {
    func glassSurface(cornerRadius: CGFloat = DesignTokens.CornerRadius.card) -> some View {
        background(.thinMaterial, in: .rect(cornerRadius: cornerRadius, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
            }
    }
}
