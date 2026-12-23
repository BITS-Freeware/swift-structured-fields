import XCTest
import Foundation
@testable import StructuredFields

// MARK: - Test models

/// RFC 9218 Priority: a Dictionary (no `value` property).
private struct Priority: Codable, Equatable {
    var u: Int?
    var i: Bool?
}

/// RFC 9211 Cache-Status: an Item (has a `value` property).
private struct CacheStatus: Codable, Equatable {
    var value: StructuredFieldToken
    var hit: Bool?
    var detail: StructuredFieldToken?
    var ttl: Int?
    var fwd: StructuredFieldToken?
}

/// RFC 9209 Proxy-Status: an Item (has a `value` property).
private struct ProxyStatus: Codable, Equatable {
    var value: StructuredFieldToken
    var error: StructuredFieldToken?
    var nextHop: StructuredFieldToken?
}

// MARK: - Helpers

private func encodeNode<T: Encodable>(_ value: T) throws -> StructuredFieldEncoder.Node {
    try StructuredFieldEncoder().encode(value)
}

private func wire<T: Encodable>(_ value: T) throws -> String {
    try encodeNode(value).serialize()
}

private func tok(_ s: String) -> StructuredFieldToken { StructuredFieldToken(unchecked: s) }

// MARK: - Per-type coverage
//
// Bare scalars (Int, Decimal, String, Bool, Data, Date, Token, DisplayString)
// are decoded as the `value` of an Item, which is their real use case. A bare
// scalar is not a valid top-level single value in RFC 9651.

private struct VInt: Codable, Equatable { var value: Int }
private struct VDecimal: Codable, Equatable { var value: Decimal }
private struct VString: Codable, Equatable { var value: String }
private struct VBool: Codable, Equatable { var value: Bool }
private struct VData: Codable, Equatable { var value: Data }
private struct VDate: Codable, Equatable { var value: Date }
private struct VToken: Codable, Equatable { var value: StructuredFieldToken }
private struct VDisplay: Codable, Equatable { var value: DisplayString }

final class CodableTypeTests: XCTestCase {

    // Int -> integer
    func testIntRoundTrip() throws {
        let item = try StructuredFieldParser().parseItem("42")
        let v = try VInt(from: StructuredFieldDecoder(item: item))
        XCTAssertEqual(v, VInt(value: 42))
        XCTAssertEqual(try wire(VInt(value: 42)), "42")
    }

    // Decimal -> decimal
    func testDecimalRoundTrip() throws {
        let item = try StructuredFieldParser().parseItem("123.456")
        let v = try VDecimal(from: StructuredFieldDecoder(item: item))
        XCTAssertEqual(v, VDecimal(value: Decimal(string: "123.456", locale: Locale(identifier: "en_US_POSIX"))!))
        XCTAssertEqual(try wire(VDecimal(value: Decimal(string: "123.456", locale: Locale(identifier: "en_US_POSIX"))!)), "123.456")
    }

    // String -> quoted string
    func testStringRoundTrip() throws {
        let item = try StructuredFieldParser().parseItem("\"hello world\"")
        let v = try VString(from: StructuredFieldDecoder(item: item))
        XCTAssertEqual(v, VString(value: "hello world"))
        XCTAssertEqual(try wire(VString(value: "hello world")), "\"hello world\"")
    }

    // Bool -> boolean
    func testBoolRoundTrip() throws {
        let item = try StructuredFieldParser().parseItem("?1")
        let v = try VBool(from: StructuredFieldDecoder(item: item))
        XCTAssertEqual(v, VBool(value: true))
        XCTAssertEqual(try wire(VBool(value: true)), "?1")
        XCTAssertEqual(try wire(VBool(value: false)), "?0")
    }

    // Data -> byte sequence
    func testDataRoundTrip() throws {
        let data = Data([0x01, 0x02, 0x03])
        let item = try StructuredFieldParser().parseItem(":" + data.base64EncodedString() + ":")
        let v = try VData(from: StructuredFieldDecoder(item: item))
        XCTAssertEqual(v, VData(value: data))
        XCTAssertEqual(try wire(VData(value: data)), ":" + data.base64EncodedString() + ":")
    }

