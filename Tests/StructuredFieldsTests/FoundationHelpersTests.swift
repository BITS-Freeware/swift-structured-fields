import XCTest
import Foundation
@testable import StructuredFields

final class FoundationHelpersTests: XCTestCase {

    // MARK: - StructuredFieldHeader: shape auto-detection

    func testParseItem() throws {
        let h = try StructuredFieldHeader("42; x=1")
        XCTAssertEqual(h, .item(StructuredFieldItem(value: .integer(42),
                                     parameters: StructuredFieldParameters(entries: [("x", .integer(1))])!)))
    }

    func testParseBareItem() throws {
        let h = try StructuredFieldHeader("on")
        XCTAssertEqual(h, .item(StructuredFieldItem(value: .token("on"))))
    }

    func testParseList() throws {
        let h = try StructuredFieldHeader("a, b, c")
        XCTAssertEqual(h, .list(StructuredFieldList(members: [
            .item(StructuredFieldItem(value: .token("a"))),
            .item(StructuredFieldItem(value: .token("b"))),
            .item(StructuredFieldItem(value: .token("c"))),
        ])))
    }

    func testParseDictionary() throws {
        let h = try StructuredFieldHeader("a=1, b=2")
        XCTAssertEqual(h, .dictionary(StructuredFieldDictionary(entries: [
            ("a", .item(StructuredFieldItem(value: .integer(1)))),
            ("b", .item(StructuredFieldItem(value: .integer(2)))),
        ])!))
    }

    func testParseSingleEntryDictionary() throws {
        // A single key=value is a Dictionary, not an Item or a List.
        let h = try StructuredFieldHeader("a=1")
        XCTAssertEqual(h, .dictionary(StructuredFieldDictionary(entries: [
            ("a", .item(StructuredFieldItem(value: .integer(1)))),
        ])!))
    }

    func testSerializeRoundTrip() throws {
        for raw in ["42;x=1", "on", "a, b, c", "a=1, b=2", "\"s\";d=@1735689600"] {
            let h = try StructuredFieldHeader(raw)
            XCTAssertEqual(h.serialize(), raw, "round-trip failed for \(raw)")
        }
    }

    func testEmptyValueThrows() {
        XCTAssertThrowsError(try StructuredFieldHeader(""))
        XCTAssertThrowsError(try StructuredFieldHeader("   "))
    }

    func testInvalidValueThrows() {
        // A control character is not valid in any structured field value.
        XCTAssertThrowsError(try StructuredFieldHeader("\u{01}"))
    }

    // MARK: - StructuredFieldHeader: combining repeated lines

    func testCombineSingleLine() throws {
        let h = try StructuredFieldHeader(combining: ["a, b"])
        XCTAssertEqual(h, .list(StructuredFieldList(members: [
            .item(StructuredFieldItem(value: .token("a"))),
            .item(StructuredFieldItem(value: .token("b"))),
        ])))
    }

    func testCombineMultipleLines() throws {
        // RFC 9651 §4.2: several field lines are combined with ", ".
        let h = try StructuredFieldHeader(combining: ["a, b", "c, d"])
        XCTAssertEqual(h, .list(StructuredFieldList(members: [
            .item(StructuredFieldItem(value: .token("a"))),
            .item(StructuredFieldItem(value: .token("b"))),
            .item(StructuredFieldItem(value: .token("c"))),
            .item(StructuredFieldItem(value: .token("d"))),
        ])))
    }

    func testCombineIgnoresBlankLines() throws {
        let h = try StructuredFieldHeader(combining: ["a", "", "  ", "b"])
        XCTAssertEqual(h, .list(StructuredFieldList(members: [
            .item(StructuredFieldItem(value: .token("a"))),
            .item(StructuredFieldItem(value: .token("b"))),
        ])))
    }

    func testCombineNoLinesThrows() {
        XCTAssertThrowsError(try StructuredFieldHeader(combining: []))
        XCTAssertThrowsError(try StructuredFieldHeader(combining: ["", "  "]))
    }

