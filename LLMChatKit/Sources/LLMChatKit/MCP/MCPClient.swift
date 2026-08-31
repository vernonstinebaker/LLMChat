import Foundation

// MARK: - MCP Client

/// An actor that communicates with a single MCP server over HTTP or stdio.
///
/// Initialisation is lazy: `ensureInitialized()` sends the `initialize` +
/// `tools/list` handshake on first use and caches the results.
public actor MCPClient {
    // MARK: - Public API

    public let transport: MCPTransportConfig

    // MARK: - Private State

    private var isInitialized = false
    private var cachedTools: [ToolDefinition] = []
    private var nextRequestID = 1

    private let session: URLSession

    #if os(macOS)
        private var stdioProcess: Process?
        private var stdioInput: Pipe?
        private var stdioOutput: Pipe?
        private var stdioBuffer = Data()
    #endif

    // MARK: - Init

    public init(
        transport: MCPTransportConfig,
        sessionConfiguration: URLSessionConfiguration? = nil
    ) {
        self.transport = transport
        let config = sessionConfiguration ?? {
            let c = URLSessionConfiguration.default
            c.timeoutIntervalForRequest = 30
            c.timeoutIntervalForResource = 60
            return c
        }()
        session = URLSession(configuration: config)
    }

    // MARK: - Public Methods

    /// Ensure the MCP handshake has been completed.
    ///
    /// Safe to call multiple times — subsequent calls are no-ops.
    public func ensureInitialized() async throws {
        guard !isInitialized else { return }

        // 1. Send initialize
        let initParams: JSONValue = .object([
            "protocolVersion": "2024-11-05",
            "capabilities": .object([:]),
            "clientInfo": .object([
                "name": "LLMChat",
                "version": "0.1"
            ])
        ])
        _ = try await sendRPC(method: "initialize", params: initParams)

        // 2. For stdio: send initialized notification (fire-and-forget)
        #if os(macOS)
            if case .stdio = transport {
                try sendStdioNotification(method: "notifications/initialized")
            }
        #endif

        // 3. Fetch every page of the tool list. MCP servers may paginate this
        // response, and descriptions are optional in practice even though the
        // SDK's ToolDefinition always exposes one.
        cachedTools = try await fetchAllTools()
        isInitialized = true
    }

    /// Returns the list of tools advertised by this server.
    public func listTools() async throws -> [ToolDefinition] {
        try await ensureInitialized()
        return cachedTools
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

    // MARK: - Private: JSON-RPC

    private func sendRPC(method: String, params: JSONValue) async throws -> JSONValue {
        let id = nextRequestID
        nextRequestID += 1

        switch transport {
        case let .http(url):
            return try await sendHTTPRPC(url: url, method: method, params: params, id: id)
        #if os(macOS)
            case let .stdio(command, arguments, environment):
                if stdioProcess == nil {
                    try startStdioProcess(command: command, arguments: arguments, environment: environment)
                }
                return try sendStdioRPC(method: method, params: params, id: id)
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

    // MARK: - Stdio Transport (macOS only)

    #if os(macOS)
        private func startStdioProcess(
            command: String,
            arguments: [String],
            environment: [String: String]?
        ) throws {
            let proc = Process()
            proc.executableURL = URL(fileURLWithPath: command)
            proc.arguments = arguments
            if let environment, !environment.isEmpty {
                proc.environment = ProcessInfo.processInfo.environment.merging(environment) { _, new in new }
            }

            let stdin = Pipe()
            let stdout = Pipe()
            proc.standardInput = stdin
            proc.standardOutput = stdout
            // Discard stderr
            proc.standardError = Pipe()

            try proc.run()
            stdioProcess = proc
            stdioInput = stdin
            stdioOutput = stdout
        }

        private func sendStdioRPC(method: String, params: JSONValue, id: Int) throws -> JSONValue {
            let payload = JSONRPCRequest(id: id, method: method, params: params)
            var line = try JSONEncoder().encode(payload)
            line.append(UInt8(ascii: "\n"))
            stdioInput?.fileHandleForWriting.write(line)

            return try readStdioLine()
        }

        private func sendStdioNotification(method: String) throws {
            let notification = JSONRPCNotification(method: method)
            var line = try JSONEncoder().encode(notification)
            line.append(UInt8(ascii: "\n"))
            stdioInput?.fileHandleForWriting.write(line)
        }

        private func readStdioLine() throws -> JSONValue {
            guard let handle = stdioOutput?.fileHandleForReading else {
                throw ProviderError.mcpError("Stdio output not available")
            }

            // Read until we find a newline
            while true {
                if let newlineRange = stdioBuffer.range(of: Data([UInt8(ascii: "\n")])) {
                    let lineData = stdioBuffer[..<newlineRange.lowerBound]
                    stdioBuffer = stdioBuffer[newlineRange.upperBound...]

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
                    // Otherwise loop and read more (it was a notification)
                } else {
                    let chunk = handle.availableData
                    if chunk.isEmpty {
                        throw ProviderError.mcpError("Stdio stream ended unexpectedly")
                    }
                    stdioBuffer.append(chunk)
                }
            }
        }
    #endif

    // MARK: - Result Parsing

    private static func parseToolsPage(from result: JSONValue) -> (tools: [ToolDefinition], nextCursor: String?) {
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

    private static func parseToolResult(from result: JSONValue) -> String {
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
