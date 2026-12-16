import Foundation

// MARK: - MCP Server Management

extension AppState {
    // MARK: - MCP Server Management

    var currentConversationMCPServerIDs: [UUID] {
        guard let conversation = currentConversation else { return [] }
        return decodeMCPServerSelection(from: conversation.mcpServersJSON)
    }

    var currentConversationMCPServers: [MCPServerConfig] {
        let configuredByID = Dictionary(uniqueKeysWithValues: configuredMCPServers.map { ($0.id, $0) })
        return currentConversationMCPServerIDs.compactMap { configuredByID[$0] }
    }

    var currentConversationProjectRootPath: String? {
        currentConversation?.projectRootPath
    }

    var currentConversationWorkspaceToolsEnabled: Bool {
        currentConversation?.workspaceToolsEnabled == true
    }

    var currentConversationWorkspaceMutatingToolsEnabled: Bool {
        currentConversation?.workspaceMutatingToolsEnabled == true
    }

    func updateMCPServerSelection(_ serverIDs: [UUID]) {
        guard let conversation = currentConversation else { return }
        conversationStore.setMCPServerSelection(uniqueServerIDs(serverIDs), for: conversation)
    }

    func updateProjectRootPath(_ path: String?) {
        guard let conversation = currentConversation else { return }
        conversationStore.setProjectRootPath(path, for: conversation)
    }

    func updateWorkspaceToolsEnabled(_ isEnabled: Bool) {
        guard let conversation = currentConversation else { return }
        conversationStore.setWorkspaceToolsEnabled(isEnabled, for: conversation)
    }

    func updateWorkspaceMutatingToolsEnabled(_ isEnabled: Bool) {
        guard let conversation = currentConversation else { return }
        conversationStore.setWorkspaceMutatingToolsEnabled(isEnabled, for: conversation)
    }

    func updateConfiguredMCPServers(_ servers: [MCPServerConfig]) {
        configuredMCPServers = servers
        pruneMCPSelections(toConfiguredServerIDs: Set(servers.map(\.id)))
    }

    func upsertMCPServer(_ server: MCPServerConfig) {
        var servers = configuredMCPServers
        if let index = servers.firstIndex(where: { $0.id == server.id }) {
            servers[index] = server
        } else {
            servers.append(server)
        }
        updateConfiguredMCPServers(servers)
    }

    func deleteMCPServer(id: UUID) {
        updateConfiguredMCPServers(configuredMCPServers.filter { $0.id != id })
    }
}
