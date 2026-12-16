import Foundation

// MARK: - Provider Errors

public enum ProviderError: LocalizedError, Sendable {
    case invalidURL
    case noConnection
    /// The server accepted the connection but did not respond in time. This is
    /// a latency problem (queueing, model load, or prefill), not reachability.
    case timedOut
    case httpError(statusCode: Int, message: String)
    case encodingError(Error)
    case networkError(Error)
    case mcpError(String)

    public var errorDescription: String? {
        switch self {
        case .invalidURL: "Invalid server URL"
        case .noConnection: "Cannot connect to server"
        case .timedOut: "The server timed out before responding — the model may still be loading or prefilling"
        case let .httpError(code, msg): "HTTP \(code): \(msg)"
        case let .encodingError(err): "Encoding error: \(err.localizedDescription)"
        case let .networkError(err): "Network error: \(err.localizedDescription)"
        case let .mcpError(msg): "MCP error: \(msg)"
        }
    }
}

// MARK: - Provider HTTP Helpers

enum ProviderHTTP {
    static func makeSession(
        configuration: URLSessionConfiguration? = nil,
        firstByteTimeout: TimeInterval? = nil,
        totalTimeout: TimeInterval? = nil
    ) -> URLSession {
        let resolved = configuration ?? ProviderSessionConfiguration.make(
            firstByteTimeout: firstByteTimeout,
            totalTimeout: totalTimeout
        )
        return URLSession(configuration: resolved)
    }

    static func encodeJSONBody(_ body: some Encodable) throws -> Data {
        do {
            return try JSONEncoder().encode(body)
        } catch {
            throw ProviderError.encodingError(error)
        }
    }

    static func failedStream(_ error: Error) -> AsyncThrowingStream<ChatStreamChunk, Error> {
        AsyncThrowingStream { $0.finish(throwing: error) }
    }

    static func fetchJSON<Response: Decodable>(
        _ type: Response.Type,
        request: URLRequest,
        session: URLSession,
        mapError: (@Sendable (Error) -> Error)? = nil
    ) async throws -> Response {
        let (data, response): (Data, URLResponse)
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            throw mapError?(error) ?? error
        }
        guard let http = response as? HTTPURLResponse else {
            throw ProviderError.noConnection
        }
        guard (200 ... 299).contains(http.statusCode) else {
            throw ProviderError.httpError(
                statusCode: http.statusCode,
                message: String(data: data, encoding: .utf8) ?? ""
            )
        }
        return try JSONDecoder().decode(type, from: data)
    }

    static func openEventStream(
        request: URLRequest,
        session: URLSession,
        mapError: (@Sendable (Error) -> Error)? = nil,
        onBytes: @escaping @Sendable (
            URLSession.AsyncBytes,
            AsyncThrowingStream<ChatStreamChunk, Error>.Continuation
        ) async throws -> Void
    ) -> AsyncThrowingStream<ChatStreamChunk, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    let (bytes, response) = try await session.bytes(for: request)
                    guard let http = response as? HTTPURLResponse else {
                        continuation.finish(throwing: ProviderError.noConnection)
                        return
                    }
                    guard (200 ... 299).contains(http.statusCode) else {
                        let body = try await readErrorBody(from: bytes)
                        continuation.finish(throwing: ProviderError.httpError(
                            statusCode: http.statusCode,
                            message: body
                        ))
                        return
                    }
                    try await onBytes(bytes, continuation)
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: mapError?(error) ?? error)
                }
            }
            continuation.onTermination = { @Sendable _ in
                task.cancel()
            }
        }
    }

    private static func readErrorBody(from bytes: URLSession.AsyncBytes) async throws -> String {
        var data = Data()
        for try await byte in bytes {
            data.append(byte)
        }
        return String(data: data, encoding: .utf8) ?? ""
    }
}

// MARK: - JSONValue Object Helper

extension JSONValue {
    static func decodeObject(from jsonString: String) -> [String: JSONValue] {
        guard
            let data = jsonString.data(using: .utf8),
            let decoded = try? JSONDecoder().decode(JSONValue.self, from: data),
            case let .object(obj) = decoded else { return [:] }
        return obj
    }
}
