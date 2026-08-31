import Foundation

// MARK: - Mock URL Protocol

/// Intercepts all `URLSession` requests during testing.
///
/// Set `requestHandler` in `setUp` and reset it in `tearDownWithError`.
/// `nonisolated(unsafe)` is intentional: tests run serially and assign the
/// handler before any URLSession task fires.
final class MockURLProtocol: URLProtocol, @unchecked Sendable {
    nonisolated(unsafe) static var requestHandler: (@Sendable (URLRequest) throws -> (HTTPURLResponse, Data?))?

    override class func canInit(with request: URLRequest) -> Bool {
        true
    }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }

    override func startLoading() {
        guard let handler = MockURLProtocol.requestHandler else {
            client?.urlProtocol(self, didFailWithError: URLError(.unknown))
            return
        }
        do {
            // URLSession moves httpBody → httpBodyStream before handing off to URLProtocol.
            // Reconstruct a copy with httpBody populated so that test handlers can read it.
            var captured = request
            if captured.httpBody == nil, let stream = captured.httpBodyStream {
                stream.open()
                var bodyData = Data()
                let bufSize = 4096
                var buf = [UInt8](repeating: 0, count: bufSize)
                while stream.hasBytesAvailable {
                    let n = stream.read(&buf, maxLength: bufSize)
                    if n > 0 {
                        bodyData.append(contentsOf: buf[..<n])
                    }
                }
                stream.close()
                captured.httpBody = bodyData
            }
            let (response, data) = try handler(captured)
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            if let data {
                client?.urlProtocol(self, didLoad: data)
            }
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }

    override func stopLoading() {}

    // MARK: - Factory

    static func makeSessionConfig() -> URLSessionConfiguration {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [MockURLProtocol.self]
        return config
    }

    // MARK: - Helpers

    /// A reference-type box for capturing a `URLRequest` inside a `@Sendable` closure.
    ///
    /// Swift 6 forbids mutating a captured `var` in a `@Sendable` closure.
    /// Capture a `let RequestCapture` instead and mutate its property.
    final class RequestCapture: @unchecked Sendable {
        var request: URLRequest?
    }

    /// Build a minimal `HTTPURLResponse` for a given status code and URL string.
    static func makeResponse(
        urlString: String,
        status: Int
    ) -> HTTPURLResponse {
        let url = URL(string: urlString)! // swiftlint:disable:this force_unwrapping
        return HTTPURLResponse( // swiftlint:disable:this explicit_init
            url: url,
            statusCode: status,
            httpVersion: nil,
            headerFields: nil
        )! // swiftlint:disable:this force_unwrapping
    }
}
