import XCTest
@testable import StructuredFields

final class DecimalValueTests: XCTestCase {
    func testExactRoundTrip() {
        XCTAssertEqual(DecimalValue(integer: 123, fractional: 456, negative: false)?.rawValue, 123_456)
        XCTAssertEqual(DecimalValue(integer: 0, fractional: 5, negative: true)?.rawValue, -5)
        XCTAssertEqual(DecimalValue(integer: 0, fractional: 0, negative: true)?.rawValue, 0)
    }

    func testDescription() {
        XCTAssertEqual(DecimalValue(integer: 123, fractional: 456, negative: false)?.description, "123.456")
        XCTAssertEqual(DecimalValue(integer: 0, fractional: 5, negative: true)?.description, "-0.005")
        XCTAssertEqual(DecimalValue(integer: 0, fractional: 0, negative: false)?.description, "0.000")
        XCTAssertEqual(DecimalValue(integer: 999_999_999_999, fractional: 999, negative: false)?.description, "999999999999.999")
    }

    func testParts() {
        let d = DecimalValue(integer: 123, fractional: 456, negative: true)!
        XCTAssertEqual(d.integerPart, 123)
        XCTAssertEqual(d.fractionalPart, 456)
        XCTAssertTrue(d.isNegative)
    }

    func testBoundary12IntegerDigits() {
        // 12 integer digits, 3 fractional: max magnitude, valid.
        XCTAssertNotNil(DecimalValue(integer: 999_999_999_999, fractional: 999, negative: false))
        // 13 integer digits: invalid.
        XCTAssertNil(DecimalValue(integer: 1_000_000_000_000, fractional: 0, negative: false))
    }

    func testBoundaryFractionalDigits() {
        // 3 fractional digits: valid.
        XCTAssertNotNil(DecimalValue(integer: 0, fractional: 999, negative: false))
        // 4 fractional digits (1000): invalid.
        XCTAssertNil(DecimalValue(integer: 0, fractional: 1000, negative: false))
    }

    func testRawMilliUnitsBoundary() {
        // Max magnitude: valid.
        XCTAssertEqual(DecimalValue(rawMilliUnits: 999_999_999_999_999)?.rawValue, 999_999_999_999_999)
        XCTAssertEqual(DecimalValue(rawMilliUnits: -999_999_999_999_999)?.rawValue, -999_999_999_999_999)
        // One past the bound: invalid.
        XCTAssertNil(DecimalValue(rawMilliUnits: 1_000_000_000_000_000))
        XCTAssertNil(DecimalValue(rawMilliUnits: -1_000_000_000_000_000))
    }

    func testDoubleValue() {
        XCTAssertEqual(DecimalValue(integer: 1, fractional: 5, negative: false)?.doubleValue, 1.005)
        XCTAssertEqual(DecimalValue(integer: 0, fractional: 5, negative: true)?.doubleValue, -0.005)
    }
}

final class BareItemTests: XCTestCase {
    func testIntegerBoundary() {
        // Max magnitude: valid.
        XCTAssertNotNil(BareItem(integer: 999_999_999_999_999))
        XCTAssertNotNil(BareItem(integer: -999_999_999_999_999))
        // One past the bound: invalid.
        XCTAssertNil(BareItem(integer: 1_000_000_000_000_000))
        XCTAssertNil(BareItem(integer: -1_000_000_000_000_000))
    }

    func testDecimalBoundary() {
        // Max-magnitude decimal: valid.
        XCTAssertEqual(BareItem(decimal: DecimalValue(integer: 999_999_999_999, fractional: 999, negative: false)!),
                       .decimal(DecimalValue(integer: 999_999_999_999, fractional: 999, negative: false)!))
        // A 13-integer-digit value cannot be represented: DecimalValue is nil.
        XCTAssertNil(DecimalValue(integer: 1_000_000_000_000, fractional: 0, negative: false))
    }

    func testStringPrintableASCII() {
        // Printable ASCII: valid.
        XCTAssertNotNil(BareItem(string: "hello world"))
        // Tab is not printable ASCII: invalid.
        XCTAssertNil(BareItem(string: "tab\there"))
        // Non-printable: invalid.
        XCTAssertNil(BareItem(string: "line\nbreak"))
        XCTAssertNil(BareItem(string: "del\u{7F}"))
        // Non-ASCII: invalid.
        XCTAssertNil(BareItem(string: "é"))
    }

