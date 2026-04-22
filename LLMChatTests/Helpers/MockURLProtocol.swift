import Foundation
import LLMChatKit

// MARK: - Mock URL Protocol (for unit tests — no real network)

final class MockURLProtocol: URLProtocol, @unchecked Sendable {
    typealias Handler = (URLRequest) -> (Int, Data?)

    nonisolated(unsafe) static var handler: Handler?
    nonisolated(unsafe) static var requestLog: [URLRequest] = []

    static func reset() {
        handler = nil
        requestLog = []
    }

    override class func canInit(with request: URLRequest) -> Bool { true }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        Self.requestLog.append(request)

        guard let handler = Self.handler else {
            let err = NSError(
                domain: "MockURLProtocol",
                code: -1,
                userInfo: [NSLocalizedDescriptionKey: "No handler configured"]
            )
            client?.urlProtocol(self, didFailWithError: err)
            return
        }

        let (statusCode, data) = handler(request)
        let response = HTTPURLResponse(
            url: request.url!, // swiftlint:disable:this force_unwrapping
            statusCode: statusCode,
            httpVersion: "HTTP/1.1",
            headerFields: ["Content-Type": "application/json"]
        )! // swiftlint:disable:this force_unwrapping

        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        if let data { client?.urlProtocol(self, didLoad: data) }
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}

// MARK: - URL Session Configuration

extension URLSessionConfiguration {
    static var mock: URLSessionConfiguration {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [MockURLProtocol.self]
        return config
    }
}

// MARK: - Mock Provider (wraps MockURLProtocol)

/// A `ChatProvider` that routes through `MockURLProtocol` — no real network.
///
/// Use for unit tests only.  For integration tests use `MockLLMServer` directly.
func makeMockProvider(
    url: String = "http://127.0.0.1:19999",
    token: String? = nil
) -> OpenAICompatibleProvider {
    assert(!url.contains(":5801"), "Tests must not target production server on port 5801")
    let baseURL = URL(string: url)! // swiftlint:disable:this force_unwrapping
    return OpenAICompatibleProvider(
        baseURL: baseURL,
        authToken: token,
        sessionConfiguration: .mock
    )
}
