import StructuredFields
import XCTest

final class PublicNamesTests: XCTestCase {
    /// This module must not hide the standard library's `Dictionary`.
    func testStandardNamesStayVisible() {
        let grouped = Dictionary(grouping: [1, 2, 3], by: { $0 % 2 })
        XCTAssertEqual(grouped, [0: [2], 1: [1, 3]])
    }

    @available(*, deprecated, message: "Tests the old names.")
    func testOldNamesAreAliases() {
        XCTAssert(Item.self == StructuredFieldItem.self)
        XCTAssert(Token.self == StructuredFieldToken.self)
        XCTAssert(Parser.self == StructuredFieldParser.self)
        XCTAssert(Parameters.self == StructuredFieldParameters.self)
        XCTAssert(ParseError.self == StructuredFieldParseError.self)
    }
}
