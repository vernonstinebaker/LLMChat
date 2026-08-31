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
            VStack(spacing: 0) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        serverSection
                        SettingsDivider()
                        transportSection
                        if server.transportType == .stdio {
                            SettingsDivider()
                            environmentSection
                        }
                        SettingsDivider()
                        connectionSection
                    }
                    .padding(20)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }

                Divider()
                HStack {
                    Spacer()
                    Button("Cancel") { dismiss() }
                        .keyboardShortcut(.cancelAction)
                    Button("Save") { save() }
                        .keyboardShortcut(.defaultAction)
                        .buttonStyle(SettingsButtonStyle(isPrimary: true))
                        .disabled(!isValid || !testSucceeded)
                        .accessibilityIdentifier("mcp.edit.save")
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 14)
            }
            .navigationTitle(server.label.isEmpty ? "Add MCP Server" : "Edit MCP Server")
            .onChange(of: server) { _, _ in resetValidationState() }
            .onChange(of: arguments) { _, _ in resetValidationState() }
            .onChange(of: environmentVars) { _, _ in resetValidationState() }
            #if os(iOS)
                .navigationBarTitleDisplayMode(.inline)
            #endif
                .frame(minWidth: 480, minHeight: 480)
        }
    }

    private var serverSection: some View {
        SettingsSubsection(label: "Server") {
            VStack(alignment: .leading, spacing: 12) {
                SettingsField(label: "Name") {
                    StyledSettingsTextField(text: $server.label, placeholder: "server-name")
                        .accessibilityIdentifier("mcp.edit.label")
                }
                SettingsField(label: "Transport") { transportPicker }
            }
        }
    }

    @ViewBuilder
    private var transportSection: some View {
        if server.transportType == .http {
            SettingsSubsection(label: "HTTP") {
                SettingsField(label: "MCP endpoint") {
                    StyledSettingsTextField(text: $server.url, placeholder: "https://host.example/mcp")
                        .accessibilityIdentifier("mcp.edit.url")
                }
            }
        } else {
            SettingsSubsection(label: "Stdio") {
                VStack(alignment: .leading, spacing: 12) {
                    SettingsField(label: "Command") {
                        StyledSettingsTextField(text: $server.command, placeholder: "~/bin/server-name")
                            .accessibilityIdentifier("mcp.edit.command")
                    }
                    SettingsField(label: "Arguments") {
                        VStack(spacing: 8) {
                            ForEach($arguments) { $argument in argumentRow($argument) }
                            addButton("Add Argument") { arguments.append(MCPArgumentDraft(value: "")) }
                        }
                    }
                }
            }
        }
    }

    private var environmentSection: some View {
        SettingsSubsection(label: "Environment") {
            VStack(alignment: .leading, spacing: 8) {
                ForEach($environmentVars) { $variable in environmentRow($variable) }
                addButton("Add Environment Variable") {
                    environmentVars.append(MCPEnvironmentVariableDraft(key: "", value: ""))
                }
                Text("Environment variables are supplied only to this MCP server process.")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var connectionSection: some View {
        SettingsSubsection(label: "Connection") {
            VStack(alignment: .leading, spacing: 10) {
                Button {
                    Task { await testConnection() }
                } label: {
                    HStack(spacing: 8) {
                        if isTestingConnection {
                            ProgressView().controlSize(.small)
                        }
                        Text(isTestingConnection ? "Testing…" : "Test Connection")
                    }
                }
                .buttonStyle(SettingsButtonStyle(isPrimary: false))
                .disabled(isTestingConnection || !isValid)

                if let validationMessage {
                    Text(validationMessage)
                        .font(.system(size: 12))
                        .foregroundStyle(testSucceeded ? .green : .secondary)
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

    private func argumentRow(_ argument: Binding<MCPArgumentDraft>) -> some View {
        inputRow(text: argument.value, placeholder: "argument") {
            arguments.removeAll { $0.id == argument.wrappedValue.id }
        }
        .accessibilityIdentifier("mcp.edit.args.\(argument.wrappedValue.id.uuidString)")
    }

    private func environmentRow(_ variable: Binding<MCPEnvironmentVariableDraft>) -> some View {
        HStack(spacing: 8) {
            StyledSettingsTextField(text: variable.key, placeholder: "VARIABLE_NAME")
            StyledSettingsTextField(text: variable.value, placeholder: "value")
            removeButton { environmentVars.removeAll { $0.id == variable.wrappedValue.id } }
        }
    }

    private func inputRow(
        text: Binding<String>,
        placeholder: String,
        onRemove: @escaping () -> Void
    ) -> some View {
        HStack(spacing: 8) {
            StyledSettingsTextField(text: text, placeholder: placeholder)
            removeButton(action: onRemove)
        }
    }

    private func addButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: "plus.circle")
        }
        .buttonStyle(.plain)
        .foregroundStyle(Color.accentColor)
    }

    private func removeButton(action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: "minus.circle.fill")
                .foregroundStyle(.red)
        }
        .buttonStyle(.plain)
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
