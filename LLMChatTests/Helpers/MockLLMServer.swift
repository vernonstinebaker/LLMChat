import Foundation
import LLMChatKit
import Network

// MARK: - Atomic Bool (thread-safe flag)

final class AtomicBool: @unchecked Sendable {
    private let lock = NSLock()
    private var _value: Bool

    init(_ value: Bool) {
        _value = value
    }

    var value: Bool {
        get { lock.withLock { _value } }
        set { lock.withLock { _value = newValue } }
    }
}

// MARK: - Mock LLM Server

/// Lightweight HTTP server backed by `NWListener` for integration testing.
///
/// Serves SSE streaming and JSON responses that match the OpenAI
/// `/chat/completions` wire format.
///
/// **Safety**: must never bind to port 5801 (production).
/// Always call `start(onPort: 0)` to get a random port.
actor MockLLMServer {
    // MARK: - Public

    private(set) var port: UInt16 = 0

    struct HTTPRequest {
        let method: String
        let path: String
        let headers: [String: String]
        let body: Data?
    }

    struct HTTPResponse {
        let status: Int
        let body: String
        let contentType: String
        let isSSE: Bool

        init(status: Int = 200, body: String = "", contentType: String = "application/json", isSSE: Bool = false) {
            self.status = status
            self.body = body
            self.contentType = contentType
            self.isSSE = isSSE
        }

        var httpData: Data {
            let statusText = HTTPURLResponse.localizedString(forStatusCode: status)
            var header = "HTTP/1.1 \(status) \(statusText)\r\n"
            header += "Content-Type: \(contentType)\r\n"
            header += "Content-Length: \(body.utf8.count)\r\n"
            header += "Connection: close\r\n"
            header += "Access-Control-Allow-Origin: *\r\n"
            if isSSE {
                header += "Cache-Control: no-cache\r\n"
            }
            header += "\r\n"
            var data = header.data(using: .utf8)! // swiftlint:disable:this force_unwrapping
            data.append(body.data(using: .utf8)!) // swiftlint:disable:this force_unwrapping
            return data
        }
    }

    // MARK: - Private State

    private var listener: NWListener?
    private var isRunning = false
    private var handlers: [String: @Sendable (HTTPRequest) async -> HTTPResponse] = [:]
    private var connections: [NWConnection] = []
    private var chatStreamEvents = TestFixtures.chatCompletionStreamEvents
    private var chatStreamEventBatches: [[String]] = []
    private var chatStreamResponseDelayMilliseconds: UInt64?

    // MARK: - Lifecycle

    func start(onPort requestedPort: UInt16 = 0) async throws -> UInt16 {
        precondition(requestedPort != 5801, "Test server must not bind to production port 5801")

        let params = NWParameters.tcp
        let portValue: NWEndpoint.Port = requestedPort == 0 ? .any : NWEndpoint.Port(rawValue: requestedPort)!
        let listener = try NWListener(using: params, on: portValue)
        self.listener = listener

        return try await withCheckedThrowingContinuation { continuation in
            let resumed = AtomicBool(false)

            listener.stateUpdateHandler = { [weak self] state in
                switch state {
                case .ready:
                    if !resumed.value, let rawPort = listener.port?.rawValue {
                        resumed.value = true
                        Task { [weak self] in
                            await self?.setPort(rawPort)
                            continuation.resume(returning: rawPort)
                        }
                    }
                case let .failed(error):
                    if !resumed.value {
                        resumed.value = true
                        continuation.resume(throwing: error)
                    }
                default:
                    break
                }
            }

            listener.newConnectionHandler = { [weak self] connection in
                Task { [weak self] in
                    await self?.handleConnection(connection)
                }
            }

            listener.start(queue: .global())
        }
    }

    private func setPort(_ p: UInt16) {
        port = p
        isRunning = true
    }

    func stop() {
        isRunning = false
        listener?.cancel()
        for conn in connections {
            conn.cancel()
        }
        connections.removeAll()
        handlers.removeAll()
        chatStreamEvents = TestFixtures.chatCompletionStreamEvents
        chatStreamEventBatches = []
        chatStreamResponseDelayMilliseconds = nil
    }

    // MARK: - Route Registration

    func setChatStreamEvents(_ events: [String]) {
        chatStreamEvents = events
        chatStreamEventBatches = []
    }

    func setChatStreamEventBatches(_ batches: [[String]]) {
        chatStreamEventBatches = batches
    }

    func setChatStreamResponseDelay(milliseconds: UInt64?) {
        chatStreamResponseDelayMilliseconds = milliseconds
    }

    func registerRoutes() {
        // Models
        on("GET", "/models") { _ in
            HTTPResponse(body: TestFixtures.modelsResponseJSON)
        }
        on("GET", "/v1/models") { _ in
            HTTPResponse(body: TestFixtures.modelsResponseJSON)
        }

        // Chat completions
        on("POST", "/chat/completions") { [weak self] request in
            guard let self else {
                return HTTPResponse(status: 503, body: TestFixtures.errorResponseJSON)
            }
            if requestWantsStream(request.body) {
                await applyChatStreamResponseDelay()
                let events = await nextChatStreamEvents()
                return HTTPResponse(
                    status: 200,
                    body: events.joined(),
                    contentType: "text/event-stream",
                    isSSE: true
                )
            }
            return HTTPResponse(status: 400, body: TestFixtures.errorResponseJSON)
        }
        on("POST", "/v1/chat/completions") { [weak self] request in
            guard let self else {
                return HTTPResponse(status: 503, body: TestFixtures.errorResponseJSON)
            }
            if requestWantsStream(request.body) {
                await applyChatStreamResponseDelay()
                let events = await nextChatStreamEvents()
                return HTTPResponse(
                    status: 200,
                    body: events.joined(),
                    contentType: "text/event-stream",
                    isSSE: true
                )
            }
            return HTTPResponse(status: 400, body: TestFixtures.errorResponseJSON)
        }

        // Minimal MCP JSON-RPC endpoint for integration/UI tests.
        on("POST", "/mcp") { request in
            guard
                let body = request.body,
                let payload = try? JSONSerialization.jsonObject(with: body) as? [String: Any],
                let method = payload["method"] as? String,
                let id = payload["id"] as? Int else
            {
                return HTTPResponse(status: 400, body: TestFixtures.errorResponseJSON)
            }

            let resultBody: String
            switch method {
            case "initialize":
                resultBody = #"{"protocolVersion":"2024-11-05","capabilities":{}}"#
            case "tools/list":
                resultBody = #"{"tools":[{"name":"get_weather","description":"A tool","inputSchema":{}}]}"#
            case "tools/call":
                resultBody = #"{"content":[{"type":"text","text":"Sunny"}]}"#
            default:
                return HTTPResponse(
                    body: "{\"jsonrpc\":\"2.0\",\"id\":\(id),\"error\":{\"code\":-32601,\"message\":\"Method not found\"}}"
                )
            }

            let responseBody = "{\"jsonrpc\":\"2.0\",\"id\":\(id),\"result\":\(resultBody)}"
            return HTTPResponse(body: responseBody)
        }
    }

    // MARK: - Route Helpers

    private func on(
        _ method: String,
        _ path: String,
        handler: @escaping @Sendable (HTTPRequest) async -> HTTPResponse
    ) {
        handlers["\(method) \(path)"] = handler
    }

    private func nextChatStreamEvents() -> [String] {
        guard !chatStreamEventBatches.isEmpty else {
            return chatStreamEvents
        }

        return chatStreamEventBatches.removeFirst()
    }

    private func applyChatStreamResponseDelay() async {
        guard let delay = chatStreamResponseDelayMilliseconds, delay > 0 else { return }
        try? await Task.sleep(nanoseconds: delay * 1_000_000)
    }

    private nonisolated func requestWantsStream(_ body: Data?) -> Bool {
        guard
            let body,
            let object = try? JSONSerialization.jsonObject(with: body) as? [String: Any] else { return false }
        return object["stream"] as? Bool == true
    }

    // MARK: - Connection Handling

    private func handleConnection(_ connection: NWConnection) {
        connections.append(connection)
        connection.start(queue: .global())
        receiveRequest(on: connection, accumulated: Data())
    }

    private func receiveRequest(on connection: NWConnection, accumulated: Data) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 65536) { [weak self] data, _, isComplete, _ in
            guard let self else { connection.cancel()
                return
            }

            var combined = accumulated
            if let data {
                combined.append(data)
            }

            if combined.isEmpty, isComplete {
                connection.cancel()
                return
            }

            guard Self.requestIsComplete(combined) else {
                Task { [weak self] in
                    await self?.receiveRequest(on: connection, accumulated: combined)
                }
                return
            }

            Task { [weak self] in
                guard let self else { return }
                let response = await processRequest(combined)
                connection.send(content: response.httpData, completion: .contentProcessed { _ in
                    connection.cancel()
                    Task { [weak self] in await self?.removeConnection(connection) }
                })
            }
        }
    }

    private nonisolated static func requestIsComplete(_ data: Data) -> Bool {
        guard let sepRange = data.range(of: Data("\r\n\r\n".utf8)) else { return false }
        let headersText = String(data: data[..<sepRange.lowerBound], encoding: .utf8) ?? ""
        var contentLength = 0
        for line in headersText.components(separatedBy: "\r\n") {
            let parts = line.split(separator: ":", maxSplits: 1, omittingEmptySubsequences: false)
            guard parts.count == 2 else { continue }
            if parts[0].trimmingCharacters(in: .whitespaces).lowercased() == "content-length" {
                contentLength = Int(parts[1].trimmingCharacters(in: .whitespaces)) ?? 0
                break
            }
        }
        return data.distance(from: sepRange.upperBound, to: data.endIndex) >= contentLength
    }

    private func removeConnection(_ connection: NWConnection) {
        connections.removeAll { $0 === connection }
    }

    private func processRequest(_ data: Data) async -> HTTPResponse {
        guard let text = String(data: data, encoding: .utf8) else {
            return HTTPResponse(status: 400, body: "Bad request")
        }

        let lines = text.components(separatedBy: "\r\n")
        guard let requestLine = lines.first else {
            return HTTPResponse(status: 400, body: "Bad request")
        }

        let parts = requestLine.components(separatedBy: " ")
        guard parts.count >= 2 else { return HTTPResponse(status: 400, body: "Bad request") }

        let method = parts[0]
        var path = parts[1]
        if let q = path.firstIndex(of: "?") {
            path = String(path[path.startIndex ..< q])
        }

        // Parse headers
        var headers: [String: String] = [:]
        for line in lines.dropFirst() {
            if line.isEmpty {
                break
            }
            if let colon = line.firstIndex(of: ":") {
                let key = String(line[line.startIndex ..< colon]).trimmingCharacters(in: .whitespaces)
                let val = String(line[line.index(after: colon)...]).trimmingCharacters(in: .whitespaces)
                headers[key.lowercased()] = val
            }
        }

        // Extract body
        let body: Data?
        if let bodyStart = text.range(of: "\r\n\r\n") {
            let bodyText = String(text[bodyStart.upperBound...])
            body = bodyText.isEmpty ? nil : bodyText.data(using: .utf8)
        } else {
            body = nil
        }

        // Normalise /v1 prefix
        var normalised = path
        for prefix in ["/v1/api", "/v1beta", "/v1", "/api"] where normalised.hasPrefix(prefix) {
            let remainder = String(normalised.dropFirst(prefix.count))
            if remainder.isEmpty || remainder.hasPrefix("/") {
                normalised = remainder.isEmpty ? "/" : remainder
                break
            }
        }

        let key = "\(method) \(normalised)"
        if let handler = handlers[key] {
            return await handler(HTTPRequest(method: method, path: normalised, headers: headers, body: body))
        }

        return HTTPResponse(status: 404, body: TestFixtures.notFoundJSON)
    }
}
