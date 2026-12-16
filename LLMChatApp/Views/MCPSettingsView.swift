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

/// Discriminated state for a connection test: replaces the old
/// `isTestingConnection` / `testSucceeded` / `validationMessage` matrix.
private enum ConnectionTestState: Equatable {
    case idle
    case testing
    case succeeded(String)
    case failed(String)

    var isTesting: Bool {
        self == .testing
    }

    var isSucceeded: Bool {
        if case .succeeded = self { return true }
        return false
    }
}

// MARK: - MCP Settings View

/// Sheet for managing globally configured MCP servers or per-conversation activation.
struct MCPSettingsView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.dismiss) private var dismiss

    @State private var activeServerIDs: [UUID] = []
    @State private var editingServer: MCPServerConfig?

    enum Mode {
        case manageServers
        case selectForConversation
    }

    private let mode: Mode

    init(storesGlobally: Bool = false) {
        mode = storesGlobally ? .manageServers : .selectForConversation
    }

    var body: some View {
        NavigationStack {
            Group {
                switch mode {
                case .manageServers:
                    if configuredServers.isEmpty {
                        ContentUnavailableView(
                            "No MCP Servers",
                            systemImage: "wrench.and.screwdriver",
                            description: Text(
                                "Tap + to configure a reusable MCP server."
                            )
                        )
                    } else {
                        serverList
                    }
                case .selectForConversation:
                    selectionList
                }
            }
            .navigationTitle(mode == .manageServers ? "MCP Servers" : "MCP Tools")
            #if os(iOS)
                .navigationBarTitleDisplayMode(.inline)
            #endif
                .toolbar {
                    #if os(iOS)
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Done") { dismiss() }
                        }
                    #endif
                    if mode == .manageServers {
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
                        if mode == .manageServers {
                            appState.upsertMCPServer(saved)
                        }
                    }
                }
        }
        .onAppear {
            activeServerIDs = appState.currentConversationMCPServers.map(\.id)
        }
        .appSheetPresentation()
    }

    private var configuredServers: [MCPServerConfig] {
        appState.configuredMCPServers
    }

    private var serverList: some View {
        List {
            ForEach(configuredServers) { server in
                Button {
                    editingServer = server
                } label: {
                    serverRow(server)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier(serverIdentifier(prefix: "mcp.configured", server: server))
            }
            .onDelete { indexSet in
                for id in indexSet.map({ configuredServers[$0].id }) {
                    appState.deleteMCPServer(id: id)
                }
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
                if configuredServers.isEmpty {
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
}

private extension MCPSettingsView {
    var selectedServers: [MCPServerConfig] {
        let serversByID = Dictionary(uniqueKeysWithValues: configuredServers.map { ($0.id, $0) })
        return activeServerIDs.compactMap { serversByID[$0] }
    }

    var availableServersToActivate: [MCPServerConfig] {
        configuredServers.filter { server in
            !activeServerIDs.contains(server.id)
        }
    }

    func serverRow(_ server: MCPServerConfig) -> some View {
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
            Text(transportSummary(for: server))
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }

    func transportSummary(for server: MCPServerConfig) -> String {
        switch server.transport {
        case let .http(url): url
        case let .stdio(command, _, _): command
        }
    }

    func serverIdentifier(prefix: String, server: MCPServerConfig) -> String {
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
    @State private var connectionTest: ConnectionTestState = .idle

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
                    SettingsSheetContent {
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
                        .disabled(!isValid || !connectionTest.isSucceeded)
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
        .appSheetPresentation()
    }
}

private extension MCPServerEditView {
    var serverSection: some View {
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
    var transportSection: some View {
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

    var environmentSection: some View {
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

    var connectionSection: some View {
        SettingsSubsection(label: "Connection") {
            VStack(alignment: .leading, spacing: 10) {
                Button {
                    Task { await testConnection() }
                } label: {
                    HStack(spacing: 8) {
                        if connectionTest.isTesting {
                            ProgressView().controlSize(.small)
                        }
                        Text(connectionTest.isTesting ? "Testing…" : "Test Connection")
                    }
                }
                .buttonStyle(SettingsButtonStyle(isPrimary: false))
                .disabled(connectionTest.isTesting || !isValid)

                switch connectionTest {
                case .idle, .testing:
                    EmptyView()
                case let .succeeded(message):
                    Text(message)
                        .font(.system(size: 12))
                        .foregroundStyle(.green)
                case let .failed(message):
                    Text(message)
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    var transportPicker: some View {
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

    func argumentRow(_ argument: Binding<MCPArgumentDraft>) -> some View {
        inputRow(text: argument.value, placeholder: "argument") {
            arguments.removeAll { $0.id == argument.wrappedValue.id }
        }
        .accessibilityIdentifier("mcp.edit.args.\(argument.wrappedValue.id.uuidString)")
    }

    func environmentRow(_ variable: Binding<MCPEnvironmentVariableDraft>) -> some View {
        HStack(spacing: 8) {
            StyledSettingsTextField(text: variable.key, placeholder: "VARIABLE_NAME")
            StyledSettingsTextField(text: variable.value, placeholder: "value")
            removeButton { environmentVars.removeAll { $0.id == variable.wrappedValue.id } }
        }
    }

    func inputRow(
        text: Binding<String>,
        placeholder: String,
        onRemove: @escaping () -> Void
    ) -> some View {
        HStack(spacing: 8) {
            StyledSettingsTextField(text: text, placeholder: placeholder)
            removeButton(action: onRemove)
        }
    }

    func addButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: "plus.circle")
        }
        .buttonStyle(.plain)
        .foregroundStyle(Color.accentColor)
    }

    func removeButton(action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: "minus.circle.fill")
                .foregroundStyle(.red)
        }
        .buttonStyle(.plain)
    }

    var isValid: Bool {
        switch server.transportType {
        case .http:
            !server.url.isEmpty && URL(string: server.url) != nil
        case .stdio:
            !server.command.isEmpty
        }
    }

    func save() {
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

    func testConnection() async {
        connectionTest = .testing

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
            connectionTest = .succeeded(
                tools.isEmpty
                    ? "Connected successfully. No tools were reported."
                    : "Connected successfully. \(tools.count) tool\(tools.count == 1 ? "" : "s") available."
            )
        } catch {
            connectionTest = .failed(error.localizedDescription)
        }
    }

    func validatedServerCandidate() -> MCPServerConfig {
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

    func resetValidationState() {
        guard !connectionTest.isTesting else { return }
        connectionTest = .idle
    }
}
