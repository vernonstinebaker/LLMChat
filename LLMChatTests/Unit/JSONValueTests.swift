@testable import LLMChatKit
import XCTest

// MARK: - JSONValue Tests

final class JSONValueTests: XCTestCase {
    // MARK: - Decoding

    func testDecodesNull() throws {
        let v = try JSONDecoder().decode(JSONValue.self, from: XCTUnwrap("null".data(using: .utf8)))
        XCTAssertEqual(v, .null)
    }

    func testDecodesBool() throws {
        let t = try JSONDecoder().decode(JSONValue.self, from: XCTUnwrap("true".data(using: .utf8)))
        let f = try JSONDecoder().decode(JSONValue.self, from: XCTUnwrap("false".data(using: .utf8)))
        XCTAssertEqual(t, .bool(true))
        XCTAssertEqual(f, .bool(false))
    }

    func testDecodesInt() throws {
        let v = try JSONDecoder().decode(JSONValue.self, from: XCTUnwrap("42".data(using: .utf8)))
        XCTAssertEqual(v, .int(42))
    }

    func testDecodesDouble() throws {
        let v = try JSONDecoder().decode(JSONValue.self, from: XCTUnwrap("3.14".data(using: .utf8)))
        XCTAssertEqual(v, .double(3.14))
    }

    func testDecodesString() throws {
        let v = try JSONDecoder().decode(JSONValue.self, from: XCTUnwrap(#""hello""#.data(using: .utf8)))
        XCTAssertEqual(v, .string("hello"))
    }

    func testDecodesArray() throws {
        let v = try JSONDecoder().decode(JSONValue.self, from: XCTUnwrap(#"[1,"a",true]"#.data(using: .utf8)))
        XCTAssertEqual(v, .array([.int(1), .string("a"), .bool(true)]))
    }

    func testDecodesObject() throws {
        let json = #"{"type":"object","required":true}"#
        let v = try JSONDecoder().decode(JSONValue.self, from: XCTUnwrap(json.data(using: .utf8)))
        XCTAssertEqual(v, .object(["type": .string("object"), "required": .bool(true)]))
    }

    func testDecodesNestedObject() throws {
        let json = #"{"properties":{"name":{"type":"string"}}}"#
        let v = try JSONDecoder().decode(JSONValue.self, from: XCTUnwrap(json.data(using: .utf8)))
        XCTAssertEqual(v, .object([
            "properties": .object([
                "name": .object(["type": .string("string")])
            ])
        ]))
    }

    // MARK: - Encoding round-trip

    func testEncodesNull() throws {
        let data = try JSONEncoder().encode(JSONValue.null)
        XCTAssertEqual(String(data: data, encoding: .utf8), "null")
    }

    func testEncodesBool() throws {
        let data = try JSONEncoder().encode(JSONValue.bool(true))
        XCTAssertEqual(String(data: data, encoding: .utf8), "true")
    }

    func testEncodesInt() throws {
        let data = try JSONEncoder().encode(JSONValue.int(7))
        XCTAssertEqual(String(data: data, encoding: .utf8), "7")
    }

    func testEncodesString() throws {
        let data = try JSONEncoder().encode(JSONValue.string("hi"))
        XCTAssertEqual(String(data: data, encoding: .utf8), #""hi""#)
    }

    func testRoundTripsComplexObject() throws {
        let original = JSONValue.object([
            "type": .string("object"),
            "properties": .object([
                "location": .object([
                    "type": .string("string"),
                    "description": .string("The city")
                ])
            ]),
            "required": .array([.string("location")])
        ])
        let data = try JSONEncoder().encode(original)
        let decoded = try JSONDecoder().decode(JSONValue.self, from: data)
        XCTAssertEqual(original, decoded)
    }

    // MARK: - Literal conformances

    func testLiterals() {
        let n: JSONValue = nil
        let b: JSONValue = true
        let i: JSONValue = 5
        let d: JSONValue = 2.5
        let s: JSONValue = "hello"
        let a: JSONValue = [1, "a"]
        let o: JSONValue = ["k": "v"]
        XCTAssertEqual(n, .null)
        XCTAssertEqual(b, .bool(true))
        XCTAssertEqual(i, .int(5))
        XCTAssertEqual(d, .double(2.5))
        XCTAssertEqual(s, .string("hello"))
        XCTAssertEqual(a, .array([.int(1), .string("a")]))
        XCTAssertEqual(o, .object(["k": .string("v")]))
    }

    // MARK: - Codable in a container

    func testDecodesAsValueInDictionary() throws {
        let json = #"{"name":"test","count":3,"active":true}"#
        let v = try JSONDecoder().decode([String: JSONValue].self, from: XCTUnwrap(json.data(using: .utf8)))
        XCTAssertEqual(v["name"], .string("test"))
        XCTAssertEqual(v["count"], .int(3))
        XCTAssertEqual(v["active"], .bool(true))
    }
}