    // Date -> date (seconds since epoch)
    func testDateRoundTrip() throws {
        let date = Date(timeIntervalSince1970: 1_700_000_000)
        let item = try StructuredFieldParser().parseItem("@1700000000")
        let v = try VDate(from: StructuredFieldDecoder(item: item))
        XCTAssertEqual(v, VDate(value: date))
        XCTAssertEqual(try wire(VDate(value: date)), "@1700000000")
    }

    // Token -> token
    func testTokenRoundTrip() throws {
        let item = try StructuredFieldParser().parseItem("my-token")
        let v = try VToken(from: StructuredFieldDecoder(item: item))
        XCTAssertEqual(v, VToken(value: tok("my-token")))
        XCTAssertEqual(try wire(VToken(value: tok("my-token"))), "my-token")
    }

    // DisplayString -> display string
    func testDisplayStringRoundTrip() throws {
        let item = try StructuredFieldParser().parseItem("%\"h%c3%a9llo\"")
        let v = try VDisplay(from: StructuredFieldDecoder(item: item))
        XCTAssertEqual(v, VDisplay(value: DisplayString(rawValue: "héllo")))
        XCTAssertEqual(try wire(VDisplay(value: DisplayString(rawValue: "héllo"))), "%\"h%c3%a9llo\"")
    }

    // Uppercase percent-escapes are not valid hex-digit (RFC 9651: %x30-39 / %x61-66)
    func testUppercasePercentEscapeRejected() {
        XCTAssertThrowsError(try StructuredFieldParser().parseItem("%\"h%C3%A9llo\""))
    }

    // [T] -> List at top level
    func testTopLevelList() throws {
        let list = try StructuredFieldParser().parseList("1, 2, 3")
        let v = try [Int](from: StructuredFieldDecoder(list: list))
        XCTAssertEqual(v, [1, 2, 3])
        XCTAssertEqual(try wire([1, 2, 3]), "1, 2, 3")
    }

    // Struct (no value) -> Dictionary
    func testDictionary() throws {
        let dict = try StructuredFieldParser().parseDictionary("u=0")
        let v = try Priority(from: StructuredFieldDecoder(dictionary: dict))
        XCTAssertEqual(v, Priority(u: 0, i: nil))
        XCTAssertEqual(try wire(Priority(u: 0, i: nil)), "u=0")
    }

    // Struct (with value) -> Item
    func testItem() throws {
        let item = try StructuredFieldParser().parseItem("ExampleCache; hit")
        let v = try CacheStatus(from: StructuredFieldDecoder(item: item))
        XCTAssertEqual(v, CacheStatus(value: tok("ExampleCache"), hit: true, detail: nil, ttl: nil, fwd: nil))
        XCTAssertEqual(try wire(CacheStatus(value: tok("ExampleCache"), hit: true, detail: nil, ttl: nil, fwd: nil)), "ExampleCache;hit")
    }
}

// MARK: - Error coverage

final class CodableErrorTests: XCTestCase {

    // Decoding the wrong bare type.
    func testWrongTypeThrows() {
        let item = try! StructuredFieldParser().parseItem("abc") // a token
        struct M: Codable { var value: Int }
        XCTAssertThrowsError(try M(from: StructuredFieldDecoder(item: item))) {
            XCTAssertTrue($0 is FieldCodingError)
        }
    }

    // Integer out of the target range.
    func testIntegerOutOfRangeThrows() {
        let item = try! StructuredFieldParser().parseItem("300") // 300 > Int8.max (127)
        struct M: Codable { var value: Int8 }
        XCTAssertThrowsError(try M(from: StructuredFieldDecoder(item: item))) {
            guard let e = $0 as? FieldCodingError else {
                return XCTFail("expected FieldCodingError, got \($0)")
            }
            XCTAssertTrue(e.message.contains("out of Int8 range"), "got: \(e.message)")
        }
    }

    // Missing key in a dictionary.
    func testMissingKeyThrows() {
        let dict = try! StructuredFieldParser().parseDictionary("u=0")
        struct M: Codable { var u: Int; var i: Bool }
        XCTAssertThrowsError(try M(from: StructuredFieldDecoder(dictionary: dict)))
    }

    // Missing parameter in an item.
    func testMissingParameterThrows() {
        let item = try! StructuredFieldParser().parseItem("ExampleCache; hit")
        struct M: Codable { var value: StructuredFieldToken; var ttl: Int }
        XCTAssertThrowsError(try M(from: StructuredFieldDecoder(item: item)))
    }

