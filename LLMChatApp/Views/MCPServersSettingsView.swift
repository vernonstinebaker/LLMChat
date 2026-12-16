import LLMChatKit
import SwiftUI

// MARK: - MCP Servers Settings (LLMServerPlus mcpContent conventions)

/// Settings-window MCP management: glass-card server rows, Configured
/// subsection, add/edit/delete. Per-conversation activation lives in the chat.
struct MCPServersSettingsView: View {
    @Environment(AppState.self) private var appState

    @State private var modal: MCPSettingsModal?
    @State private var serverTools: [UUID: [ToolDefinition]] = [:]
    @State private var toolSearchText = ""
    @State private var serverExpansion = MCPServerExpansionState()
    @State private var toolGroupExpansion = MCPToolGroupExpansionState()

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            MCPConfiguredServersSection(
                servers: appState.configuredMCPServers,
                serverTools: serverTools,
                toolSearchText: toolSearchText,
                serverExpansion: $serverExpansion,
                toolGroupExpansion: $toolGroupExpansion,
                onExpandAll: expandAllTools,
                onCollapseAll: collapseAllTools,
                canChangeExpansion: hasDiscoveredTools,
                onAdd: { modal = .edit(MCPServerConfig()) },
                onEdit: { modal = .edit($0) },
                onDelete: { modal = .delete($0) }
            )
        }
        .sheet(item: editSheetItem) { server in
            MCPServerEditView(server: server) { saved in
                appState.upsertMCPServer(saved)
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
            isPresented: deleteDialogPresented,
            titleVisibility: .visible
        ) {
            Button("Delete", role: .destructive) {
                if let id = modal?.deleteServerID {
                    appState.deleteMCPServer(id: id)
                }
                modal = nil
            }
            Button("Cancel", role: .cancel) { modal = nil }
        }
        .searchable(
            text: $toolSearchText,
            placement: .toolbar,
            prompt: "Search MCP tools..."
        )
    }

    private var hasDiscoveredTools: Bool {
        serverTools.values.contains { !$0.isEmpty }
    }

    private var editSheetItem: Binding<MCPServerConfig?> {
        Binding(
            get: { modal?.editServer },
            set: { modal = $0.map { .edit($0) } }
        )
    }

    private var deleteDialogPresented: Binding<Bool> {
        Binding(
            get: { modal?.deleteServerID != nil },
            set: { if !$0 { modal = nil } }
        )
    }

    private func expandAllTools() {
        withAnimation(.easeInOut(duration: 0.18)) {
            serverExpansion.setAllExpanded(true)
            toolGroupExpansion.setAllExpanded(true)
        }
    }

    private func collapseAllTools() {
        withAnimation(.easeInOut(duration: 0.18)) {
            serverExpansion.setAllExpanded(false)
            toolGroupExpansion.setAllExpanded(false)
        }
    }
}

/// Discriminated modal state: editing a server or confirming its deletion.
private enum MCPSettingsModal: Identifiable {
    case edit(MCPServerConfig)
    case delete(UUID)

    var id: String {
        switch self {
        case let .edit(server): "edit-\(server.id.uuidString)"
        case let .delete(id): "delete-\(id.uuidString)"
        }
    }

    var editServer: MCPServerConfig? {
        if case let .edit(server) = self { return server }
        return nil
    }

    var deleteServerID: UUID? {
        if case let .delete(id) = self { return id }
        return nil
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

private struct MCPConfiguredServersSection: View {
    let servers: [MCPServerConfig]
    let serverTools: [UUID: [ToolDefinition]]
    let toolSearchText: String
    @Binding var serverExpansion: MCPServerExpansionState
    @Binding var toolGroupExpansion: MCPToolGroupExpansionState
    let onExpandAll: () -> Void
    let onCollapseAll: () -> Void
    let canChangeExpansion: Bool
    let onAdd: () -> Void
    let onEdit: (MCPServerConfig) -> Void
    let onDelete: (UUID) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            MCPConfiguredServersHeader(
                serverCount: servers.count,
                canChangeExpansion: canChangeExpansion,
                onExpandAll: onExpandAll,
                onCollapseAll: onCollapseAll
            )

            if servers.isEmpty {
                SettingsEmptyState(
                    title: "No MCP servers configured",
                    subtitle: "Add stdio or HTTP MCP servers to expose more tools.",
                    systemImage: "wrench.and.screwdriver"
                )
            } else {
                VStack(spacing: 0) {
                    ForEach(servers) { server in
                        MCPServerSettingsCard(
                            server: server,
                            tools: serverTools[server.id],
                            toolSearchText: toolSearchText,
                            isExpanded: Binding(
                                get: { serverExpansion.isExpanded(serverID: server.id) },
                                set: { serverExpansion.setExpanded($0, for: server.id) }
                            ),
                            toolGroupExpansion: $toolGroupExpansion,
                            onEdit: { onEdit(server) },
                            onDelete: { onDelete(server.id) }
                        )

                        if server.id != servers.last?.id {
                            SettingsDivider()
                        }
                    }
                }
                .background {
                    InputSurface(cornerRadius: 14)
                }
            }

            HStack {
                Button(action: onAdd) {
                    Label("Add MCP Server", systemImage: "plus")
                }
                .buttonStyle(SettingsButtonStyle(isPrimary: true))
                .accessibilityIdentifier("mcp.addServer")
                Spacer()
            }
        }
    }
}

