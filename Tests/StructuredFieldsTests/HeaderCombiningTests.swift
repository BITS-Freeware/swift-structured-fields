import XCTest
import StructuredFields

/// Typed header parsing follows RFC 9651 §4.2 exactly: the field lines are
/// joined with ", " and the result is parsed as the field's type.
final class HeaderCombiningTests: XCTestCase {
    func testEmptyTypedListAndDictionaryAreEmpty() throws {
        // httpwg list.json "empty list" and dictionary.json "empty dictionary".
        XCTAssertEqual(try StructuredFieldHeader("", as: .list), .list(StructuredFieldList()))
        XCTAssertEqual(try StructuredFieldHeader("  ", as: .list), .list(StructuredFieldList()))
        XCTAssertEqual(try StructuredFieldHeader("", as: .dictionary), .dictionary(StructuredFieldDictionary()))
        XCTAssertEqual(try StructuredFieldHeader(combining: [""], as: .list), .list(StructuredFieldList()))
        // item.json "empty item" must fail.
        XCTAssertThrowsError(try StructuredFieldHeader("", as: .item))
        XCTAssertThrowsError(try StructuredFieldHeader(combining: [""], as: .item))
    }

    func testTypedCombiningKeepsEmptyLines() {
        // list.json "empty item list (multiple field lines)" must fail.
        XCTAssertThrowsError(try StructuredFieldHeader(combining: ["1", "", "42"], as: .list))
        XCTAssertThrowsError(try StructuredFieldHeader(combining: ["a=1", ""], as: .dictionary))
    }

    func testTypedCombiningJoinsItemLines() throws {
        // string.json "two lines string" may parse as the joined value.
        XCTAssertEqual(
            try StructuredFieldHeader(combining: ["\"foo", "bar\""], as: .item),
            .item(StructuredFieldItem(value: .string("foo, bar")))
        )
        XCTAssertThrowsError(try StructuredFieldHeader(combining: ["1", "2"], as: .item))
    }
}
