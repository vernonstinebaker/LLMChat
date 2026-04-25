import Foundation

public struct MCPToolCatalog: ToolCatalog {
    public let clients: [MCPClient]

    public init(clients: [MCPClient]) {
        self.clients = clients
    }

    public func listTools() async throws -> [ToolDefinition] {
        var toolsByName: [String: ToolDefinition] = [:]
        var orderedNames: [String] = []

        for client in clients {
            let tools = try await client.listTools()
            for tool in tools where toolsByName[tool.name] == nil {
                toolsByName[tool.name] = tool
                orderedNames.append(tool.name)
            }
        }

        return orderedNames.compactMap { toolsByName[$0] }
    }
}
