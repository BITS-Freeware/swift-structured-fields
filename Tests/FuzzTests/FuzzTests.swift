import XCTest
import StructuredFields

final class FuzzTests: XCTestCase {
    /// M5 round-trip check: 1,000 seeded random structures of every shape.
    /// For each, `parse(serialize(value)) == value`.
    func testRoundTripOfSeededRandomStructures() throws {
        var gen = FuzzGenerator(seed: 0x5EED)
        let parser = StructuredFieldParser()
        for i in 0..<1_000 {
            // Cycle through the top-level shapes so every shape is covered.
            switch i % 3 {
            case 0:
                let value = gen.item()
                let wire = value.serialize()
                let back = try parser.parseItem(wire)
                XCTAssertEqual(back, value, "item round trip failed at index \(i): wire=\(wire)")
            case 1:
                let value = gen.list()
                let wire = value.serialize()
                let back = try parser.parseList(wire)
                XCTAssertEqual(back, value, "list round trip failed at index \(i): wire=\(wire)")
            default:
                let value = gen.dictionary()
                let wire = value.serialize()
                let back = try parser.parseDictionary(wire)
                XCTAssertEqual(back, value, "dictionary round trip failed at index \(i): wire=\(wire)")
            }
        }
    }

    /// M5 byte-string check: 10,000 seeded random byte strings fed to the
    /// parser. It must never crash, and every failure must be a thrown
    /// `StructuredFieldParseError` (never a trap, never a wrong value).
    func testRandomByteStringsNeverCrashAndFailWithThrownErrors() throws {
        var gen = FuzzGenerator(seed: 0xBEEF)
        let parser = StructuredFieldParser()
        var parsed = 0
        var failed = 0
        for _ in 0..<10_000 {
            let length = gen.int(0...40)
            var bytes: [UInt8] = []
            for _ in 0..<length {
                bytes.append(UInt8.random(in: 0...255, using: &gen.rng))
            }
            // The parser takes a String; decode the bytes lossily so every
            // byte pattern is still exercised.
            let input = String(decoding: bytes, as: UTF8.self)

            do {
                let value = try parser.parseItem(input)
                // Whatever parses must serialize and re-parse to the same value.
                XCTAssertEqual(try parser.parseItem(value.serialize()), value, "item round trip of random input failed: \(input.debugDescription)")
                parsed += 1
            } catch let e as StructuredFieldParseError {
                _ = e.message
                failed += 1
            }
            do {
                let value = try parser.parseList(input)
                // Whatever parses must serialize and re-parse to the same value.
                XCTAssertEqual(try parser.parseList(value.serialize()), value, "list round trip of random input failed: \(input.debugDescription)")
                parsed += 1
            } catch let e as StructuredFieldParseError {
                _ = e.message
                failed += 1
            }
            do {
                let value = try parser.parseDictionary(input)
                // Whatever parses must serialize and re-parse to the same value.
                XCTAssertEqual(try parser.parseDictionary(value.serialize()), value, "dictionary round trip of random input failed: \(input.debugDescription)")
                parsed += 1
            } catch let e as StructuredFieldParseError {
                _ = e.message
                failed += 1
            }
        }
        // Sanity: with random bytes, most inputs fail to parse, but some
        // parse (e.g. the empty string, bare tokens, integers).
        XCTAssertGreaterThan(parsed, 0, "expected at least some random inputs to parse")
        XCTAssertGreaterThan(failed, 0, "expected at least some random inputs to fail")
    }
}
