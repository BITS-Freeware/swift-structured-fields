import XCTest
import StructuredFields

/// Token, Display String, Decimal, Date and Data are bare items wherever
/// they appear: as an Item's value or parameter, as a Dictionary member, or
/// through a single-value container.
final class DecoderBareTypesTests: XCTestCase {
    struct Members: Codable, Equatable {
        let tok: StructuredFieldToken
        let ds: DisplayString
        let dec: Decimal
        let when: Date
        let blob: Data
    }

    func testBareTypesDecodeFromDictionaryMembers() throws {
        let wire = #"tok=foo, ds=%"caf%c3%a9", dec=1.5, when=@1700000000, blob=:AQI=:"#
        let m = try Members(from: StructuredFieldDecoder(dictionary: StructuredFieldParser().parseDictionary(wire)))
        XCTAssertEqual(m, Members(
            tok: StructuredFieldToken(rawValue: "foo")!,
            ds: DisplayString(rawValue: "café"),
            dec: Decimal(string: "1.5")!,
            when: Date(timeIntervalSince1970: 1_700_000_000),
            blob: Data([1, 2])
        ))
        // And the encoder writes the same wire form back.
        XCTAssertEqual(try StructuredFieldEncoder().encode(m).serialize(), wire)
    }

    struct Wrapped: Codable, Equatable {
        let date: Date
        init(date: Date) { self.date = date }
        init(from decoder: Decoder) throws {
            date = try decoder.singleValueContainer().decode(Date.self)
        }
        func encode(to encoder: Encoder) throws {
            var c = encoder.singleValueContainer()
            try c.encode(date)
        }
    }

    func testBareTypesDecodeThroughSingleValueContainer() throws {
        let item = try StructuredFieldParser().parseItem("@42")
        XCTAssertEqual(try Wrapped(from: StructuredFieldDecoder(item: item)), Wrapped(date: Date(timeIntervalSince1970: 42)))
        struct Holder: Codable, Equatable { let w: Wrapped }
        let h = try Holder(from: StructuredFieldDecoder(dictionary: StructuredFieldParser().parseDictionary("w=@7")))
        XCTAssertEqual(h.w.date, Date(timeIntervalSince1970: 7))
    }
}
