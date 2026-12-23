import Foundation
import XCTest
@testable import StructuredFields

private typealias Text = Swift.String

/// Rules of RFC 9651 that the conformance data does not test, and what
/// Swift asks of an encoder and a decoder.
final class ReviewTests: XCTestCase {
    private let parser = StructuredFieldParser()

    // MARK: - Parsing

    func testDecimalsHaveAtMostTwelveIntegerDigits() throws {
        XCTAssertEqual(try parser.parseItem("000000000001.5").serialize(), "1.5")
        XCTAssertEqual(try parser.parseItem("-999999999999.999").serialize(), "-999999999999.999")
        for bad in ["0000000000001.5", "-0000000000000.0", "1000000000000.0"] { XCTAssertThrowsError(try parser.parseItem(bad), bad) }
    }

    func testBase64Padding() throws {
        for (text, bytes) in [("::", []), (":YQ==:", [0x61]), (":YQ=:", [0x61]), (":YQ:", [0x61]), (":YWI:", [0x61, 0x62]), (":YWJj:", [0x61, 0x62, 0x63])] as [(Text, [UInt8])] {
            XCTAssertEqual(try parser.parseItem(text).value, .byteSequence(Data(bytes)), text)
        }
        for bad in [":=:", ":====:", ":YQ===:", ":YWI==:", ":YWJj=:", ":Y:", ":Y===:", ":YQ=a:", ":YQ==YQ==:"] {
            XCTAssertThrowsError(try parser.parseItem(bad), bad)
        }
    }

    func testDisplayStringsAreUTF8() throws {
        XCTAssertEqual(try parser.parseItem("%\"%ef%bb%bfa\"").value, .displayString("\u{FEFF}a"))
        XCTAssertEqual(try parser.parseItem("%\"%ef%bf%bd\"").value, .displayString("\u{FFFD}"))
        for bad in ["%\"%ff\"", "%\"%c3\"", "%\"%ed%a0%80\"", "%\"%c0%80\"", "%\"%C3%A9\"", "%\"%c", "%\"%c3"] {
            XCTAssertThrowsError(try parser.parseItem(bad), bad)
        }
    }

    // MARK: - Serializing

    func testValuesWithoutAWireForm() throws {
        let bad: [BareItem] = [.integer(1_000_000_000_000_000), .date(-1_000_000_000_000_000), .integer(.min), .string("é"),
                               .string("a\r\nSet-Cookie: b"), .token(""), .token("a b"), .token("1")]
        for value in bad {
            let item = StructuredFieldItem(value: value)
            let parameters = StructuredFieldParameters().replacingValue(value, forKey: "a")
            XCTAssertThrowsError(try value.serializeChecked())
            XCTAssertThrowsError(try item.serializeChecked())
            XCTAssertThrowsError(try StructuredFieldItem(value: .integer(1), parameters: parameters).serializeChecked())
            XCTAssertThrowsError(try InnerList(items: [item]).serializeChecked())
            XCTAssertThrowsError(try StructuredFieldList(members: [.item(item)]).serializeChecked())
            XCTAssertThrowsError(try StructuredFieldHeader.dictionary(StructuredFieldDictionary().replacingValue(.item(item), forKey: "a")).serializeChecked())
        }
        XCTAssertThrowsError(try StructuredFieldParameters().replacingValue(.integer(1), forKey: "A").serializeChecked())
        XCTAssertThrowsError(try StructuredFieldDictionary().replacingValue(.item(StructuredFieldItem(value: .integer(1))), forKey: "").serializeChecked())
        XCTAssertEqual(try StructuredFieldHeader("a=1, b;c", as: .dictionary).serializeChecked(), "a=1, b;c")
    }

    /// Unchecked text may be wrong, but does not start another header line.
    func testNoValueEndsAHeaderLine() {
        let text = "a\r\nb: \"c\\\"\u{301}\u{7F}"
        XCTAssertEqual(BareItem.string(text).serialize(), "\"ab: \\\"c\\\\\\\"\u{301}\"")
        let parameters = StructuredFieldParameters().replacingValue(.token("x\ny"), forKey: "k\r")
        XCTAssertEqual(StructuredFieldItem(value: .integer(1), parameters: parameters).serialize(), "1;k=xy")
        XCTAssertEqual(StructuredFieldDictionary().replacingValue(.item(StructuredFieldItem(value: .boolean(true))), forKey: "a\n").serialize(), "a")
        XCTAssertEqual(BareItem.displayString("é\n").serialize(), "%\"%c3%a9%0a\"")
    }

