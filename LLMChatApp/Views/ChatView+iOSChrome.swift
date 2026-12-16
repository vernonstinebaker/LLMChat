import SwiftUI

#if !os(macOS)
    extension ChatView {
        var iosCanStartNewConversation: Bool {
            !viewModel.messages.isEmpty && !viewModel.isStreaming
        }

        var modelSelectorBar: some View {
            Button { activeSheet = .modelPicker } label: {
                HStack(spacing: 10) {
                    Label {
                        Text(viewModel.selectedModel.isEmpty ? "Select Model" : shortModelName(viewModel.selectedModel))
                            .lineLimit(1)
                    } icon: {
                        Image(systemName: "cpu")
                    }
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(viewModel.selectedModel.isEmpty ? .secondary : .primary)

                    if viewModel.isStreaming {
                        TypingIndicatorView()
                    }

                    Spacer(minLength: 8)

                    Image(systemName: "chevron.up.chevron.down")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                .contentShape(Rectangle())
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(Color.secondary.opacity(viewModel.selectedModel.isEmpty ? 0.14 : 0.08))
                )
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("chat.modelSelector")
        }

        var iosComposerActionRow: some View {
            HStack(spacing: 10) {
                modelSelectorBar

                ContextUsageBadge(
                    usedTokens: viewModel.estimatedContextTokens,
                    windowTokens: appState.windowTokens(for: viewModel.selectedModel)
                )

                Spacer(minLength: 0)

                composerActionButton(
                    title: "Chat",
                    systemImage: "slider.horizontal.3",
                    accessibilityIdentifier: "chat.chatSettingsButton",
                    action: { onShowChatSettings?() }
                )

                composerActionButton(
                    title: "History",
                    systemImage: "clock",
                    accessibilityIdentifier: "chat.historyButton",
                    action: { onShowHistory?() }
                )

                composerActionButton(
                    title: "New",
                    systemImage: "square.and.pencil",
                    accessibilityIdentifier: "chat.newConversationButton",
                    isEnabled: iosCanStartNewConversation,
                    action: { onNewConversation?() }
                )

                composerActionButton(
                    title: "Settings",
                    systemImage: "gearshape",
                    accessibilityIdentifier: "chat.settingsButton",
                    action: { onShowSettings?() }
                )
            }
        }

        func composerActionButton(
            title: String,
            systemImage: String,
            accessibilityIdentifier: String,
            isEnabled: Bool = true,
            action: @escaping () -> Void
        ) -> some View {
            Button(action: action) {
                Image(systemName: systemImage)
                    .font(.subheadline.weight(.medium))
                    .frame(width: 36, height: 36)
                    .background(
                        Circle()
                            .fill(Color.secondary.opacity(0.10))
                    )
                    .foregroundStyle(isEnabled ? .secondary : .tertiary)
            }
            .buttonStyle(.plain)
            .disabled(!isEnabled)
            .accessibilityIdentifier(accessibilityIdentifier)
            .accessibilityLabel(title)
        }

        func shortModelName(_ id: String) -> String {
            id.components(separatedBy: "/").last ?? id
        }
    }
#endif
