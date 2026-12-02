import XCTest
@testable import StructuredFields

final class StructuredFieldsTests: XCTestCase {
    func testRfc() {
        XCTAssertEqual(StructuredFields.rfc, 9651)
    }
}
