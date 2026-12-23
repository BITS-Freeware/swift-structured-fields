import XCTest
@testable import StructuredFields

/// Regression tests for hostile input and for encoder values that used to
/// trap or produce invalid output.
final class HostileInputTests: XCTestCase {
    // MARK: - Parser: linear time

    func testManyDictionaryKeysParseQuickly() throws {
        let n = 20_000
        let input = (0..<n).map { "k\($0)=1" }.joined(separator: ", ")
        let start = Date()
        let dict = try StructuredFieldParser().parseDictionary(input)
        XCTAssertEqual(dict.count, n)
        XCTAssertLessThan(Date().timeIntervalSince(start), 5)
    }

    func testManyParametersParseQuickly() throws {
        let n = 20_000
        let input = "a" + (0..<n).map { ";p\($0)=1" }.joined()
        let start = Date()
        let item = try StructuredFieldParser().parseItem(input)
        XCTAssertEqual(item.parameters.count, n)
        XCTAssertLessThan(Date().timeIntervalSince(start), 5)
    }

    func testManyInnerListParametersParseQuickly() throws {
        let n = 20_000
        let input = "(a)" + (0..<n).map { ";p\($0)" }.joined()
        let start = Date()
        let list = try StructuredFieldParser().parseList(input)
        guard case .innerList(let il) = list.members[0] else { return XCTFail("expected inner list") }
        XCTAssertEqual(il.parameters.count, n)
        XCTAssertLessThan(Date().timeIntervalSince(start), 5)
    }

    func testDuplicateKeysKeepFirstPositionLastValue() throws {
        let d = try StructuredFieldParser().parseDictionary("a=1, b=2, a=3")
        XCTAssertEqual(d.entries.map(\.key), ["a", "b"])
        XCTAssertEqual(d.value(forKey: "a"), .item(StructuredFieldItem(value: .integer(3))))
        let item = try StructuredFieldParser().parseItem("x;p=1;q=2;p=3")
        XCTAssertEqual(item.parameters.entries.map(\.key), ["p", "q"])
        XCTAssertEqual(item.parameters.value(forKey: "p"), .integer(3))
    }

    func testDeeplyNestedParensThrow() {
        let input = String(repeating: "(", count: 50_000)
        XCTAssertThrowsError(try StructuredFieldParser().parseList(input))
        XCTAssertThrowsError(try StructuredFieldParser().parseDictionary("a=" + input))
    }

    // MARK: - Encoder: integers

    struct Big<T: Codable>: Codable { let big: T }

    func testUInt64AboveIntMaxThrows() {
        XCTAssertThrowsError(try encode(Big(big: UInt64.max)))
        XCTAssertThrowsError(try encode(Big(big: UInt.max)))
    }

    func testIntegerBeyondFifteenDigitsThrows() {
        XCTAssertThrowsError(try encode(Big(big: Int.max)))
        XCTAssertThrowsError(try encode(Big(big: Int64.min)))
        XCTAssertThrowsError(try encode(Big(big: 1_000_000_000_000_000)))
    }

    func testIntegerAtLimitEncodes() throws {
        XCTAssertEqual(try encode(Big(big: 999_999_999_999_999)), "big=999999999999999")
        XCTAssertEqual(try encode(Big(big: UInt64(5))), "big=5")
        XCTAssertEqual(try encode(Big(big: -999_999_999_999_999)), "big=-999999999999999")
    }

    func testExtremeIntegersAreRejectedNotTrapped() {
        XCTAssertNil(BareItem(integer: Int.min))
        XCTAssertNil(BareItem(integer: Int.max))
        XCTAssertNil(DecimalValue(rawMilliUnits: Int.min))
        XCTAssertNil(DecimalValue(rawMilliUnits: Int.max))
    }

    // MARK: - Encoder: doubles

    func testDoubleRoundsToThreeFractionalDigits() throws {
        XCTAssertEqual(try encode(Big(big: 3.14159)), "big=3.142")
        XCTAssertEqual(try encode(Big(big: 0.1 + 0.2)), "big=0.3")
        XCTAssertEqual(try encode(Big(big: Float(1.5))), "big=1.5")
        XCTAssertEqual(try encode(Big(big: -2.0)), "big=-2.0")
        XCTAssertEqual(try encode(Big(big: Decimal(string: "1.23456")!)), "big=1.235")
    }

