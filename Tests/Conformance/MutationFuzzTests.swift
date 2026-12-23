import XCTest
import StructuredFields

/// A seeded mutation fuzzer over the httpwg corpus. Every mutant must either
/// throw a `StructuredFieldParseError` or parse to a value that serializes to ASCII and
/// re-parses to itself; the Codable decoder may throw but never trap.
///
/// `SF_FUZZ_CASES` and `SF_FUZZ_SEED` override the defaults for a longer
/// local run, for example `SF_FUZZ_CASES=50000 swift test -c release`.
final class MutationFuzzTests: XCTestCase {
    private struct Rng {
        var state: UInt64
        mutating func next() -> UInt64 {
            state &+= 0x9E37_79B9_7F4A_7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
            z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
            return z ^ (z >> 31)
        }
        mutating func below(_ n: Int) -> Int { Int(next() % UInt64(max(n, 1))) }
    }

    private static let oddUnicode: [String] = [
        "\u{0663}", "\u{FF11}", "\u{0301}", "\u{FEFF}", "\u{00A0}", "\u{2028}",
        "\u{1F600}", "\u{0}", "\u{7F}", "\t", "\r\n", "é", "\u{10FFFF}",
    ]
    /// Raw bytes that are not valid UTF-8 (a lone surrogate, an overlong
    /// form, a stray continuation byte); decoding turns them into U+FFFD.
    private static let badUTF8: [[UInt8]] = [[0xED, 0xA0, 0x80], [0xC0, 0xAF], [0x80], [0xFF]]
    private static let fragments: [String] = [
        ",", ";", "=", "(", ")", " ", "\"", "\\", ":", "%", "?", "@", "*", "-", ".",
        "9999999999999999999999", "-999999999999999", "999999999999.9999", "%\"%ff\"",
        "%\"%ed%a0%80\"", "a=", ";a", "()", "@-", "?2",
    ]

    private func mutate(_ input: [UInt8], corpus: [[UInt8]], rng: inout Rng) -> [UInt8] {
        var b = input
        for _ in 0...rng.below(3) {
            let pos = rng.below(b.count + 1)
            switch rng.below(10) {
            case 0 where !b.isEmpty: // bit flip
                let i = rng.below(b.count)
                b[i] ^= UInt8(1 << rng.below(8))
            case 1: // truncate
                b = Array(b.prefix(pos))
            case 2 where !b.isEmpty: // duplicate a slice
                let start = rng.below(b.count)
                let end = min(b.count, start + 1 + rng.below(16))
                b.insert(contentsOf: b[start..<end], at: pos)
            case 3: // splice in another corpus entry
                b.insert(contentsOf: corpus[rng.below(corpus.count)], at: pos)
            case 4: // deep nesting
                let n = 1 + rng.below(2_000)
                b.insert(contentsOf: Array(repeating: UInt8(ascii: "("), count: n), at: pos)
            case 5: // huge number
                let digits = (0..<(14 + rng.below(30))).map { _ in UInt8(0x30 + rng.below(10)) }
                b.insert(contentsOf: digits, at: pos)
            case 6: // odd Unicode
                b.insert(contentsOf: Array(Self.oddUnicode[rng.below(Self.oddUnicode.count)].utf8), at: pos)
            case 7: // invalid UTF-8
                b.insert(contentsOf: Self.badUTF8[rng.below(Self.badUTF8.count)], at: pos)
            case 8: // syntax fragment
                b.insert(contentsOf: Array(Self.fragments[rng.below(Self.fragments.count)].utf8), at: pos)
            default: // delete a byte
                if !b.isEmpty { b.remove(at: rng.below(b.count)) }
            }
        }
        return b
    }

    private struct Loose: Decodable {
        let a: Int?, b: String?, c: Bool?, d: Double?, e: Date?, f: Data?, g: StructuredFieldToken?, h: [Int]?, i: Decimal?
    }

    private func check(_ input: String, file: StaticString = #filePath, line: UInt = #line) {
        let p = StructuredFieldParser()
        func roundTrip<T: Equatable>(_ parse: (String) throws -> T, _ serialize: (T) -> String) {
            let value: T
            do { value = try parse(input) } catch is StructuredFieldParseError { return } catch {
                return XCTFail("non-ParseError \(error) for \(input.debugDescription)", file: file, line: line)
            }
            let wire = serialize(value)
            XCTAssertTrue(wire.utf8.allSatisfy { (0x20...0x7E).contains($0) }, "non-ASCII output for \(input.debugDescription)", file: file, line: line)
            XCTAssertEqual(try parse(wire), value, "round trip of \(input.debugDescription)", file: file, line: line)
            XCTAssertEqual(try serialize(parse(wire)), wire, "unstable serialization of \(input.debugDescription)", file: file, line: line)
        }
        roundTrip({ try p.parseItem($0) }, { $0.serialize() })
        roundTrip({ try p.parseList($0) }, { $0.serialize() })
        roundTrip({ try p.parseDictionary($0) }, { $0.serialize() })
        _ = try? StructuredFieldHeader(input)
        _ = try? StructuredFieldHeader(combining: [input, input], as: .list)
        if let d = try? p.parseDictionary(input) {
            _ = try? Loose(from: StructuredFieldDecoder(dictionary: d))
        }
        if let l = try? p.parseList(input) {
            _ = try? [Int](from: StructuredFieldDecoder(list: l))
            _ = try? [Date](from: StructuredFieldDecoder(list: l))
            _ = try? [[String]](from: StructuredFieldDecoder(list: l))
        }
        if let i = try? p.parseItem(input) {
            _ = try? Loose(from: StructuredFieldDecoder(item: i))
        }
    }

    func testMutatedCorpusNeverTrapsAndRoundTrips() throws {
        let env = ProcessInfo.processInfo.environment
        let cases = env["SF_FUZZ_CASES"].flatMap { Int($0) } ?? 400
        let seed = env["SF_FUZZ_SEED"].flatMap { UInt64($0) } ?? 0x5F_F022
        let corpus: [[UInt8]] = try ConformanceSuite.loadAll().flatMap { c in
            ((c.raw ?? []) + (c.canonical ?? []) + [(c.raw ?? []).joined(separator: ", ")]).map { Array($0.utf8) }
        }
        XCTAssertGreaterThan(corpus.count, 1_000)
        var rng = Rng(state: seed)
        for _ in 0..<cases {
            let base = corpus[rng.below(corpus.count)]
            let bytes = mutate(base, corpus: corpus, rng: &rng)
            check(String(decoding: bytes, as: UTF8.self))
        }
    }
}
