import Foundation

public struct MCPToolExecutor: ToolExecutor {
    public let clients: [MCPClient]

    public init(clients: [MCPClient]) {
        self.clients = clients
    }

    public func executeToolCall(_ toolCall: ToolCall) async throws -> String {
        for client in clients {
            let tools = try await client.listTools()
            if tools.contains(where: { $0.name == toolCall.name }) {
                return try await client.callTool(
                    name: toolCall.name,
                    argumentsJSON: toolCall.argumentsJSON
                )
            }
        }

        return #"{"error":"Tool not found: \#(toolCall.name)"}"#
    }
}