    func testNonFiniteOrHugeDoubleThrows() {
        XCTAssertThrowsError(try encode(Big(big: Double.nan)))
        XCTAssertThrowsError(try encode(Big(big: Double.infinity)))
        XCTAssertThrowsError(try encode(Big(big: 1e20)))
        XCTAssertThrowsError(try encode(Big(big: Date(timeIntervalSince1970: 1e30))))
    }

    // MARK: - Encoder: shapes

    func testEmptyArrayFieldIsEmptyInnerList() throws {
        struct S: Codable { let a: Int; let c: [Int] }
        XCTAssertEqual(try encode(S(a: 1, c: [])), "a=1, c=()")
    }

    func testTopLevelListOfArrays() throws {
        XCTAssertEqual(try encode([[1, 2], [3]]), "(1 2), (3)")
    }

    func testUnrepresentableShapesThrowWithClearMessage() {
        struct Inner: Codable { let x: Int }
        struct Outer: Codable { let inner: Inner }
        struct Nested: Codable { let c: [[Int]] }
        struct Dict: Codable { let m: [String: Int] }
        for failing in [
            { try self.encode(Outer(inner: Inner(x: 1))) },
            { try self.encode(Nested(c: [[1]])) },
            { try self.encode(Dict(m: ["a": 1])) },
            { try self.encode([Inner(x: 1)]) },
        ] {
            XCTAssertThrowsError(try failing()) { error in
                guard let e = error as? FieldCodingError else { return XCTFail("wrong error \(error)") }
                XCTAssertFalse(e.message.hasPrefix("no value was encoded"), e.message)
            }
        }
    }

    // MARK: - Encoder: unsupported container APIs throw instead of trapping

    struct NestedKeyed: Encodable {
        enum K: String, CodingKey { case a }
        func encode(to encoder: Encoder) throws {
            var c = encoder.container(keyedBy: K.self)
            var n = c.nestedContainer(keyedBy: K.self, forKey: .a)
            try n.encode(1, forKey: .a)
        }
    }

    struct SuperEnc: Encodable {
        enum K: String, CodingKey { case a }
        func encode(to encoder: Encoder) throws {
            var c = encoder.container(keyedBy: K.self)
            _ = c.superEncoder()
        }
    }

    struct UnkeyedNested: Encodable {
        func encode(to encoder: Encoder) throws {
            var c = encoder.unkeyedContainer()
            _ = c.nestedUnkeyedContainer()
            _ = c.nestedContainer(keyedBy: NestedKeyed.K.self)
            _ = c.superEncoder()
        }
    }

    func testUnsupportedContainersThrow() {
        XCTAssertThrowsError(try encode(NestedKeyed()))
        XCTAssertThrowsError(try encode(SuperEnc()))
        XCTAssertThrowsError(try encode(UnkeyedNested()))
    }

    struct ManualList: Encodable {
        enum K: String, CodingKey { case xs }
        func encode(to encoder: Encoder) throws {
            var c = encoder.container(keyedBy: K.self)
            var u = c.nestedUnkeyedContainer(forKey: .xs)
            try u.encode(1)
            try u.encode(2)
        }
    }

    func testNestedUnkeyedContainerForKeyIsKept() throws {
        XCTAssertEqual(try encode(ManualList()), "xs=(1 2)")
    }

    // MARK: - Header parsing

    func testNonBreakingSpaceNotTrimmed() {
        XCTAssertThrowsError(try StructuredFieldHeader("\u{a0}1\u{a0}"))
    }

    // MARK: - Helper

    private func encode<T: Encodable>(_ value: T) throws -> String {
        let node = try StructuredFieldEncoder().encode(value)
        switch node {
        case .bare(let b): return StructuredFieldItem(value: b).serialize()
        case .item(let i): return i.serialize()
        case .list(let l): return l.serialize()
        case .innerList(let il): return StructuredFieldList(members: [.innerList(il)]).serialize()
        case .dictionary(let d): return d.serialize()
        }
    }
}
