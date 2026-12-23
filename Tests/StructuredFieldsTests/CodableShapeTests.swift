import XCTest
@testable import StructuredFields

/// Codable edge cases: array-valued `value` properties, empty structs, and
/// the unkeyed decoder's coding path and end-of-container handling.
final class CodableShapeTests: XCTestCase {
    struct ArrayValue: Codable, Equatable { var value: [Int] }
    struct ArrayValueWithParam: Codable, Equatable { var value: [Int]; var a: Int }
    struct Empty: Codable, Equatable {}

    /// Records the coding path it was decoded at.
    struct PathProbe: Decodable {
        let path: [String]
        init(from decoder: Decoder) throws { path = decoder.codingPath.map(\.stringValue) }
    }

    /// Reads three integers from a container that may hold fewer.
    struct ThreeInts: Decodable {
        init(from decoder: Decoder) throws {
            var c = try decoder.unkeyedContainer()
            for _ in 0..<3 { _ = try c.decode(Int.self) }
        }
    }

    struct ThreeProbes: Decodable {
        init(from decoder: Decoder) throws {
            var c = try decoder.unkeyedContainer()
            for _ in 0..<3 { _ = try c.decode(PathProbe.self) }
        }
    }

    private func serialize(_ value: some Encodable) throws -> String {
        try StructuredFieldEncoder().encode(value).serialize()
    }

    func testArrayValuedValuePropertyEncodesAsDictionary() throws {
        XCTAssertEqual(try serialize(ArrayValue(value: [1, 2])), "value=(1 2)")
        XCTAssertEqual(try serialize(ArrayValueWithParam(value: [1, 2], a: 3)), "value=(1 2), a=3")
        let dict = try StructuredFieldParser().parseDictionary("value=(1 2), a=3")
        XCTAssertEqual(try ArrayValueWithParam(from: StructuredFieldDecoder(dictionary: dict)),
                       ArrayValueWithParam(value: [1, 2], a: 3))
    }

    func testEmptyStructIsTheEmptyDictionary() throws {
        let text = try serialize(Empty())
        XCTAssertEqual(text, "")
        let dict = try StructuredFieldParser().parseDictionary(text)
        XCTAssertEqual(try Empty(from: StructuredFieldDecoder(dictionary: dict)), Empty())
    }

    func testListElementsCarryTheirOwnIndexInTheCodingPath() throws {
        let list = try StructuredFieldParser().parseList("1, 2, 3")
        let probes = try [PathProbe](from: StructuredFieldDecoder(list: list))
        XCTAssertEqual(probes.map(\.path), [["0"], ["1"], ["2"]])
        let nested = try StructuredFieldParser().parseList("(1 2), (3 4)")
        let inner = try [[PathProbe]](from: StructuredFieldDecoder(list: nested))
        XCTAssertEqual(inner.map { $0.map(\.path) }, [[["0", "0"], ["0", "1"]], [["1", "0"], ["1", "1"]]])
    }

    func testDecodingPastTheEndThrowsInsteadOfTrapping() throws {
        let list = try StructuredFieldParser().parseList("1, 2")
        XCTAssertThrowsError(try ThreeInts(from: StructuredFieldDecoder(list: list)))
        XCTAssertThrowsError(try ThreeProbes(from: StructuredFieldDecoder(list: list)))
    }
}
