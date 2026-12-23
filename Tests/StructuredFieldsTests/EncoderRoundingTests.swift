import XCTest
import StructuredFields

/// The Codable encoder rounds floating-point values to three fractional
/// digits the way the httpwg serialisation suite does: the shortest decimal
/// form of the value is rounded half to even (RFC 9651 §4.1.5).
final class EncoderRoundingTests: XCTestCase {
    struct Box<T: Codable>: Codable { let v: T }

    private func encode<T: Encodable>(_ value: T) throws -> String {
        try StructuredFieldEncoder().encode(value).serialize()
    }

    /// The canonical cases of serialisation-tests/number.json, as Doubles.
    func testDoubleMatchesSuiteRounding() throws {
        let cases: [(Double, String)] = [
            (999_999_999_999.999, "999999999999.999"),
            (0.0015, "0.002"), (0.0025, "0.002"),
            (-0.0015, "-0.002"), (-0.0025, "-0.002"),
            (9.9995, "10.0"),
            (0.5015, "0.502"), (-0.5015, "-0.502"), (0.5035, "0.504"),
            (2.0005, "2.0"),
            (-0.0001, "0.0"), (-0.0005, "0.0"),
        ]
        for (value, wire) in cases {
            XCTAssertEqual(try encode(Box(v: value)), "v=\(wire)", "\(value)")
        }
    }

    func testDoubleSuiteMustFailCases() {
        for value in [1_000_000_000_000.1, -1_000_000_000_000.1, 999_999_999_999.9996] {
            XCTAssertThrowsError(try encode(Box(v: value)), "\(value)")
        }
    }

    func testExponentFormsAndTinyValues() throws {
        XCTAssertEqual(try encode(Box(v: 1e-7)), "v=0.0")
        XCTAssertEqual(try encode(Box(v: 5e-324)), "v=0.0")
        XCTAssertEqual(try encode(Box(v: 1.5e3)), "v=1500.0")
        XCTAssertEqual(try encode(Box(v: 999_999_999_999.0)), "v=999999999999.0")
        XCTAssertThrowsError(try encode(Box(v: 1e12)))
        XCTAssertThrowsError(try encode(Box(v: 1e13)))
        XCTAssertThrowsError(try encode(Box(v: Double.greatestFiniteMagnitude)))
        XCTAssertEqual(try encode(Box(v: -0.0)), "v=0.0")
    }

    func testFloatAndDecimalUseTheSameRule() throws {
        XCTAssertEqual(try encode(Box(v: Float(2.0005))), "v=2.0")
        XCTAssertEqual(try encode(Box(v: Float(0.0025))), "v=0.002")
        XCTAssertEqual(try encode(Box(v: Decimal(string: "0.5015")!)), "v=0.502")
        XCTAssertEqual(try encode(Box(v: Decimal(string: "-0.0005")!)), "v=0.0")
        XCTAssertThrowsError(try encode(Box(v: Decimal(string: "999999999999.9995")!)))
    }

    func testRoundedDoubleDecodesBack() throws {
        let wire = try encode(Box(v: 0.5015))
        let decoded = try Box<Double>(from: StructuredFieldDecoder(dictionary: StructuredFieldParser().parseDictionary(wire)))
        XCTAssertEqual(decoded.v, 0.502)
    }
}

/// A value whose `encode(to:)` asks for no container encodes nothing; that
/// must be an error, not a silent `?0`.
final class EncoderEmptyValueTests: XCTestCase {
    struct Nothing: Encodable { func encode(to encoder: Encoder) throws {} }
    struct Holder: Encodable { let x: Nothing }

    func testValueThatEncodesNothingThrows() {
        XCTAssertThrowsError(try StructuredFieldEncoder().encode(Holder(x: Nothing())))
        XCTAssertThrowsError(try StructuredFieldEncoder().encode([Nothing()]))
        XCTAssertThrowsError(try StructuredFieldEncoder().encode(Nothing()))
    }
}