    func testTokenCharacters() {
        // Valid tokens.
        XCTAssertNotNil(BareItem(token: "a"))
        XCTAssertNotNil(BareItem(token: "A-z_0.9"))
        XCTAssertNotNil(BareItem(token: "*"))
        XCTAssertNotNil(BareItem(token: "*abc"))
        XCTAssertNotNil(BareItem(token: "a:b"))
        XCTAssertNotNil(BareItem(token: "a/b"))
        XCTAssertNotNil(BareItem(token: "a'b"))
        XCTAssertNotNil(BareItem(token: "a|b"))
        // Empty: invalid.
        XCTAssertNil(BareItem(token: ""))
        // First character must be ALPHA or "*".
        XCTAssertNil(BareItem(token: "1abc"))
        XCTAssertNil(BareItem(token: "-abc"))
        // Characters not in tchar, ":" or "/".
        XCTAssertNil(BareItem(token: "a b"))
        XCTAssertNil(BareItem(token: "a\"b"))
        XCTAssertNil(BareItem(token: "a;b"))
        XCTAssertNil(BareItem(token: "a=b"))
        XCTAssertNil(BareItem(token: "a,b"))
        XCTAssertNil(BareItem(token: "a?b"))
        XCTAssertNil(BareItem(token: "a@b"))
        XCTAssertNil(BareItem(token: "a[b"))
        XCTAssertNil(BareItem(token: "a]b"))
        XCTAssertNil(BareItem(token: "a\\b"))
    }

    func testTokenCharSet() {
        // tchar characters.
        XCTAssertTrue(BareItem.isTchar(0x21))
        XCTAssertTrue(BareItem.isTchar(0x23))
        XCTAssertTrue(BareItem.isTchar(0x27))
        XCTAssertTrue(BareItem.isTchar(0x2A))
        XCTAssertTrue(BareItem.isTchar(0x2B))
        XCTAssertTrue(BareItem.isTchar(0x2D))
        XCTAssertTrue(BareItem.isTchar(0x2E))
        XCTAssertTrue(BareItem.isTchar(0x5E))
        XCTAssertTrue(BareItem.isTchar(0x5F))
        XCTAssertTrue(BareItem.isTchar(0x60))
        XCTAssertTrue(BareItem.isTchar(0x7C))
        XCTAssertTrue(BareItem.isTchar(0x7E))
        XCTAssertTrue(BareItem.isTchar(0x41))
        XCTAssertTrue(BareItem.isTchar(0x30))
        // Not tchar.
        XCTAssertFalse(BareItem.isTchar(0x20))
        XCTAssertFalse(BareItem.isTchar(0x22))
        XCTAssertFalse(BareItem.isTchar(0x2C))
        XCTAssertFalse(BareItem.isTchar(0x3B))
        XCTAssertFalse(BareItem.isTchar(0x3D))
        XCTAssertFalse(BareItem.isTchar(0x3F))
        XCTAssertFalse(BareItem.isTchar(0x40))
        XCTAssertFalse(BareItem.isTchar(0x5C))
        XCTAssertFalse(BareItem.isTchar(0x7F))
        // Token allows tchar, ":" and "/".
        XCTAssertTrue(BareItem.isTokenChar(0x3A))
        XCTAssertTrue(BareItem.isTokenChar(0x2F))
        XCTAssertFalse(BareItem.isTokenChar(0x20))
    }

    func testKeyValidation() {
        // Valid keys.
        XCTAssertTrue(BareItem.isValidKey("a"))
        XCTAssertTrue(BareItem.isValidKey("a-b_c.9"))
        XCTAssertTrue(BareItem.isValidKey("*"))
        XCTAssertTrue(BareItem.isValidKey("*a"))
        // First character must be lcalpha or "*".
        XCTAssertFalse(BareItem.isValidKey("A"))
        XCTAssertFalse(BareItem.isValidKey("1a"))
        XCTAssertFalse(BareItem.isValidKey(""))
        // Characters not in lcalpha, DIGIT, "_", "-", "." or "*".
        XCTAssertFalse(BareItem.isValidKey("a b"))
        XCTAssertFalse(BareItem.isValidKey("aB"))
        XCTAssertFalse(BareItem.isValidKey("a:b"))
    }

    func testByteSequenceAnyData() {
        let data = Data([0x00, 0x01, 0xFF])
        XCTAssertEqual(BareItem(byteSequence: data), .byteSequence(data))
    }

    func testBoolean() {
        XCTAssertEqual(BareItem(boolean: true), .boolean(true))
        XCTAssertEqual(BareItem(boolean: false), .boolean(false))
    }

    func testDate() {
        XCTAssertEqual(BareItem(date: 0), .date(0))
        XCTAssertEqual(BareItem(date: 1_659_578_233), .date(1_659_578_233))
    }

    func testDisplayString() {
        XCTAssertEqual(BareItem(displayString: "hello"), .displayString("hello"))
        XCTAssertEqual(BareItem(displayString: ""), .displayString(""))
    }

