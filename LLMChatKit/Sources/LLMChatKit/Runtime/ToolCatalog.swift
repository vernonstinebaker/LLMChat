import Foundation

public protocol ToolCatalog: Sendable {
    func listTools() async throws -> [ToolDefinition]
}
