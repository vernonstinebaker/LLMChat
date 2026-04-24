import SwiftUI

// MARK: - MCP Settings View

/// Sheet for managing globally configured MCP servers or per-conversation activation.
struct MCPSettingsView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.dismiss) private var dismiss

    @State private var servers: [MCPServerConfig] = []
    @State private var activeServerIDs: [UUID] = []
    @State private var editingServer: MCPServerConfig?
    var storesGlobally: Bool = false

    var body: some View {
        NavigationStack {
            Group {
                if storesGlobally, servers.isEmpty {
                    ContentUnavailableView(
                        "No MCP Servers",
                        systemImage: "wrench.and.screwdriver",
                        description: Text(
                            "Tap + to configure a reusable MCP server."
                        )
                    )
                } else if storesGlobally {
                    serverList
                } else {
                    selectionList
                }
            }
            .navigationTitle(storesGlobally ? "MCP Servers" : "MCP Tools")
            #if os(iOS)
                .navigationBarTitleDisplayMode(.inline)
            #endif
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Done") { dismiss() }
                    }
                    if storesGlobally {
                        ToolbarItem(placement: .primaryAction) {
                            Button {
                                editingServer = MCPServerConfig()
                            } label: {
                                Image(systemName: "plus")
                            }
                            .accessibilityIdentifier("mcp.addServer")
                        }
                    }
                }
                .sheet(item: $editingServer) { server in
                    MCPServerEditView(server: server) { saved in
                        if let index = servers.firstIndex(where: { $0.id == saved.id }) {
                            servers[index] = saved
                        } else {
                            servers.append(saved)
                        }
                    }
                }
        }
        .onAppear {
            servers = appState.configuredMCPServers
            activeServerIDs = appState.currentConversationMCPServers.map(\.id)
        }
        .onDisappear {
            if storesGlobally {
                appState.updateConfiguredMCPServers(servers)
            }
        }
    }

    private var serverList: some View {
        List {
            ForEach(servers) { server in
                Button {
                    editingServer = server
                } label: {
                    serverRow(server)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier(serverIdentifier(prefix: "mcp.configured", server: server))
            }
            .onDelete { indexSet in
                servers.remove(atOffsets: indexSet)
            }
        }
    }

    private var selectionList: some View {
        let activeServers = selectedServers
        let availableServers = availableServersToActivate

        return List {
            Section {
                Text("Active Servers: \(activeServers.count)")
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
                    .accessibilityIdentifier("mcp.activeCount")
            }

            if activeServers.isEmpty {
                ContentUnavailableView(
                    "No Active MCP Servers",
                    systemImage: "wrench.and.screwdriver",
                    description: Text("Activate configured MCP servers for this conversation.")
                )
            } else {
                Section("Active") {
                    ForEach(activeServers) { server in
                        serverRow(server)
                            .accessibilityIdentifier(serverIdentifier(prefix: "mcp.active", server: server))
                    }
                    .onDelete { indexSet in
                        activeServerIDs.remove(atOffsets: indexSet)
                        appState.updateMCPServerSelection(activeServerIDs)
                    }
                }
            }

            if availableServers.isEmpty {
                if servers.isEmpty {
                    Section {
                        Text("Configure reusable MCP servers in Settings first.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            } else {
                Section("Available") {
                    ForEach(availableServers) { server in
                        Button {
                            activeServerIDs.append(server.id)
                            appState.updateMCPServerSelection(activeServerIDs)
                        } label: {
                            HStack(spacing: 12) {
                                serverRow(server)
                                Spacer(minLength: 0)
                                Image(systemName: "plus.circle.fill")
                                    .font(.title3)
                                    .foregroundStyle(.tint)
                            }
                            .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier(serverIdentifier(prefix: "mcp.activate", server: server))
                    }
                }
            }
        }
    }

    private var selectedServers: [MCPServerConfig] {
        let serversByID = Dictionary(uniqueKeysWithValues: servers.map { ($0.id, $0) })
        return activeServerIDs.compactMap { serversByID[$0] }
    }

    private var availableServersToActivate: [MCPServerConfig] {
        servers.filter { server in
            !activeServerIDs.contains(server.id)
        }
    }

    private func serverRow(_ server: MCPServerConfig) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(server.label.isEmpty ? "Untitled" : server.label)
                    .font(.subheadline)
                    .foregroundStyle(.primary)
                Spacer()
                Text(server.transportType.displayName)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(.regularMaterial, in: Capsule())
            }
            Text(server.transportType == .http ? server.url : server.command)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }

    private func serverIdentifier(prefix: String, server: MCPServerConfig) -> String {
        let name = server.label.trimmingCharacters(in: .whitespacesAndNewlines)
        return name.isEmpty ? "\(prefix).\(server.id.uuidString)" : "\(prefix).\(name)"
    }
}

// MARK: - MCP Server Edit View

struct MCPServerEditView: View {
    @Environment(\.dismiss) private var dismiss

    @State private var server: MCPServerConfig
    @State private var argsText: String

    let onSave: (MCPServerConfig) -> Void

    init(server: MCPServerConfig, onSave: @escaping (MCPServerConfig) -> Void) {
        _server = State(initialValue: server)
        _argsText = State(initialValue: server.args.joined(separator: " "))
        self.onSave = onSave
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Identity") {
                    TextField("Label", text: $server.label)
                        .autocorrectionDisabled()
                        .accessibilityIdentifier("mcp.edit.label")
                }

                Section("Transport") {
                    transportPicker
                    transportFields
                }
            }
            .navigationTitle(server.label.isEmpty ? "New Server" : server.label)
            #if os(iOS)
                .navigationBarTitleDisplayMode(.inline)
            #endif
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { dismiss() }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Save") { save() }
                            .disabled(!isValid)
                            .accessibilityIdentifier("mcp.edit.save")
                    }
                }
        }
    }

    @ViewBuilder
    private var transportPicker: some View {
        #if os(macOS)
            Picker("Type", selection: $server.transportType) {
                ForEach(MCPTransportType.allCases, id: \.self) { type in
                    Text(type.displayName).tag(type)
                }
            }
            .pickerStyle(.segmented)
        #else
            // stdio is macOS-only; always HTTP on iOS.
            LabeledContent("Type", value: MCPTransportType.http.displayName)
                .onAppear { server.transportType = .http }
        #endif
    }

    @ViewBuilder
    private var transportFields: some View {
        if server.transportType == .http {
            TextField("URL", text: $server.url)
                .autocorrectionDisabled()
                .accessibilityIdentifier("mcp.edit.url")
            #if os(iOS)
                .keyboardType(.URL)
                .textInputAutocapitalization(.never)
            #endif
        } else {
            TextField("Command path", text: $server.command)
                .autocorrectionDisabled()
                .accessibilityIdentifier("mcp.edit.command")
            #if os(iOS)
                .textInputAutocapitalization(.never)
            #endif
            TextField("Arguments (space-separated)", text: $argsText)
                .autocorrectionDisabled()
                .accessibilityIdentifier("mcp.edit.args")
            #if os(iOS)
                .textInputAutocapitalization(.never)
            #endif
                .font(.system(.caption, design: .monospaced))
        }
    }

    private var isValid: Bool {
        switch server.transportType {
        case .http:
            !server.url.isEmpty && URL(string: server.url) != nil
        case .stdio:
            !server.command.isEmpty
        }
    }

    private func save() {
        var toSave = server
        toSave.args = argsText
            .split(separator: " ", omittingEmptySubsequences: true)
            .map(String.init)
        onSave(toSave)
        dismiss()
    }
}