    // An invalid token cannot be encoded.
    func testInvalidTokenThrows() {
        struct M: Codable { var value: StructuredFieldToken }
        let bad = StructuredFieldToken(unchecked: "not a token") // starts with a space
        XCTAssertThrowsError(try wire(M(value: bad)))
    }

    // A decimal out of the milli-unit range cannot be encoded.
    func testDecimalOutOfRangeThrows() {
        struct M: Codable { var value: Decimal }
        let huge = Decimal(string: "999999999999999999999", locale: Locale(identifier: "en_US_POSIX"))!
        XCTAssertThrowsError(try wire(M(value: huge)))
    }
}

// MARK: - Real-field round-trips

final class RealFieldTests: XCTestCase {

    // RFC 9218 Priority (Dictionary).
    func testPriorityExamples() throws {
        let cases: [(String, Priority)] = [
            ("u=0", Priority(u: 0, i: nil)),
            ("u=5, i", Priority(u: 5, i: true)),
        ]
        for (raw, expected) in cases {
            let dict = try StructuredFieldParser().parseDictionary(raw)
            let decoded = try Priority(from: StructuredFieldDecoder(dictionary: dict))
            XCTAssertEqual(decoded, expected, "decode of \(raw)")
            XCTAssertEqual(try wire(decoded), raw, "re-encode of \(raw)")
        }
    }

    // RFC 9211 Cache-Status (Item).
    func testCacheStatusExamples() throws {
        let cases: [(String, CacheStatus)] = [
            ("ExampleCache;hit",
             CacheStatus(value: tok("ExampleCache"), hit: true, detail: nil, ttl: nil, fwd: nil)),
            ("ExampleCache;hit;ttl=376",
             CacheStatus(value: tok("ExampleCache"), hit: true, detail: nil, ttl: 376, fwd: nil)),
            ("ExampleCache;hit;detail=MEMORY",
             CacheStatus(value: tok("ExampleCache"), hit: true, detail: tok("MEMORY"), ttl: nil, fwd: nil)),
            ("ExampleCache;hit;ttl=-412",
             CacheStatus(value: tok("ExampleCache"), hit: true, detail: nil, ttl: -412, fwd: nil)),
            ("ExampleCache;fwd=uri-miss",
             CacheStatus(value: tok("ExampleCache"), hit: nil, detail: nil, ttl: nil, fwd: tok("uri-miss"))),
        ]
        for (raw, expected) in cases {
            let item = try StructuredFieldParser().parseItem(raw)
            let decoded = try CacheStatus(from: StructuredFieldDecoder(item: item))
            XCTAssertEqual(decoded, expected, "decode of \(raw)")
            XCTAssertEqual(try wire(decoded), raw, "re-encode of \(raw)")
        }
    }

    // RFC 9209 Proxy-Status (List of Items).
    func testProxyStatusExamples() throws {
        // A single item.
        do {
            let item = try StructuredFieldParser().parseItem("ThisProxy;error=read_timeout")
            let decoded = try ProxyStatus(from: StructuredFieldDecoder(item: item))
            XCTAssertEqual(decoded, ProxyStatus(value: tok("ThisProxy"), error: tok("read_timeout"), nextHop: nil))
            XCTAssertEqual(try wire(decoded), "ThisProxy;error=read_timeout")
        }
        // A list of items.
        do {
            let list = try StructuredFieldParser().parseList("revproxy1.example.net, ExampleCDN")
            let decoded = try [ProxyStatus](from: StructuredFieldDecoder(list: list))
            XCTAssertEqual(decoded, [
                ProxyStatus(value: tok("revproxy1.example.net"), error: nil, nextHop: nil),
                ProxyStatus(value: tok("ExampleCDN"), error: nil, nextHop: nil),
            ])
            XCTAssertEqual(try wire(decoded), "revproxy1.example.net, ExampleCDN")
        }
        do {
            let list = try StructuredFieldParser().parseList("r34.example.net;error=http_request_error, ExampleCDN")
            let decoded = try [ProxyStatus](from: StructuredFieldDecoder(list: list))
            XCTAssertEqual(decoded, [
                ProxyStatus(value: tok("r34.example.net"), error: tok("http_request_error"), nextHop: nil),
                ProxyStatus(value: tok("ExampleCDN"), error: nil, nextHop: nil),
            ])
            XCTAssertEqual(try wire(decoded), "r34.example.net;error=http_request_error, ExampleCDN")
        }
    }
}
