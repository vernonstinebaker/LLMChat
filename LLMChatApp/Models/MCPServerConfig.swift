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

// MARK: - MCP Server Transport

/// The resolved transport for an MCP server, derived from its `transportType`
/// plus the relevant connection fields.
enum MCPServerTransport: Equatable, Sendable {
    case http(url: String)
    case stdio(command: String, args: [String], environment: [String: String])
}

// MARK: - MCP Server Config

/// Reusable configuration for a single MCP server.
///
/// Conversations store selected server identifiers, while the canonical
/// connection details live in `AppState.configuredMCPServers`.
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
    /// Environment variables passed to stdio servers.
    var environment: [String: String]

    private enum CodingKeys: String, CodingKey {
        case id
        case label
        case transportType
        case url
        case command
        case args
        case environment
    }

    init(
        id: UUID = UUID(),
        label: String = "",
        transportType: MCPTransportType = .http,
        url: String = "",
        command: String = "",
        args: [String] = [],
        environment: [String: String] = [:]
    ) {
        self.id = id
        self.label = label
        self.transportType = transportType
        self.url = url
        self.command = command
        self.args = args
        self.environment = environment
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        label = try container.decodeIfPresent(String.self, forKey: .label) ?? ""
        transportType = try container.decodeIfPresent(MCPTransportType.self, forKey: .transportType) ?? .http
        url = try container.decodeIfPresent(String.self, forKey: .url) ?? ""
        command = try container.decodeIfPresent(String.self, forKey: .command) ?? ""
        args = try container.decodeIfPresent([String].self, forKey: .args) ?? []
        environment = try container.decodeIfPresent([String: String].self, forKey: .environment) ?? [:]
    }

    // MARK: - Conversion

    /// The resolved transport for this config, built from `transportType` and
    /// the matching connection fields.
    var transport: MCPServerTransport {
        switch transportType {
        case .http: .http(url: url)
        case .stdio: .stdio(command: command, args: args, environment: environment)
        }
    }

    /// Build an `MCPClient` from this config, or `nil` if the config is invalid.
    func makeClient(sessionConfiguration: URLSessionConfiguration? = nil) -> LLMChatKit.MCPClient? {
        switch transport {
        case let .http(url):
            guard let parsedURL = URL(string: url), !url.isEmpty else { return nil }
            return LLMChatKit.MCPClient(
                transport: .http(url: parsedURL),
                sessionConfiguration: sessionConfiguration
            )
        case let .stdio(command, args, environment):
            #if os(macOS)
                guard !command.isEmpty else { return nil }
                return LLMChatKit.MCPClient(
                    transport: .stdio(
                        command: command,
                        arguments: args,
                        environment: environment.isEmpty ? nil : environment
                    ),
                    sessionConfiguration: sessionConfiguration
                )
            #else
                return nil
            #endif
        }
    }
}
