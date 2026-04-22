import Foundation
import LLMChatKit

// MARK: - MCP Transport Type

/// Identifies the transport protocol for an MCP server connection.
enum MCPTransportType: String, Codable, CaseIterable {
    case http
    case stdio

    var displayName: String {
        switch self {
        case .http: "HTTP"
        case .stdio: "stdio (macOS)"
        }
    }
}

// MARK: - MCP Server Config

/// Per-conversation configuration for a single MCP server.
///
/// Stored as JSON in `ConversationRecord.mcpServersJSON` so that each
/// conversation can have its own set of MCP tools without affecting others.
struct MCPServerConfig: Codable, Identifiable, Equatable {
    /// Stable identifier for list management.
    var id: UUID
    /// User-facing label for this server.
    var label: String
    /// How to connect.
    var transportType: MCPTransportType
    /// HTTP endpoint URL (used when `transportType == .http`).
    var url: String
    /// Executable path (used when `transportType == .stdio`).
    var command: String
    /// Command-line arguments for stdio servers.
    var args: [String]

    init(
        id: UUID = UUID(),
        label: String = "",
        transportType: MCPTransportType = .http,
        url: String = "",
        command: String = "",
        args: [String] = []
    ) {
        self.id = id
        self.label = label
        self.transportType = transportType
        self.url = url
        self.command = command
        self.args = args
    }

    // MARK: - Conversion

    /// Build an `MCPClient` from this config, or `nil` if the config is invalid.
    func makeClient(sessionConfiguration: URLSessionConfiguration? = nil) -> LLMChatKit.MCPClient? {
        switch transportType {
        case .http:
            guard let parsedURL = URL(string: url), !url.isEmpty else { return nil }
            return LLMChatKit.MCPClient(
                transport: .http(url: parsedURL),
                sessionConfiguration: sessionConfiguration
            )
        case .stdio:
            #if os(macOS)
                guard !command.isEmpty else { return nil }
                return LLMChatKit.MCPClient(
                    transport: .stdio(command: command, arguments: args),
                    sessionConfiguration: sessionConfiguration
                )
            #else
                return nil
            #endif
        }
    }
}
