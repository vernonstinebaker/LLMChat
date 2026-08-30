import LLMChatKit
import SwiftUI

// MARK: - MCP Servers Settings (LLMServerPlus mcpContent conventions)

/// Settings-window MCP management: glass-card server rows, Configured
/// subsection, add/edit/delete. Per-conversation activation lives in the chat.
struct MCPServersSettingsView: View {
    @Environment(AppState.self) private var appState

    @State private var editingServer: MCPServerConfig?
    @State private var isNewServer = false
    @State private var confirmDeleteID: UUID?

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            SettingsSubsection(label: "Configured") {
                VStack(alignment: .leading, spacing: 0) {
                    if appState.configuredMCPServers.isEmpty {
                        SettingsEmptyState(
                            title: "No MCP servers configured",
                            subtitle: "Add stdio or HTTP MCP servers to expose more tools.",
                            systemImage: "wrench.and.screwdriver"
                        )
                    } else {
                        ForEach(appState.configuredMCPServers) { server in
                            MCPServerSettingsCard(
                                server: server,
                                onEdit: { editingServer = server },
                                onDelete: { confirmDeleteID = server.id }
                            )
                        }
                    }
                    HStack {
                        Button {
                            isNewServer = true
                            editingServer = MCPServerConfig()
                        } label: {
                            Label("Add MCP Server", systemImage: "plus")
                        }
                        .buttonStyle(SettingsButtonStyle(isPrimary: true))
                        .accessibilityIdentifier("mcp.addServer")
                        Spacer()
                    }
                    .padding(.top, 10)
                }
            }
        }
        .sheet(item: $editingServer) { server in
            MCPServerEditView(server: server) { saved in
                var servers = appState.configuredMCPServers
                if let index = servers.firstIndex(where: { $0.id == saved.id }) {
                    servers[index] = saved
                } else {
                    servers.append(saved)
                }
                appState.updateConfiguredMCPServers(servers)
            }
        }
        .confirmationDialog(
            "Delete server?",
            isPresented: Binding(
                get: { confirmDeleteID != nil },
                set: {
                    if !$0 {
                        confirmDeleteID = nil
                    }
                }
            ),
            titleVisibility: .visible
        ) {
            Button("Delete", role: .destructive) {
                if let id = confirmDeleteID {
                    appState.updateConfiguredMCPServers(
                        appState.configuredMCPServers.filter { $0.id != id }
                    )
                }
                confirmDeleteID = nil
            }
            Button("Cancel", role: .cancel) { confirmDeleteID = nil }
        }
    }
}

// MARK: - Server Card (LLMServerPlus MCPServerCard conventions)

private struct MCPServerSettingsCard: View {
    @Environment(AppState.self) private var appState
    let server: MCPServerConfig
    let onEdit: () -> Void
    let onDelete: () -> Void

    private var detailText: String {
        server.transportType == .http ? server.url : server.command
    }

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: server.transportType == .http ? "network" : "terminal.fill")
                .font(.system(size: 13))
                .foregroundStyle(Color.accentColor)
                .frame(width: 20, alignment: .center)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(server.label.isEmpty ? "Untitled" : server.label)
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                    TagBadge(text: server.transportType == .http ? "http" : "stdio")
                }
                if !detailText.isEmpty {
                    Text(detailText)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                if appState.currentConversationMCPServerIDs.contains(server.id) {
                    Text("Enabled in this chat")
                        .font(.system(size: 10, weight: .medium, design: .rounded))
                        .foregroundStyle(.tertiary)
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Spacer(minLength: 8)

            Button {
                onEdit()
            } label: {
                Image(systemName: "pencil")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .frame(width: 28, height: 28)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Edit")

            Button {
                onDelete()
            } label: {
                Image(systemName: "trash")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .frame(width: 28, height: 28)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Remove")
        }
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
