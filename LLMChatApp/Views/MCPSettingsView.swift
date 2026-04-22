import SwiftUI

// MARK: - MCP Settings View

/// Sheet for managing per-conversation MCP server configurations.
struct MCPSettingsView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.dismiss) private var dismiss

    @State private var servers: [MCPServerConfig] = []
    @State private var editingServer: MCPServerConfig?

    var body: some View {
        NavigationStack {
            Group {
                if servers.isEmpty {
                    ContentUnavailableView(
                        "No MCP Servers",
                        systemImage: "wrench.and.screwdriver",
                        description: Text(
                            "Tap + to connect an MCP server to this conversation."
                        )
                    )
                } else {
                    serverList
                }
            }
            .navigationTitle("MCP Servers")
            #if os(iOS)
                .navigationBarTitleDisplayMode(.inline)
            #endif
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Done") { dismiss() }
                    }
                    ToolbarItem(placement: .primaryAction) {
                        Button {
                            editingServer = MCPServerConfig()
                        } label: {
                            Image(systemName: "plus")
                        }
                        .accessibilityIdentifier("mcp.addServer")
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
            servers = appState.currentConversationMCPServers
        }
        .onDisappear {
            appState.updateMCPServers(servers)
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
            }
            .onDelete { indexSet in
                servers.remove(atOffsets: indexSet)
            }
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
    }
}

// MARK: - MCP Server Edit View

private struct MCPServerEditView: View {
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
            #if os(iOS)
                .keyboardType(.URL)
                .textInputAutocapitalization(.never)
            #endif
        } else {
            TextField("Command path", text: $server.command)
                .autocorrectionDisabled()
            #if os(iOS)
                .textInputAutocapitalization(.never)
            #endif
            TextField("Arguments (space-separated)", text: $argsText)
                .autocorrectionDisabled()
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