    // MARK: - Codable

    func testValuesAtTheTopLevel() throws {
        let date = Date(timeIntervalSince1970: 1_659_578_233)
        XCTAssertEqual(try StructuredFieldEncoder().encode(date).serialize(), "@1659578233")
        XCTAssertEqual(try StructuredFieldEncoder().encode(StructuredFieldToken(unchecked: "a")).serialize(), "a")
        XCTAssertEqual(try StructuredFieldEncoder().encode(DisplayString(rawValue: "é")).serialize(), "%\"%c3%a9\"")
        XCTAssertEqual(try StructuredFieldEncoder().encode(Data([1])).serialize(), ":AQ==:")
        XCTAssertEqual(try StructuredFieldEncoder().encode(Decimal(1)).serialize(), "1.0")
        XCTAssertEqual(try StructuredFieldDecoder(item: parser.parseItem("@1659578233")).decode(Date.self), date)
        XCTAssertEqual(try StructuredFieldDecoder(item: parser.parseItem("a;b")).decode(StructuredFieldToken.self).rawValue, "a")
        XCTAssertEqual(try StructuredFieldDecoder(header: StructuredFieldHeader("1, 2")).decode([Int].self), [1, 2])
        XCTAssertEqual(try StructuredFieldDecoder(item: parser.parseItem("5")).decode(Decimal.self), 5)
    }

    func testAnEncoderCanBeUsedAgain() throws {
        let encoder = StructuredFieldEncoder()
        XCTAssertEqual(try encoder.encode(["a": 1]).serialize(), "a=1")
        XCTAssertEqual(try encoder.encode(["b": 1]).serialize(), "b=1")
    }

    private struct Pair: Codable, Equatable {
        var a: Int
        var rest: Rest
        struct Rest: Codable, Equatable { var b: Int }
        init(a: Int, b: Int) { (self.a, rest) = (a, Rest(b: b)) }
        private enum Keys: CodingKey { case a }
        init(from decoder: Decoder) throws {
            a = try decoder.container(keyedBy: Keys.self).decode(Int.self, forKey: .a)
            rest = try Rest(from: decoder)
        }
        func encode(to encoder: Encoder) throws {
            var container = encoder.container(keyedBy: Keys.self)
            try container.encode(a, forKey: .a)
            try rest.encode(to: encoder)
        }
    }

    func testTwoContainersOfOneEncoderAreOne() throws {
        let node = try StructuredFieldEncoder().encode(Pair(a: 1, b: 2))
        XCTAssertEqual(node.serialize(), "a=1, b=2")
        XCTAssertEqual(try StructuredFieldDecoder(dictionary: parser.parseDictionary("a=1, b=2")).decode(Pair.self), Pair(a: 1, b: 2))
    }

    private struct Wrapped<T: Codable & Equatable>: Codable, Equatable {
        var content: T
        init(_ content: T) { self.content = content }
        init(from decoder: Decoder) throws { content = try decoder.singleValueContainer().decode(T.self) }
        func encode(to encoder: Encoder) throws {
            var container = encoder.singleValueContainer()
            try container.encode(content)
        }
    }
    private struct Parametrized: Codable, Equatable { var value: StructuredFieldToken, q: Decimal? }

    func testWrappersKeepParametersAndLists() throws {
        let item = Wrapped(Parametrized(value: StructuredFieldToken(unchecked: "a"), q: 1))
        XCTAssertEqual(try StructuredFieldEncoder().encode(item).serialize(), "a;q=1.0")
        XCTAssertEqual(try StructuredFieldDecoder(item: parser.parseItem("a;q=1.0")).decode(Wrapped<Parametrized>.self), item)
        let list = ["k": Wrapped([1, 2])]
        XCTAssertEqual(try StructuredFieldEncoder().encode(list).serialize(), "k=(1 2)")
        XCTAssertEqual(try StructuredFieldDecoder(dictionary: parser.parseDictionary("k=(1 2)")).decode([Text: Wrapped<[Int]>].self), list)
    }

