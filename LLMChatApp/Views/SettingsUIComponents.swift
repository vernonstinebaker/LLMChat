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

// MARK: InputSurface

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

// MARK: iOS sheet surfaces

struct SettingsSheetContent<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        #if os(iOS)
            content()
                .padding(16)
                .background {
                    InputSurface(cornerRadius: 18)
                }
        #else
            content()
        #endif
    }
}

extension View {
    @ViewBuilder
    func appSheetPresentation() -> some View {
        #if os(iOS)
            presentationDetents([.large])
                .presentationDragIndicator(.visible)
                .presentationCornerRadius(24)
                .presentationBackground(.regularMaterial)
        #else
            self
        #endif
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

// MARK: ServiceIndicatorState + dots

enum ServiceIndicatorState {
    case healthy
    case degraded
    case unhealthy
    case unknown
    case unavailable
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
