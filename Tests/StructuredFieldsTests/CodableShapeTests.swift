import XCTest
@testable import StructuredFields

/// Codable edge cases: array-valued `value` properties and empty structs.
final class CodableShapeTests: XCTestCase {
    struct ArrayValue: Codable, Equatable { var value: [Int] }
    struct ArrayValueWithParam: Codable, Equatable { var value: [Int]; var a: Int }
    struct Empty: Codable, Equatable {}

    private func serialize(_ value: some Encodable) throws -> String {
        try StructuredFieldEncoder().encode(value).serialize()
    }

    func testArrayValuedValuePropertyEncodesAsDictionary() throws {
        XCTAssertEqual(try serialize(ArrayValue(value: [1, 2])), "value=(1 2)")
        XCTAssertEqual(try serialize(ArrayValueWithParam(value: [1, 2], a: 3)), "value=(1 2), a=3")
        let dict = try Parser().parseDictionary("value=(1 2), a=3")
        XCTAssertEqual(try ArrayValueWithParam(from: StructuredFieldDecoder(dictionary: dict)),
                       ArrayValueWithParam(value: [1, 2], a: 3))
    }

    func testEmptyStructIsTheEmptyDictionary() throws {
        let text = try serialize(Empty())
        XCTAssertEqual(text, "")
        let dict = try Parser().parseDictionary(text)
        XCTAssertEqual(try Empty(from: StructuredFieldDecoder(dictionary: dict)), Empty())
    }
}