    func testEquality() {
        XCTAssertEqual(BareItem(integer: 1), BareItem(integer: 1))
        XCTAssertNotEqual(BareItem(integer: 1), BareItem.integer(2))
        XCTAssertEqual(BareItem(boolean: true), BareItem(boolean: true))
    }
}

final class ParametersTests: XCTestCase {
    func testOrderedUniqueKeys() {
        let p = StructuredFieldParameters(entries: [
            (key: "a", value: .integer(1)),
            (key: "b", value: .boolean(true)),
        ])
        XCTAssertEqual(p?.count, 2)
        XCTAssertEqual(p?.value(forKey: "a"), .integer(1))
        XCTAssertEqual(p?.value(forKey: "b"), .boolean(true))
    }

    func testDuplicateKeyRejected() {
        let p = StructuredFieldParameters(entries: [
            (key: "a", value: .integer(1)),
            (key: "a", value: .integer(2)),
        ])
        XCTAssertNil(p)
    }

    func testInvalidKeyRejected() {
        let p = StructuredFieldParameters(entries: [(key: "a b", value: .integer(1))])
        XCTAssertNil(p)
    }

    func testReplacingValueLastWins() {
        var p = StructuredFieldParameters()
        p = p.replacingValue(.integer(1), forKey: "a")
        p = p.replacingValue(.integer(2), forKey: "a")
        XCTAssertEqual(p.count, 1)
        XCTAssertEqual(p.value(forKey: "a"), .integer(2))
    }

    func testEmpty() {
        let p = StructuredFieldParameters()
        XCTAssertTrue(p.isEmpty)
        XCTAssertEqual(p.count, 0)
    }
}

final class ItemTests: XCTestCase {
    func testItemWithNoParams() {
        let i = StructuredFieldItem(value: .integer(1))
        XCTAssertEqual(i.value, .integer(1))
        XCTAssertTrue(i.parameters.isEmpty)
    }

    func testItemWithParams() {
        let p = StructuredFieldParameters(entries: [(key: "a", value: .integer(1))])!
        let i = StructuredFieldItem(value: .string("x"), parameters: p)
        XCTAssertEqual(i.value, .string("x"))
        XCTAssertEqual(i.parameters.value(forKey: "a"), .integer(1))
    }
}

final class InnerListTests: XCTestCase {
    func testInnerList() {
        let il = InnerList(items: [StructuredFieldItem(value: .integer(1)), StructuredFieldItem(value: .integer(2))])
        XCTAssertEqual(il.count, 2)
        XCTAssertFalse(il.isEmpty)
    }

    func testEmptyInnerList() {
        let il = InnerList(items: [])
        XCTAssertTrue(il.isEmpty)
        XCTAssertEqual(il.count, 0)
    }
}

final class ListTests: XCTestCase {
    func testList() {
        let l = StructuredFieldList(members: [
            .item(StructuredFieldItem(value: .integer(1))),
            .innerList(InnerList(items: [StructuredFieldItem(value: .integer(2))])),
        ])
        XCTAssertEqual(l.count, 2)
        XCTAssertFalse(l.isEmpty)
    }

    func testEmptyList() {
        let l = StructuredFieldList(members: [])
        XCTAssertTrue(l.isEmpty)
    }
}

final class DictionaryTests: XCTestCase {
    func testOrderedUniqueKeys() {
        let d = StructuredFieldDictionary(entries: [
            (key: "a", value: .item(StructuredFieldItem(value: .integer(1)))),
            (key: "b", value: .item(StructuredFieldItem(value: .boolean(true)))),
        ])
        XCTAssertEqual(d?.count, 2)
        XCTAssertEqual(d?.value(forKey: "a"), .item(StructuredFieldItem(value: .integer(1))))
    }

    func testDuplicateKeyRejected() {
        let d = StructuredFieldDictionary(entries: [
            (key: "a", value: .item(StructuredFieldItem(value: .integer(1)))),
            (key: "a", value: .item(StructuredFieldItem(value: .integer(2)))),
        ])
        XCTAssertNil(d)
    }

    func testInvalidKeyRejected() {
        let d = StructuredFieldDictionary(entries: [(key: "a b", value: .item(StructuredFieldItem(value: .integer(1))))])
        XCTAssertNil(d)
    }

    func testReplacingValueLastWins() {
        var d = StructuredFieldDictionary()
        d = d.replacingValue(.item(StructuredFieldItem(value: .integer(1))), forKey: "a")
        d = d.replacingValue(.item(StructuredFieldItem(value: .integer(2))), forKey: "a")
        XCTAssertEqual(d.count, 1)
        XCTAssertEqual(d.value(forKey: "a"), .item(StructuredFieldItem(value: .integer(2))))
    }

    func testEmpty() {
        let d = StructuredFieldDictionary()
        XCTAssertTrue(d.isEmpty)
    }
}
