import Foundation

// MARK: - MCP Client

/// An actor that communicates with a single MCP server over HTTP or stdio.
///
/// Initialisation is lazy: `ensureInitialized()` sends the `initialize` +
/// `tools/list` handshake on first use and caches the results.
public actor MCPClient {
    private enum ConnectionState {
        case uninitialized
        case initialized(tools: [ToolDefinition])
    }

    // MARK: - Public API

    public let transport: MCPTransportConfig

    // MARK: - Private State

    private var connectionState = ConnectionState.uninitialized
    private var nextRequestID = 1
    private let session: URLSession

    #if os(macOS)
        private var stdioSession: StdioSession?
    #endif

    // MARK: - Init

    public init(
        transport: MCPTransportConfig,
        sessionConfiguration: URLSessionConfiguration? = nil
    ) {
        self.transport = transport
        let config = sessionConfiguration ?? {
            let config = URLSessionConfiguration.default
            config.timeoutIntervalForRequest = 30
            config.timeoutIntervalForResource = 60
            return config
        }()
        session = URLSession(configuration: config)
    }

    // MARK: - Public Methods

    /// Ensure the MCP handshake has been completed.
    ///
    /// Safe to call multiple times — subsequent calls are no-ops.
    public func ensureInitialized() async throws {
        _ = try await initializedTools()
    }

    /// Returns the list of tools advertised by this server.
    public func listTools() async throws -> [ToolDefinition] {
        try await initializedTools()
    }

    /// Invoke a tool and return its result as a plain string.
    public func callTool(name: String, argumentsJSON: String) async throws -> String {
        try await ensureInitialized()

        let args = JSONValue.parseObject(from: argumentsJSON)
        let params: JSONValue = .object([
            "name": .string(name),
            "arguments": .object(args)
        ])
        let result = try await sendRPC(method: "tools/call", params: params)
        return Self.parseToolResult(from: result)
    }

    // MARK: - Private: Initialization

    private func initializedTools() async throws -> [ToolDefinition] {
        if case let .initialized(tools) = connectionState {
            return tools
        }

        let initParams: JSONValue = .object([
            "protocolVersion": "2024-11-05",
            "capabilities": .object([:]),
            "clientInfo": .object([
                "name": "LLMChat",
                "version": "0.1"
            ])
        ])
        _ = try await sendRPC(method: "initialize", params: initParams)

        #if os(macOS)
            if case .stdio = transport, let stdioSession {
                try stdioSession.sendNotification(method: "notifications/initialized")
            }
        #endif

        let tools = try await fetchAllTools()
        connectionState = .initialized(tools: tools)
        return tools
    }

    // MARK: - Private: JSON-RPC

    private func sendRPC(method: String, params: JSONValue) async throws -> JSONValue {
        let id = nextRequestID
        nextRequestID += 1

        switch transport {
        case let .http(url):
            return try await sendHTTPRPC(url: url, method: method, params: params, id: id)
        #if os(macOS)
            case let .stdio(command, arguments, environment):
                if stdioSession == nil {
                    stdioSession = try StdioSession(
                        command: command,
                        arguments: arguments,
                        environment: environment
                    )
                }
                guard let result = try stdioSession?.sendRPC(method: method, params: params, id: id) else {
                    throw ProviderError.mcpError("Stdio session not started")
                }
                return result
        #endif
        }
    }

    private func fetchAllTools() async throws -> [ToolDefinition] {
        var allTools: [ToolDefinition] = []
        var seenNames = Set<String>()
        var cursor: String?
        var seenCursors = Set<String>()

        repeat {
            var parameters: [String: JSONValue] = [:]
            if let cursor {
                guard seenCursors.insert(cursor).inserted else {
                    throw ProviderError.mcpError("MCP tools/list returned a repeated cursor")
                }
                parameters["cursor"] = .string(cursor)
            }
            let result = try await sendRPC(method: "tools/list", params: .object(parameters))
            let page = Self.parseToolsPage(from: result)
            for tool in page.tools where seenNames.insert(tool.name).inserted {
                allTools.append(tool)
            }
            cursor = page.nextCursor
        } while cursor != nil

        return allTools
    }

    // MARK: - HTTP Transport

    private func sendHTTPRPC(url: URL, method: String, params: JSONValue, id: Int) async throws -> JSONValue {
        let payload = JSONRPCRequest(id: id, method: method, params: params)
        var urlRequest = URLRequest(url: url)
        urlRequest.httpMethod = "POST"
        urlRequest.setValue("application/json", forHTTPHeaderField: "Content-Type")
        urlRequest.setValue("application/json", forHTTPHeaderField: "Accept")
        urlRequest.httpBody = try JSONEncoder().encode(payload)

        let (data, response) = try await session.data(for: urlRequest)

        guard let http = response as? HTTPURLResponse, (200 ... 299).contains(http.statusCode) else {
            let body = String(data: data, encoding: .utf8) ?? ""
            let code = (response as? HTTPURLResponse)?.statusCode ?? 0
            throw ProviderError.mcpError("HTTP \(code): \(body)")
        }

        let rpc = try JSONDecoder().decode(JSONRPCResponse.self, from: data)
        if let error = rpc.error {
            throw ProviderError.mcpError("JSON-RPC error \(error.code): \(error.message)")
        }
        return rpc.result ?? .null
    }
}

