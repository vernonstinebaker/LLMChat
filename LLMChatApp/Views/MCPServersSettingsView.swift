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
    @State private var serverTools: [UUID: [ToolDefinition]] = [:]
    @State private var toolSearchText = ""
    @State private var toolGroupExpansion = MCPToolGroupExpansionState()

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
                                tools: serverTools[server.id],
                                toolSearchText: toolSearchText,
                                toolGroupExpansion: $toolGroupExpansion,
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
        .task {
            await loadServerTools()
        }
        .onChange(of: appState.configuredMCPServers) { _, _ in
            Task { await loadServerTools() }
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
        .searchable(
            text: $toolSearchText,
            placement: .toolbar,
            prompt: "Search MCP tools..."
        )
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                Button("Expand All") {
                    withAnimation(.easeInOut(duration: 0.18)) {
                        toolGroupExpansion.setAllExpanded(true)
                    }
                }
                .disabled(!hasDiscoveredTools)
                .accessibilityIdentifier("mcp.expandAllTools")

                Button("Collapse All") {
                    withAnimation(.easeInOut(duration: 0.18)) {
                        toolGroupExpansion.setAllExpanded(false)
                    }
                }
                .disabled(!hasDiscoveredTools)
                .accessibilityIdentifier("mcp.collapseAllTools")
            }
        }
    }

    private var hasDiscoveredTools: Bool {
        serverTools.values.contains { !$0.isEmpty }
    }
}

// MARK: - Tool Discovery

extension MCPServersSettingsView {
    /// Connects to each configured server and caches its advertised tools so
    /// the cards can show tool counts and expandable tool lists.
    private func loadServerTools() async {
        for server in appState.configuredMCPServers {
            guard serverTools[server.id] == nil else { continue }
            guard let client = server.makeClient() else {
                serverTools[server.id] = []
                continue
            }
            let tools = await (try? client.listTools()) ?? []
            serverTools[server.id] = tools
        }
    }
}

// MARK: - Server Card (LLMServerPlus MCPServerCard conventions)

private struct MCPServerSettingsCard: View {
    @Environment(AppState.self) private var appState
    let server: MCPServerConfig
    let tools: [ToolDefinition]?
    let toolSearchText: String
    @Binding var toolGroupExpansion: MCPToolGroupExpansionState
    let onEdit: () -> Void
    let onDelete: () -> Void

    @State private var expanded = false

    private var detailText: String {
        server.transportType == .http ? server.url : server.command
    }

    private var matchingTools: [ToolDefinition] {
        MCPToolGrouper.filter(tools ?? [], matching: toolSearchText)
    }

    private var isSearchingTools: Bool {
        !toolSearchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var toolCountLabel: String {
        guard let tools else { return "" }
        guard isSearchingTools else { return "\(tools.count)" }
        return "\(matchingTools.count)/\(tools.count)"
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

            if let tools {
                Button {
                    withAnimation(.easeInOut(duration: 0.18)) {
                        expanded.toggle()
                    }
                } label: {
                    HStack(spacing: 3) {
                        Text(toolCountLabel)
                            .font(.system(size: 10, weight: .semibold, design: .monospaced))
                            .foregroundStyle(.secondary)
                        Image(systemName: "chevron.right")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(.secondary)
                            .rotationEffect(.degrees(expanded ? 90 : 0))
                    }
                    .padding(.horizontal, 6)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(Color.primary.opacity(0.06)))
                    .frame(minWidth: 38, minHeight: 28)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(isSearchingTools ? "\(matchingTools.count) matching tools" : "\(tools.count) tools")
                .accessibilityIdentifier("mcp.server.tools.\(server.label)")
            }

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

        if expanded || isSearchingTools, !matchingTools.isEmpty {
            Divider().opacity(0.4).padding(.leading, 30)
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(MCPToolGrouper.group(matchingTools)) { group in
                        MCPToolGroupDisclosure(
                            group: group,
                            isExpanded: Binding(
                                get: {
                                    toolGroupExpansion.isExpanded(groupID: toolGroupID(for: group))
                                },
                                set: { expanded in
                                    toolGroupExpansion.setExpanded(expanded, for: toolGroupID(for: group))
                                }
                            )
                        )
                    }
                }
                .padding(.bottom, 8)
            }
            .frame(maxHeight: 280)
        }
    }

    private func toolGroupID(for group: MCPToolGrouper.Group) -> String {
        "\(server.id.uuidString)/\(group.id)"
    }
}

// MARK: - Tool Group Disclosure

private struct MCPToolGroupDisclosure: View {
    let group: MCPToolGrouper.Group
    @Binding var isExpanded: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                withAnimation(.easeInOut(duration: 0.18)) {
                    isExpanded.toggle()
                }
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(.secondary)
                        .rotationEffect(.degrees(isExpanded ? 90 : 0))
                        .frame(width: 12)
                    SettingsSectionLabel(title: group.prefix)
                    Spacer(minLength: 8)
                    Text("\(group.tools.count)")
                        .font(.system(size: 10, weight: .semibold, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(Color.primary.opacity(0.06)))
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("mcp.toolGroup.\(group.id)")
            .accessibilityValue(isExpanded ? "Expanded" : "Collapsed")

            if isExpanded {
                ForEach(group.tools) { tool in
                    HStack(spacing: 8) {
                        Image(systemName: "wrench")
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary)
                            .frame(width: 16)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(tool.name)
                                .font(.system(size: 11, weight: .medium, design: .monospaced))
                            if !tool.description.isEmpty {
                                Text(tool.description)
                                    .font(.system(size: 10))
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                }
            }
        }
    }
}
