// MARK: - macOS Composer Chrome

import LLMChatKit
import SwiftUI

#if os(macOS)

    /// macOS status row above the composer input.
    struct MacComposerStatusRow: View {
        let appState: AppState
        let viewModel: ChatViewModel

        var body: some View {
            HStack(spacing: 10) {
                Label(
                    viewModel.selectedModel.isEmpty
                        ? "No model selected"
                        : shortModelName(viewModel.selectedModel),
                    systemImage: "cpu"
                )
                .foregroundStyle(viewModel.selectedModel.isEmpty ? .secondary : .primary)

                if !appState.currentConversationMCPServers.isEmpty {
                    statusSeparator
                    Label(
                        "\(appState.currentConversationMCPServers.count) MCP tool\(appState.currentConversationMCPServers.count == 1 ? "" : "s")",
                        systemImage: "wrench.and.screwdriver"
                    )
                    .foregroundStyle(.secondary)
                }

                ContextUsageBadge(
                    usedTokens: viewModel.estimatedContextTokens,
                    windowTokens: appState.windowTokens(for: viewModel.selectedModel)
                )

                Spacer(minLength: 12)

                Label(
                    viewModel.isStreaming ? "Generating" : "Cmd-Return sends",
                    systemImage: viewModel.isStreaming ? "ellipsis.message" : "command"
                )
                .foregroundStyle(.secondary)
            }
            .font(.caption)
        }

        private var statusSeparator: some View {
            Circle()
                .fill(.tertiary)
                .frame(width: 3, height: 3)
        }

        private func shortModelName(_ id: String) -> String {
            id.components(separatedBy: "/").last ?? id
        }
    }

    /// macOS footer row below the composer input: MCP activation, reasoning
    /// toggle, project attachment, workspace tool toggles, token count.
    struct MacComposerFooterRow: View {
        let appState: AppState
        let viewModel: ChatViewModel

        var body: some View {
            HStack(spacing: 12) {
                if !appState.configuredMCPServers.isEmpty {
                    Menu {
                        ForEach(appState.configuredMCPServers) { server in
                            Button {
                                toggleMCPServer(server)
                            } label: {
                                if appState.currentConversationMCPServerIDs.contains(server.id) {
                                    Label(serverTitle(server), systemImage: "checkmark")
                                } else {
                                    Text(serverTitle(server))
                                }
                            }
                        }
                    } label: {
                        Label("Tools", systemImage: "wrench.and.screwdriver")
                            .font(.caption.weight(.medium))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(
                                appState.currentConversationMCPServerIDs.isEmpty
                                    ? Color.secondary.opacity(0.08)
                                    : Color.accentColor.opacity(0.16),
                                in: Capsule()
                            )
                            .foregroundStyle(
                                appState.currentConversationMCPServerIDs.isEmpty ? Color.secondary : Color.accentColor
                            )
                    }
                    .menuStyle(.borderlessButton)
                    .fixedSize()
                    .help("Activate MCP tools for this conversation")
                    .accessibilityIdentifier("chat.toolsMenu")
                }

                Button {
                    viewModel.includeReasoning.toggle()
                } label: {
                    Label("Think", systemImage: "lightbulb")
                        .font(.caption.weight(.medium))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(
                            viewModel.includeReasoning
                                ? Color.accentColor.opacity(0.16)
                                : Color.secondary.opacity(0.08),
                            in: Capsule()
                        )
                        .foregroundStyle(viewModel.includeReasoning ? Color.accentColor : .secondary)
                }
                .buttonStyle(.plain)

                ProjectAttachmentButton()

                Button {
                    appState.updateWorkspaceToolsEnabled(!appState.currentConversationWorkspaceToolsEnabled)
                } label: {
                    Label("Workspace", systemImage: "folder.badge.gearshape")
                        .font(.caption.weight(.medium))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(
                            appState.currentConversationWorkspaceToolsEnabled
                                ? Color.accentColor.opacity(0.16)
                                : Color.secondary.opacity(0.08),
                            in: Capsule()
                        )
                        .foregroundStyle(
                            appState.currentConversationWorkspaceToolsEnabled
                                ? Color.accentColor
                                : .secondary
                        )
                }
                .buttonStyle(.plain)
                .disabled(appState.currentConversationProjectRootPath == nil)
                .help(
                    appState.currentConversationProjectRootPath == nil
                        ? "Attach Folder first, then let the model list, read, and search files in that folder"
                        : "Let the model list, read, and search files in the attached folder"
                )
                .accessibilityIdentifier("chat.workspaceToolsButton")

                Button {
                    appState.updateWorkspaceMutatingToolsEnabled(
                        !appState.currentConversationWorkspaceMutatingToolsEnabled
                    )
                } label: {
                    Label("Allow edits", systemImage: "pencil.and.scribble")
                        .font(.caption.weight(.medium))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(
                            appState.currentConversationWorkspaceMutatingToolsEnabled
                                ? Color.accentColor.opacity(0.16)
                                : Color.secondary.opacity(0.08),
                            in: Capsule()
                        )
                        .foregroundStyle(
                            appState.currentConversationWorkspaceMutatingToolsEnabled
                                ? Color.accentColor
                                : .secondary
                        )
                }
                .buttonStyle(.plain)
                .disabled(appState.currentConversationProjectRootPath == nil)
                .help(
                    appState.currentConversationProjectRootPath == nil
                        ? "Attach Folder first, then allow the model to write and edit files after approval"
                        : "Allow the model to write and edit files in the attached folder; each change needs approval"
                )
                .accessibilityIdentifier("chat.workspaceMutatingToolsButton")

                Spacer()

                if let tokens = viewModel.tokenCount {
                    Text("\(tokens.total) tok")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                        .monospacedDigit()
                }
            }
        }

        private func toggleMCPServer(_ server: MCPServerConfig) {
            var selected = appState.currentConversationMCPServerIDs
            if let index = selected.firstIndex(of: server.id) {
                selected.remove(at: index)
            } else {
                selected.append(server.id)
            }
            appState.updateMCPServerSelection(selected)
        }

        private func serverTitle(_ server: MCPServerConfig) -> String {
            server.label.isEmpty ? "Untitled" : server.label
        }
    }
#endif