    func testCombineRepeatedDictionaryLines() throws {
        // RFC 9651 section 4.2: lines are joined with "," and parsed as the
        // field's type, so a Dictionary may repeat.
        let h = try StructuredFieldHeader(combining: ["a=1", "b=2"])
        guard case .dictionary(let d) = h else { return XCTFail("expected dictionary") }
        XCTAssertEqual(d.count, 2)
        let typed = try StructuredFieldHeader(combining: ["a, b", "c=1"], as: .dictionary)
        guard case .dictionary(let t) = typed else { return XCTFail("expected dictionary") }
        XCTAssertEqual(t.count, 3)
    }

    func testCombineRepeatedItemThrows() {
        XCTAssertThrowsError(try StructuredFieldHeader(combining: ["1", "2"], as: .item))
    }

    func testTypedParseDisambiguatesOneKeyDictionary() throws {
        guard case .item = try StructuredFieldHeader("a") else { return XCTFail("untyped guesses item") }
        guard case .dictionary(let d) = try StructuredFieldHeader("a", as: .dictionary) else {
            return XCTFail("expected dictionary")
        }
        XCTAssertEqual(d.count, 1)
    }

    func testOnlySpacesAreTrimmed() throws {
        XCTAssertNoThrow(try StructuredFieldHeader("  1  "))
        XCTAssertThrowsError(try StructuredFieldHeader("\t1"))
        XCTAssertThrowsError(try StructuredFieldHeader("1\t", as: .item))
        XCTAssertThrowsError(try StructuredFieldHeader("\u{a0}1\u{a0}"))
        XCTAssertThrowsError(try StructuredFieldHeader("\t"))
    }

#if canImport(ObjectiveC)
    // URLRequest and HTTPURLResponse are Apple Foundation types; these tests
    // only build and run on Apple platforms.

    // MARK: - URLRequest

    func testURLRequestWriteRead() throws {
        var req = URLRequest(url: URL(string: "https://example.com")!)
        req.setStructuredField("Cache-Status",
                               .list(StructuredFieldList(members: [
                                   .item(StructuredFieldItem(value: .string("a"),
                                              parameters: StructuredFieldParameters(entries: [("x", .integer(1))])!)),
                               ])))
        let h = try req.structuredField("Cache-Status")
        XCTAssertEqual(h?.serialize(), "\"a\";x=1")
    }

    func testURLRequestWriteReadDictionary() throws {
        var req = URLRequest(url: URL(string: "https://example.com")!)
        req.setStructuredField("Priority",
                               .dictionary(StructuredFieldDictionary(entries: [
                                   ("u", .item(StructuredFieldItem(value: .integer(3)))),
                               ])!))
        let h = try req.structuredField("Priority")
        XCTAssertEqual(h?.serialize(), "u=3")
    }

    func testURLRequestMissingField() throws {
        let req = URLRequest(url: URL(string: "https://example.com")!)
        XCTAssertNil(try req.structuredField("Nope"))
    }

    func testURLRequestOverwrite() throws {
        var req = URLRequest(url: URL(string: "https://example.com")!)
        req.setStructuredField("X", .item(StructuredFieldItem(value: .integer(1))))
        req.setStructuredField("X", .item(StructuredFieldItem(value: .integer(2))))
        let h = try req.structuredField("X")
        XCTAssertEqual(h?.serialize(), "2")
    }

    // MARK: - HTTPURLResponse

    func testHTTPURLResponseRead() throws {
        let resp = HTTPURLResponse(
            url: URL(string: "https://example.com")!,
            statusCode: 200,
            httpVersion: "1.1",
            headerFields: ["Cache-Status": "\"a\";x=1, \"b\";y=2"]
        )!
        let h = try resp.structuredField("Cache-Status")
        XCTAssertEqual(h?.serialize(), "\"a\";x=1, \"b\";y=2")
    }

    func testHTTPURLResponseMissingField() throws {
        let resp = HTTPURLResponse(
            url: URL(string: "https://example.com")!,
            statusCode: 200,
            httpVersion: "1.1",
            headerFields: ["Content-Type": "text/plain"]
        )!
        XCTAssertNil(try resp.structuredField("Cache-Status"))
    }

    func testHTTPURLResponseInvalidValueThrows() {
        let resp = HTTPURLResponse(
            url: URL(string: "https://example.com")!,
            statusCode: 200,
            httpVersion: "1.1",
            headerFields: ["Cache-Status": "\u{01}"]
        )!
        XCTAssertThrowsError(try resp.structuredField("Cache-Status"))
    }
#endif
}
