import Foundation

// MARK: - MCP Transport Configuration

/// Describes how to connect to an MCP (Model Context Protocol) server.
///
/// - `http`: Streamable-HTTP transport — JSON-RPC 2.0 over POST to a single URL.
/// - `stdio`: subprocess transport — newline-delimited JSON-RPC over stdin/stdout.
///            Only available on macOS; the iOS sandbox forbids `Foundation.Process`.
public enum MCPTransportConfig: Sendable, Equatable {
    /// HTTP transport.  All JSON-RPC messages are sent as POST requests to `url`.
    case http(url: URL)
    #if os(macOS)
        /// Subprocess transport.  Launches `command` with `arguments` and communicates
        /// over stdin/stdout using newline-delimited JSON-RPC.
        case stdio(command: String, arguments: [String], environment: [String: String]?)
    #endif
}