// MARK: - Result Parsing

private extension MCPClient {
    static func parseToolsPage(from result: JSONValue) -> (tools: [ToolDefinition], nextCursor: String?) {
        guard
            case let .object(obj) = result,
            case let .array(arr) = obj["tools"] else { return ([], nil) }

        let nextCursor: String? = if case let .string(cursor) = obj["nextCursor"] {
            cursor.isEmpty ? nil : cursor
        } else {
            nil
        }

        let tools = arr.compactMap { toolValue -> ToolDefinition? in
            guard
                case let .object(t) = toolValue,
                case let .string(name) = t["name"] else { return nil }

            let description: String = if case let .string(value) = t["description"] {
                value
            } else {
                ""
            }

            var schema: [String: JSONValue] = [:]
            if case let .object(s) = t["inputSchema"] {
                schema = s
            }
            return ToolDefinition(name: name, description: description, inputSchema: schema)
        }
        return (tools, nextCursor)
    }

    static func parseToolResult(from result: JSONValue) -> String {
        guard case let .object(obj) = result else {
            return result.stringRepresentation
        }

        // MCP spec: result.content is an array of content blocks
        if case let .array(blocks) = obj["content"] {
            let texts = blocks.compactMap { block -> String? in
                guard
                    case let .object(b) = block,
                    case let .string(type) = b["type"],
                    type == "text",
                    case let .string(text) = b["text"] else { return nil }
                return text
            }
            if !texts.isEmpty {
                return texts.joined(separator: "\n")
            }
        }

        return result.stringRepresentation
    }
}

// MARK: - Stdio Transport (macOS only)

#if os(macOS)
    private struct StdioSession {
        let process: Process
        let input: Pipe
        let output: Pipe
        var buffer = Data()

        init(command: String, arguments: [String], environment: [String: String]?) throws {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: command)
            process.arguments = arguments
            if let environment, !environment.isEmpty {
                process.environment = ProcessInfo.processInfo.environment.merging(environment) { _, new in new }
            }

            let input = Pipe()
            let output = Pipe()
            process.standardInput = input
            process.standardOutput = output
            // Discard stderr
            process.standardError = Pipe()

            try process.run()
            self.process = process
            self.input = input
            self.output = output
        }

        func sendNotification(method: String) throws {
            let notification = JSONRPCNotification(method: method)
            var line = try JSONEncoder().encode(notification)
            line.append(UInt8(ascii: "\n"))
            input.fileHandleForWriting.write(line)
        }

        mutating func sendRPC(method: String, params: JSONValue, id: Int) throws -> JSONValue {
            let payload = JSONRPCRequest(id: id, method: method, params: params)
            var line = try JSONEncoder().encode(payload)
            line.append(UInt8(ascii: "\n"))
            input.fileHandleForWriting.write(line)
            return try readLine()
        }

        private mutating func readLine() throws -> JSONValue {
            while true {
                if let newlineRange = buffer.range(of: Data([UInt8(ascii: "\n")])) {
                    let lineData = buffer[..<newlineRange.lowerBound]
                    buffer = buffer[newlineRange.upperBound...]

                    // Skip server notifications (no "id" field)
                    if
                        let rpc = try? JSONDecoder().decode(JSONRPCResponse.self, from: lineData),
                        rpc.id != nil
                    {
                        if let error = rpc.error {
                            throw ProviderError.mcpError("JSON-RPC error \(error.code): \(error.message)")
                        }
                        return rpc.result ?? .null
                    }
                } else {
                    let chunk = output.fileHandleForReading.availableData
                    if chunk.isEmpty {
                        throw ProviderError.mcpError("Stdio stream ended unexpectedly")
                    }
                    buffer.append(chunk)
                }
            }
        }
    }
#endif

// MARK: - JSONValue Extension

private extension JSONValue {
    static func parseObject(from jsonString: String) -> [String: JSONValue] {
        guard
            let data = jsonString.data(using: .utf8),
            let decoded = try? JSONDecoder().decode(JSONValue.self, from: data),
            case let .object(obj) = decoded else { return [:] }
        return obj
    }

    var stringRepresentation: String {
        guard let data = try? JSONEncoder().encode(self) else { return "" }
        return String(data: data, encoding: .utf8) ?? ""
    }
}

// MARK: - JSON-RPC Wire Types

private struct JSONRPCRequest: Encodable {
    let jsonrpc = "2.0"
    let id: Int
    let method: String
    let params: JSONValue
}

private struct JSONRPCNotification: Encodable {
    let jsonrpc = "2.0"
    let method: String
}

private struct JSONRPCResponse: Decodable {
    let jsonrpc: String?
    let id: Int?
    let result: JSONValue?
    let error: JSONRPCError?
}

private struct JSONRPCError: Decodable {
    let code: Int
    let message: String
}
