@testable import LLMChat
import LLMChatKit
import XCTest

// MARK: - Image Attachment Model Tests

final class ImageAttachmentTests: XCTestCase {
    private func makeAttachment(mediaType: MessageAttachment.MediaType = .jpeg) -> MessageAttachment {
        MessageAttachment(data: Data("fake-image-bytes".utf8), mediaType: mediaType)
    }

    func testAttachmentMimeTypeStrings() {
        XCTAssertEqual(MessageAttachment.MediaType.jpeg.rawValue, "image/jpeg")
        XCTAssertEqual(MessageAttachment.MediaType.png.rawValue, "image/png")
        XCTAssertEqual(MessageAttachment.MediaType.gif.rawValue, "image/gif")
        XCTAssertEqual(MessageAttachment.MediaType.webp.rawValue, "image/webp")
    }

    func testAttachmentBase64Encoding() {
        let attachment = makeAttachment()
        XCTAssertEqual(attachment.base64, Data("fake-image-bytes".utf8).base64EncodedString())
        XCTAssertEqual(attachment.dataURL, "data:image/jpeg;base64,\(attachment.base64)")
    }

    func testAttachmentCodableRoundTrip() throws {
        let attachment = makeAttachment(mediaType: .png)
        let data = try JSONEncoder().encode(attachment)
        let decoded = try JSONDecoder().decode(MessageAttachment.self, from: data)
        XCTAssertEqual(decoded, attachment)
        XCTAssertEqual(decoded.mediaType, .png)
    }

    func testChatMessageHoldsAttachments() {
        let attachment = makeAttachment()
        let message = ChatMessage(role: "user", content: "What is this?", attachments: [attachment])
        XCTAssertEqual(message.attachments?.count, 1)
        XCTAssertEqual(message.attachments?.first?.mediaType, .jpeg)
    }

    func testMaxBytesGuardFlagsOversizedAttachments() {
        let oversized = MessageAttachment(data: Data(count: 5_000_000), mediaType: .png)
        XCTAssertTrue(oversized.exceedsMaxBytes)
        XCTAssertFalse(makeAttachment().exceedsMaxBytes)
    }
}

// MARK: - OpenAI Wire Encoding Tests

final class OpenAIImageEncodingTests: XCTestCase {
    private let base64 = Data("img".utf8).base64EncodedString()
    private var attachment: MessageAttachment {
        MessageAttachment(data: Data("img".utf8), mediaType: .jpeg)
    }