    private struct Row: Codable, Equatable {
        var name: Text, sizes: [Int], detail: Parametrized
        init(name: Text, sizes: [Int], detail: Parametrized) { (self.name, self.sizes, self.detail) = (name, sizes, detail) }
        enum Keys: CodingKey { case value, q }
        init(from decoder: Decoder) throws {
            var container = try decoder.unkeyedContainer()
            // A failed attempt does not move on.
            XCTAssertNil(try? container.decode(Int.self))
            name = try container.decode(Text.self)
            var numbers = try container.nestedUnkeyedContainer()
            sizes = []
            while !numbers.isAtEnd { sizes.append(try numbers.decode(Int.self)) }
            let nested = try container.nestedContainer(keyedBy: Keys.self)
            detail = Parametrized(value: try nested.decode(StructuredFieldToken.self, forKey: .value), q: try nested.decodeIfPresent(Decimal.self, forKey: .q))
        }
        func encode(to encoder: Encoder) throws {
            var container = encoder.unkeyedContainer()
            try container.encode(name)
            var numbers = container.nestedUnkeyedContainer()
            for size in sizes { try numbers.encode(size) }
            var nested = container.nestedContainer(keyedBy: Keys.self)
            try nested.encode(detail.value, forKey: .value)
            try nested.encodeIfPresent(detail.q, forKey: .q)
        }
    }

    func testNestedContainersInALists() throws {
        let row = Row(name: "x", sizes: [1, 2], detail: Parametrized(value: StructuredFieldToken(unchecked: "a"), q: 1))
        XCTAssertEqual(try StructuredFieldEncoder().encode(row).serialize(), "\"x\", (1 2), a;q=1.0")
        XCTAssertEqual(try StructuredFieldDecoder(list: parser.parseList("\"x\", (1 2), a;q=1.0")).decode(Row.self), row)
    }

    func testUserInfoReachesNestedValues() throws {
        struct Scaled: Codable, Equatable {
            static let scale = CodingUserInfoKey(rawValue: "scale")!
            var number: Int
            init(number: Int) { self.number = number }
            init(from decoder: Decoder) throws {
                number = try decoder.singleValueContainer().decode(Int.self) * (decoder.userInfo[Self.scale] as? Int ?? 1)
            }
            func encode(to encoder: Encoder) throws {
                var container = encoder.singleValueContainer()
                try container.encode(number / (encoder.userInfo[Self.scale] as? Int ?? 1))
            }
        }
        var encoder = StructuredFieldEncoder()
        encoder.userInfo[Scaled.scale] = 10
        XCTAssertEqual(try encoder.encode(["a": [Scaled(number: 20)]]).serialize(), "a=(2)")
        var decoder = StructuredFieldDecoder(dictionary: try parser.parseDictionary("a=(2)"))
        decoder.userInfo[Scaled.scale] = 10
        XCTAssertEqual(try decoder.decode([Text: [Scaled]].self), ["a": [Scaled(number: 20)]])
    }

    func testErrorsNameTheirPlace() throws {
        struct Options: Codable { var maxAge: Int }
        func message(_ body: () throws -> Void) -> Text {
            do { try body() } catch { return (error as? FieldCodingError)?.message ?? "" }
            return ""
        }
        XCTAssertTrue(message { _ = try StructuredFieldEncoder().encode(Options(maxAge: 1)) }.contains("invalid key maxAge"))
        XCTAssertTrue(message { _ = try StructuredFieldEncoder().encode(["a": [1, 2_000_000_000_000_000]]) }.hasSuffix("at a.1"))
        XCTAssertTrue(message { _ = try StructuredFieldDecoder(dictionary: self.parser.parseDictionary("a=(1 b)")).decode([Text: [Int]].self) }.hasSuffix("at a.1"))
        struct Nothing: Encodable {
            func encode(to encoder: Encoder) throws {
                var container = encoder.unkeyedContainer()
                try container.encodeNil()
            }
        }
        XCTAssertTrue(message { _ = try StructuredFieldEncoder().encode(Nothing()) }.contains("nil"))
    }

    func testDecodingManyKeysIsLinear() throws {
        let field = (0..<40_000).map { "k\($0)=\($0)" }.joined(separator: ", ")
        let start = Date()
        XCTAssertEqual(try StructuredFieldDecoder(dictionary: parser.parseDictionary(field)).decode([Text: Int].self).count, 40_000)
        XCTAssertLessThan(Date().timeIntervalSince(start), 20)
    }
}
