import SwiftUI

private struct MCPArgumentDraft: Identifiable, Equatable {
    let id: UUID
    var value: String

    init(id: UUID = UUID(), value: String) {
        self.id = id
        self.value = value
    }
}

private struct MCPEnvironmentVariableDraft: Identifiable, Equatable {
    let id: UUID
    var key: String
    var value: String

    init(id: UUID = UUID(), key: String, value: String) {
        self.id = id
        self.key = key
        self.value = value
    }
}

private struct MCPEnvironmentVariableRow: View {
    @Binding var variable: MCPEnvironmentVariableDraft

    var body: some View {
        HStack(spacing: 8) {
            TextField("Key", text: $variable.key)
                .autocorrectionDisabled()
            #if os(iOS)
                .textInputAutocapitalization(.never)
            #endif
            TextField("Value", text: $variable.value)
                .autocorrectionDisabled()
        }
    }
}

private struct MCPArgumentRow: View {
    @Binding var argument: MCPArgumentDraft

    var body: some View {
        TextField("Argument", text: $argument.value)
            .autocorrectionDisabled()
            .font(.system(.caption, design: .monospaced))
        #if os(iOS)
            .textInputAutocapitalization(.never)
        #endif
    }
}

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
                    #if os(iOS)
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Done") { dismiss() }
                        }
                    #endif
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
    @State private var arguments: [MCPArgumentDraft]
    @State private var environmentVars: [MCPEnvironmentVariableDraft]
    @State private var validationMessage: String?
    @State private var isTestingConnection = false
    @State private var testSucceeded = false

    let onSave: (MCPServerConfig) -> Void

    init(server: MCPServerConfig, onSave: @escaping (MCPServerConfig) -> Void) {
        _server = State(initialValue: server)
        _arguments = State(initialValue: server.args.map { MCPArgumentDraft(value: $0) })
        _environmentVars = State(
            initialValue: server.environment
                .map { MCPEnvironmentVariableDraft(key: $0.key, value: $0.value) }
                .sorted { $0.key < $1.key }
        )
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

                if server.transportType == .stdio {
                    Section("Environment Variables") {
                        ForEach($environmentVars) { $variable in
                            MCPEnvironmentVariableRow(variable: $variable)
                        }
                        .onDelete { offsets in
                            environmentVars.remove(atOffsets: offsets)
                        }

                        Button {
                            environmentVars.append(MCPEnvironmentVariableDraft(key: "", value: ""))
                        } label: {
                            Label("Add Variable", systemImage: "plus.circle")
                        }
                    }
                }

                Section("Connection Test") {
                    Button {
                        Task { await testConnection() }
                    } label: {
                        HStack {
                            if isTestingConnection {
                                ProgressView()
                                    .controlSize(.small)
                            }
                            Text(isTestingConnection ? "Testing…" : "Test Connection")
                        }
                    }
                    .disabled(isTestingConnection || !isValid)

                    if let validationMessage {
                        Text(validationMessage)
                            .font(.caption)
                            .foregroundStyle(testSucceeded ? .green : .secondary)
                    }
                }
            }
            .navigationTitle(server.label.isEmpty ? "New Server" : server.label)
            .onChange(of: server) { _, _ in resetValidationState() }
            .onChange(of: arguments) { _, _ in resetValidationState() }
            .onChange(of: environmentVars) { _, _ in resetValidationState() }
            #if os(iOS)
                .navigationBarTitleDisplayMode(.inline)
            #endif
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { dismiss() }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Save") { save() }
                            .disabled(!isValid || !testSucceeded)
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

            ForEach($arguments) { $argument in
                MCPArgumentRow(argument: $argument)
                    .accessibilityIdentifier("mcp.edit.args.\(argument.id.uuidString)")
            }
            .onDelete { offsets in
                arguments.remove(atOffsets: offsets)
            }

            Button {
                arguments.append(MCPArgumentDraft(value: ""))
            } label: {
                Label("Add Argument", systemImage: "plus.circle")
            }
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
        toSave.args = arguments
            .map { $0.value.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        toSave.environment = Dictionary(
            uniqueKeysWithValues: environmentVars
                .map {
                    (
                        $0.key.trimmingCharacters(in: .whitespacesAndNewlines),
                        $0.value
                    )
                }
                .filter { !$0.0.isEmpty }
        )
        onSave(toSave)
        dismiss()
    }

    private func testConnection() async {
        isTestingConnection = true
        validationMessage = nil
        testSucceeded = false

        let candidate = validatedServerCandidate()

        do {
            guard let client = candidate.makeClient() else {
                throw NSError(
                    domain: "MCPSettings",
                    code: 1,
                    userInfo: [NSLocalizedDescriptionKey: "Configuration is incomplete."]
                )
            }
            let tools = try await client.listTools()
            testSucceeded = true
            validationMessage = tools.isEmpty
                ? "Connected successfully. No tools were reported."
                : "Connected successfully. \(tools.count) tool\(tools.count == 1 ? "" : "s") available."
        } catch {
            validationMessage = error.localizedDescription
        }

        isTestingConnection = false
    }

    private func validatedServerCandidate() -> MCPServerConfig {
        var candidate = server
        candidate.args = arguments
            .map { $0.value.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        candidate.environment = Dictionary(
            uniqueKeysWithValues: environmentVars
                .map {
                    (
                        $0.key.trimmingCharacters(in: .whitespacesAndNewlines),
                        $0.value
                    )
                }
                .filter { !$0.0.isEmpty }
        )
        return candidate
    }

    private func resetValidationState() {
        guard !isTestingConnection else { return }
        testSucceeded = false
        validationMessage = nil
    }
}