    func testRequestEncodesImageContentParts() throws {
        let message = ChatMessage(role: "user", content: "Describe this", attachments: [attachment])
        let request = ChatCompletionRequest(model: "gpt-4o", messages: [message])

        let data = try JSONEncoder().encode(request)
        let json = try XCTUnwrap(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        let messages = try XCTUnwrap(json["messages"] as? [[String: Any]])
        let content = try XCTUnwrap(messages[0]["content"] as? [[String: Any]])

        XCTAssertEqual(content[0]["type"] as? String, "text")
        XCTAssertEqual(content[0]["text"] as? String, "Describe this")
        let imagePart = try XCTUnwrap(content[1]["image_url"] as? [String: Any])
        XCTAssertEqual(imagePart["url"] as? String, "data:image/jpeg;base64,\(base64)")
    }

    func testPlainTextMessageStaysAString() throws {
        let message = ChatMessage(role: "user", content: "plain")
        let request = ChatCompletionRequest(model: "gpt-4o", messages: [message])

        let data = try JSONEncoder().encode(request)
        let json = try XCTUnwrap(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        let messages = try XCTUnwrap(json["messages"] as? [[String: Any]])
        XCTAssertNotNil(messages[0]["content"] as? String)
    }
}

// MARK: - Anthropic Wire Encoding Tests

final class AnthropicImageEncodingTests: XCTestCase {
    func testRequestEncodesImageSourceBlocks() async throws {
        let attachment = MessageAttachment(data: Data("img".utf8), mediaType: .jpeg)
        let message = ChatMessage(role: "user", content: "Describe this", attachments: [attachment])
        let request = ChatCompletionRequest(model: "claude-sonnet-4-5", messages: [message])

        let capture = MockURLProtocol.RequestCapture()
        let response = MockURLProtocol.makeResponse(
            urlString: "https://api.anthropic.com/v1/messages",
            status: 200
        )
        MockURLProtocol.requestHandler = { req in
            capture.request = req
            return (response, "event: message_stop\ndata: {\"type\":\"message_stop\"}\n\n".data(using: .utf8))
        }

        let provider = AnthropicProvider(
            apiKey: "test-key",
            sessionConfiguration: MockURLProtocol.makeSessionConfig()
        )
        _ = try? await collectChunks(from: provider, request: request)

        let body = try XCTUnwrap(capture.request?.httpBody)
        let json = try XCTUnwrap(try JSONSerialization.jsonObject(with: body) as? [String: Any])
        let messages = try XCTUnwrap(json["messages"] as? [[String: Any]])
        let content = try XCTUnwrap(messages[0]["content"] as? [[String: Any]])

        let imageBlock = try XCTUnwrap(content[0]["source"] as? [String: Any])
        XCTAssertEqual(imageBlock["type"] as? String, "base64")
        XCTAssertEqual(imageBlock["media_type"] as? String, "image/jpeg")
        XCTAssertEqual(imageBlock["data"] as? String, Data("img".utf8).base64EncodedString())
        XCTAssertEqual(content[1]["type"] as? String, "text")
        XCTAssertEqual(content[1]["text"] as? String, "Describe this")
    }

    private func collectChunks(
        from provider: AnthropicProvider,
        request: ChatCompletionRequest
    ) async throws -> [ChatStreamChunk] {
        var chunks: [ChatStreamChunk] = []
        for try await chunk in provider.stream(request) {
            chunks.append(chunk)
        }
        return chunks
    }
}

// MARK: - Gemini Wire Encoding Tests

final class GeminiImageEncodingTests: XCTestCase {
    func testRequestEncodesInlineDataParts() async throws {
        let attachment = MessageAttachment(data: Data("img".utf8), mediaType: .jpeg)
        let message = ChatMessage(role: "user", content: "Describe this", attachments: [attachment])
        let request = ChatCompletionRequest(model: "gemini-2.5-flash", messages: [message])

        let capture = MockURLProtocol.RequestCapture()
        let response = MockURLProtocol.makeResponse(
            urlString: "https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-flash:streamGenerateContent",
            status: 200
        )
        MockURLProtocol.requestHandler = { req in
            capture.request = req
            return (response, "data: {\"candidates\":[]}".data(using: .utf8))
        }

        let provider = GeminiProvider(
            apiKey: "test-key",
            sessionConfiguration: MockURLProtocol.makeSessionConfig()
        )
        _ = try? await collectChunks(from: provider, request: request)

        let body = try XCTUnwrap(capture.request?.httpBody)
        let json = try XCTUnwrap(try JSONSerialization.jsonObject(with: body) as? [String: Any])
        let contents = try XCTUnwrap(json["contents"] as? [[String: Any]])
        let parts = try XCTUnwrap(contents[0]["parts"] as? [[String: Any]])

        let inline = try XCTUnwrap(parts[0]["inline_data"] as? [String: Any])
        XCTAssertEqual(inline["mime_type"] as? String, "image/jpeg")
        XCTAssertEqual(inline["data"] as? String, Data("img".utf8).base64EncodedString())
        XCTAssertEqual(parts[1]["text"] as? String, "Describe this")
    }

    private func collectChunks(
        from provider: GeminiProvider,
        request: ChatCompletionRequest
    ) async throws -> [ChatStreamChunk] {
        var chunks: [ChatStreamChunk] = []
        for try await chunk in provider.stream(request) {
            chunks.append(chunk)
        }
        return chunks
    }
}

// MARK: - Text File Inliner Tests

final class TextFileInlinerTests: XCTestCase {
    func testInlineAppendsFencedBlockWithFilename() {
        let result = TextFileInliner.inline(
            filename: "main.swift",
            content: "print(42)",
            into: "What does this do?"
        )
        XCTAssertTrue(result.hasPrefix("What does this do?\n\n```swift\nprint(42)\n```"))
    }

    func testInlineTruncatesLongContent() {
        let result = TextFileInliner.inline(
            filename: "big.txt",
            content: String(repeating: "x", count: 500),
            into: "check",
            maxContentCharacters: 100
        )
        XCTAssertTrue(result.contains("… [truncated"))
        XCTAssertLessThan(result.count, 300)
    }

    func testLanguageHintFromKnownExtension() {
        XCTAssertEqual(TextFileInliner.languageHint(for: "script.py"), "python")
        XCTAssertEqual(TextFileInliner.languageHint(for: "noextension"), "")
    }

    func testInlineIntoEmptyDraft() {
        let result = TextFileInliner.inline(filename: "notes.md", content: "hello", into: "")
        XCTAssertTrue(result.hasPrefix("Attached `notes.md`:\n\n```markdown\nhello\n```"))
    }
}