private struct MCPConfiguredServersHeader: View {
    let serverCount: Int
    let canChangeExpansion: Bool
    let onExpandAll: () -> Void
    let onCollapseAll: () -> Void

    var body: some View {
        HStack(spacing: 7) {
            Capsule()
                .fill(Color.accentColor)
                .frame(width: 4, height: 14)
            Text("CONFIGURED (\(serverCount))")
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(.tertiary)
                .tracking(0.55)

            Spacer(minLength: 12)

            MCPGlobalExpansionControl(
                isEnabled: canChangeExpansion,
                onExpandAll: onExpandAll,
                onCollapseAll: onCollapseAll
            )
        }
    }
}

private struct MCPGlobalExpansionControl: View {
    let isEnabled: Bool
    let onExpandAll: () -> Void
    let onCollapseAll: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            Button("Expand All", action: onExpandAll)
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .accessibilityIdentifier("mcp.expandAllTools")

            Divider()
                .frame(height: 16)

            Button("Collapse All", action: onCollapseAll)
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .accessibilityIdentifier("mcp.collapseAllTools")
        }
        .font(.system(size: 11, weight: .medium))
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .padding(3)
        .background {
            InputSurface(cornerRadius: 9)
        }
    }
}

private struct MCPServerSettingsCard: View {
    @Environment(AppState.self) private var appState
    let server: MCPServerConfig
    let tools: [ToolDefinition]?
    let toolSearchText: String
    @Binding var isExpanded: Bool
    @Binding var toolGroupExpansion: MCPToolGroupExpansionState
    let onEdit: () -> Void
    let onDelete: () -> Void

    private var detailText: String {
        switch server.transport {
        case let .http(url): url
        case let .stdio(command, _, _): command
        }
    }

    private var matchingTools: [ToolDefinition] {
        MCPToolGrouper.filter(tools ?? [], matching: toolSearchText)
    }

    private var isSearchingTools: Bool {
        !toolSearchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var toolCountLabel: String {
        guard let tools else { return "Loading" }
        guard isSearchingTools else { return "\(tools.count) tools" }
        return "\(matchingTools.count)/\(tools.count) tools"
    }

    private var canExpand: Bool {
        !(tools ?? []).isEmpty
    }

    private var showsToolTree: Bool {
        (isExpanded || isSearchingTools) && !matchingTools.isEmpty
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                Button {
                    withAnimation(.easeInOut(duration: 0.18)) {
                        isExpanded.toggle()
                    }
                } label: {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(canExpand ? .secondary : .tertiary)
                        .rotationEffect(.degrees(isExpanded ? 90 : 0))
                        .frame(width: 12, height: 28)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(!canExpand)
                .help(isSearchingTools ? "\(matchingTools.count) matching tools" : toolCountLabel)
                .accessibilityIdentifier("mcp.server.disclosure.\(server.label)")
                .accessibilityValue(isExpanded ? "Expanded" : "Collapsed")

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

                HStack(spacing: 4) {
                    Text(toolCountLabel)
                        .font(.system(size: 10, weight: .semibold, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(Color.primary.opacity(0.06)))

                    Button(action: onEdit) {
                        Image(systemName: "pencil")
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                            .frame(width: 28, height: 28)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help("Edit")

                    Button(action: onDelete) {
                        Image(systemName: "trash")
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                            .frame(width: 28, height: 28)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help("Remove")
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 9)

            if showsToolTree {
                MCPToolScrollContainer {
                    MCPServerToolTree(
                        groups: MCPToolGrouper.group(matchingTools),
                        serverID: server.id,
                        toolGroupExpansion: $toolGroupExpansion
                    )
                }
                .accessibilityIdentifier("mcp.server.toolList.\(server.label)")
            }
        }
    }
}

struct MCPToolScrollContainer<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        ScrollView(.vertical) {
            content
        }
        .frame(maxHeight: MCPToolListLayout.maximumHeight)
    }
}

// MARK: - Tool Tree

private struct MCPServerToolTree: View {
    let groups: [MCPToolGrouper.Group]
    let serverID: UUID
    @Binding var toolGroupExpansion: MCPToolGroupExpansionState

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(groups) { group in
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
        .padding(.leading, 20)
        .padding(.trailing, 10)
        .padding(.bottom, 8)
        .background(alignment: .leading) {
            Rectangle()
                .fill(Color.primary.opacity(0.12))
                .frame(width: 1.5)
                .padding(.leading, 5.25)
        }
    }

    private func toolGroupID(for group: MCPToolGrouper.Group) -> String {
        "\(serverID.uuidString)/\(group.id)"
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
