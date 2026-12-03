import XCTest
import Foundation
@testable import StructuredFields

/// Mirrors the examples in README.md so the documented API and outputs are
/// verified to be real. If the README drifts from the API, this fails.
final class ReadmeExamplesTests: XCTestCase {

    struct CacheStatus: Codable, Equatable {
        var value: Token
        var hit: Bool?
        var ttl: Int?
    }

    struct Priority: Codable, Equatable {
        var u: Int?
        var i: Bool?
    }

    struct ProxyStatus: Codable, Equatable {
        var value: Token
        var error: Token?
    }

    // MARK: Parsing

    func testParsing() throws {
        let parser = Parser()
        let item = try parser.parseItem("ExampleCache;hit;ttl=376")
        let list = try parser.parseList("a, (b c), d")
        let dict = try parser.parseDictionary("u=5, i")

        // MARK: Serializing
        XCTAssertEqual(item.serialize(), "ExampleCache;hit;ttl=376")
        XCTAssertEqual(list.serialize(), "a, (b c), d")
        XCTAssertEqual(dict.serialize(), "u=5, i")
    }

    // MARK: Building values programmatically

    func testBuildingValues() throws {
        let value = Item(
            value: .token("ExampleCache"),
            parameters: Parameters(entries: [
                ("hit", .boolean(true)),
                ("ttl", .integer(376))
            ])!
        )
        XCTAssertEqual(value.serialize(), "ExampleCache;hit;ttl=376")

        let list = List(members: [
            .item(Item(value: .token("a"))),
            .innerList(InnerList(items: [
                Item(value: .token("b")),
                Item(value: .token("c"))
            ])),
            .item(Item(value: .token("d")))
        ])
        XCTAssertEqual(list.serialize(), "a, (b c), d")
    }

    // MARK: URLRequest and HTTPURLResponse

    func testFoundationHelpers() throws {
        let parser = Parser()
        let dict = try parser.parseDictionary("u=5, i")

        let header = try StructuredFieldHeader("u=5, i")
        XCTAssertEqual(header.serialize(), "u=5, i")

        let combined = try StructuredFieldHeader(combining: ["a, b", "c"])
        XCTAssertEqual(combined.serialize(), "a, b, c")

        #if canImport(ObjectiveC)
        var request = URLRequest(url: URL(string: "https://example.com")!)
        request.setStructuredField("Priority", .dictionary(dict))
        let read = try request.structuredField("Priority")
        XCTAssertEqual(read?.serialize(), "u=5, i")
        #endif
    }

    // MARK: Typed fields with Codable

    func testCodableItem() throws {
        let parser = Parser()
        let item = try parser.parseItem("ExampleCache;hit;ttl=376")
        let status = try CacheStatus(from: StructuredFieldDecoder(item: item))
        XCTAssertEqual(status.value.rawValue, "ExampleCache")
        XCTAssertEqual(status.hit, true)
        XCTAssertEqual(status.ttl, 376)

        let wire = try StructuredFieldEncoder().encode(status).serialize()
        XCTAssertEqual(wire, "ExampleCache;hit;ttl=376")
    }

    func testCodableDictionary() throws {
        let parser = Parser()
        let dict = try parser.parseDictionary("u=5, i")
        let priority = try Priority(from: StructuredFieldDecoder(dictionary: dict))
        XCTAssertEqual(priority.u, 5)
        XCTAssertEqual(priority.i, true)
    }

    func testCodableList() throws {
        let parser = Parser()
        let list = try parser.parseList("ThisProxy;error=read_timeout, OtherProxy")
        let statuses = try [ProxyStatus](from: StructuredFieldDecoder(list: list))
        XCTAssertEqual(statuses.count, 2)
        XCTAssertEqual(statuses[0].value.rawValue, "ThisProxy")
        XCTAssertEqual(statuses[0].error?.rawValue, "read_timeout")
        XCTAssertEqual(statuses[1].value.rawValue, "OtherProxy")
    }
}
