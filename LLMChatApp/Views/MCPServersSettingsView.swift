import LLMChatKit
import SwiftUI

// MARK: - MCP Servers Settings

/// Settings-window MCP management in the Providers style: glass cards,
/// Configured subsection label, and add/edit/delete.
struct MCPServersSettingsView: View {
    @Environment(AppState.self) private var appState

    @State private var editingServer: MCPServerConfig?
    @State private var isNewServer = false
    @State private var confirmDeleteID: UUID?

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                SettingsSectionLabel(title: "Configured")
                Spacer()
                Button {
                    isNewServer = true
                    editingServer = MCPServerConfig()
                } label: {
                    Label("Add MCP Server", systemImage: "plus")
                }
                .accessibilityIdentifier("mcp.addServer")
            }

            if appState.configuredMCPServers.isEmpty {
                ContentUnavailableView(
                    "No MCP Servers",
                    systemImage: "wrench.and.screwdriver",
                    description: Text("Add an MCP server to extend the assistant with tools.")
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    VStack(spacing: 12) {
                        ForEach(appState.configuredMCPServers) { server in
                            MCPServerSettingsCard(
                                server: server,
                                onEdit: { editingServer = server },
                                onDelete: { confirmDeleteID = server.id }
                            )
                        }
                    }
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
            "Delete \(editingServer?.label ?? confirmDeleteLabel ?? "server")?",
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

    private var confirmDeleteLabel: String? {
        appState.configuredMCPServers.first { $0.id == confirmDeleteID }?.label
    }
}

// MARK: - Server Card

private struct MCPServerSettingsCard: View {
    let server: MCPServerConfig
    let onEdit: () -> Void
    let onDelete: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: server.transportType == .http ? "network" : "terminal")
                .font(.title3)
                .foregroundStyle(.tint)
                .frame(width: 36, height: 36)
                .background(Color.purple.opacity(0.12), in: .rect(cornerRadius: DesignTokens.CornerRadius.button))

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(server.label.isEmpty ? "Untitled" : server.label)
                        .font(.subheadline.weight(.semibold))

                    Text(server.transportType.displayName)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(.quaternary, in: Capsule())
                }

                Text(server.transportType == .http ? server.url : server.command)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 8)

            Button {
                onEdit()
            } label: {
                Image(systemName: "pencil.circle.fill")
                    .foregroundStyle(.tint)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("mcp.edit.\(server.label)")

            Button(role: .destructive) {
                onDelete()
            } label: {
                Image(systemName: "minus.circle.fill")
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("mcp.delete.\(server.label)")
        }
        .padding(12)
        .glassSurface()
    }
}
