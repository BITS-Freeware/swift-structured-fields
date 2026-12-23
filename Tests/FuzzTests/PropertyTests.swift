import XCTest
import StructuredFields

/// A tiny xorshift64* generator with its own range helper, so the property
/// checks are reproducible on every toolchain.
struct XorShift {
    private var state: UInt64
    init(seed: UInt64) { state = seed == 0 ? 0x9E37_79B9_7F4A_7C15 : seed }
    mutating func next() -> UInt64 {
        state ^= state >> 12
        state ^= state << 25
        state ^= state >> 27
        return state &* 0x2545_F491_4F6C_DD1D
    }
    /// A value in `0..<n` (n > 0).
    mutating func below(_ n: Int) -> Int { Int(next() % UInt64(n)) }
    mutating func range(_ r: ClosedRange<Int>) -> Int {
        let span = UInt64(bitPattern: Int64(r.upperBound &- r.lowerBound)) &+ 1
        return r.lowerBound &+ Int(truncatingIfNeeded: span == 0 ? next() : next() % span)
    }
    mutating func coin() -> Bool { next() & 1 == 1 }
    mutating func pick<T>(_ a: [T]) -> T { a[below(a.count)] }
}

/// Random valid structured-field values, biased toward the edges of every
/// range RFC 9651 sets.
struct EdgeGenerator {
    var rng: XorShift
    static let maxN = 999_999_999_999_999

    mutating func number() -> Int {
        switch rng.below(4) {
        case 0: return rng.pick([0, 1, -1, Self.maxN, -Self.maxN, Self.maxN - 1, -Self.maxN + 1])
        case 1: return rng.range(-999...999)
        default: return rng.range(-Self.maxN...Self.maxN)
        }
    }

    mutating func scalarText(asciiOnly: Bool) -> String {
        let extra: [Unicode.Scalar] = ["\"", "\\", "%", "é", "\u{0301}", "\u{FEFF}", "\u{00A0}", "\u{2028}", "\u{0663}", "\u{FF11}", "😀", "\u{0}", "\u{7F}", "\t"]
        var s = String.UnicodeScalarView()
        for _ in 0..<rng.below(10) {
            if asciiOnly {
                s.append(Unicode.Scalar(UInt8(rng.range(0x20...0x7E))))
            } else if rng.below(3) == 0 {
                s.append(rng.pick(extra))
            } else {
                s.append(Unicode.Scalar(UInt8(rng.range(0x20...0x7E))))
            }
        }
        return String(s)
    }

    mutating func token() -> String {
        let first = Array("ABCxyz*".utf8)
        let rest = Array("aZ09!#$%&'*+-.^_`|~:/".utf8)
        var b = [rng.pick(first)]
        for _ in 0..<rng.below(8) { b.append(rng.pick(rest)) }
        return String(decoding: b, as: UTF8.self)
    }

    mutating func key() -> String {
        let first = Array("abz*".utf8)
        let rest = Array("az09_-.*".utf8)
        var b = [rng.pick(first)]
        for _ in 0..<rng.below(6) { b.append(rng.pick(rest)) }
        return String(decoding: b, as: UTF8.self)
    }

    mutating func bare() -> BareItem {
        switch rng.below(8) {
        case 0: return BareItem(integer: number())!
        case 1: return .decimal(DecimalValue(rawMilliUnits: number())!)
        case 2: return BareItem(string: scalarText(asciiOnly: true))!
        case 3: return BareItem(token: token())!
        case 4: return .byteSequence(Data((0..<rng.below(20)).map { _ in UInt8(truncatingIfNeeded: rng.next()) }))
        case 5: return .boolean(rng.coin())
        case 6: return .date(number())
        default: return .displayString(scalarText(asciiOnly: false))
        }
    }

    mutating func parameters() -> StructuredFieldParameters {
        var seen = Set<String>()
        var entries: [(key: String, value: BareItem)] = []
        for _ in 0..<rng.below(4) {
            let k = key()
            if seen.insert(k).inserted { entries.append((k, bare())) }
        }
        return StructuredFieldParameters(entries: entries)!
    }

    mutating func item() -> StructuredFieldItem { StructuredFieldItem(value: bare(), parameters: parameters()) }

    mutating func member() -> StructuredFieldMember {
        if rng.below(3) == 0 {
            return .innerList(InnerList(items: (0..<rng.below(4)).map { _ in item() }, parameters: parameters()))
        }
        return .item(item())
    }

    mutating func list() -> StructuredFieldList { StructuredFieldList(members: (0..<rng.below(5)).map { _ in member() }) }

    mutating func dictionary() -> StructuredFieldDictionary {
        var seen = Set<String>()
        var entries: [(key: String, value: StructuredFieldMember)] = []
        for _ in 0..<rng.below(5) {
            let k = key()
            if seen.insert(k).inserted { entries.append((k, member())) }
        }
        return StructuredFieldDictionary(entries: entries)!
    }

    /// Optional whitespace where RFC 9651 allows it around a comma.
    mutating func ows() -> String {
        String((0..<rng.below(3)).map { _ in rng.coin() ? Character(" ") : Character("\t") })
    }
}

final class PropertyTests: XCTestCase {
    private func assertCanonical(_ wire: String, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(wire.utf8.allSatisfy { (0x20...0x7E).contains($0) }, "non-ASCII output \(wire.debugDescription)", file: file, line: line)
        XCTAssertFalse(wire.hasPrefix(" ") || wire.hasSuffix(" "), "padded output \(wire.debugDescription)", file: file, line: line)
    }

    /// parse(serialize(x)) == x, serialize is stable, output is ASCII, and
    /// a non-canonical spelling (extra OWS around commas) parses to the same
    /// value. Seeded and deterministic; about 3,000 values.
    func testRoundTripsOfEdgeBiasedValues() throws {
        var gen = EdgeGenerator(rng: XorShift(seed: 0x5F_9651))
        let p = StructuredFieldParser()
        for i in 0..<1_000 {
            let item = gen.item()
            let iw = item.serialize()
            assertCanonical(iw)
            XCTAssertEqual(try p.parseItem(iw), item, "item #\(i) \(iw)")
            XCTAssertEqual(try p.parseItem("  " + iw + " ").serialize(), iw)

            let list = gen.list()
            let lw = list.serialize()
            if !lw.isEmpty { assertCanonical(lw) }
            XCTAssertEqual(try p.parseList(lw), list, "list #\(i) \(lw)")
            var loose = ""
            for (n, m) in list.members.enumerated() {
                loose += (n == 0 ? "" : gen.ows() + "," + gen.ows()) + m.serialize()
            }
            XCTAssertEqual(try p.parseList(loose).serialize(), lw, "loose list #\(i) \(loose.debugDescription)")

            let dict = gen.dictionary()
            let dw = dict.serialize()
            if !dw.isEmpty { assertCanonical(dw) }
            XCTAssertEqual(try p.parseDictionary(dw), dict, "dictionary #\(i) \(dw)")
            XCTAssertEqual(try p.parseDictionary(dw).serialize(), dw)
        }
    }

    /// Integer and decimal ranges: every in-range value round-trips, the
    /// first value past each edge is refused on the wire, and the 12.3
    /// digit decimal limit holds.
    func testNumberRangeEdges() throws {
        let p = StructuredFieldParser()
        for text in ["999999999999999", "-999999999999999", "000000000000001", "999999999999.999", "-999999999999.999", "0.000", "-0", "-0.0"] {
            let item = try p.parseItem(text)
            XCTAssertEqual(try p.parseItem(item.serialize()), item, text)
        }
        for text in ["1000000000000000", "-1000000000000000", "0000000000000001", "1000000000000.0", "9999999999999.9", "1.0000", "1.", ".1", "--1", "+1", "1e3", "@1000000000000000"] {
            XCTAssertThrowsError(try p.parseItem(text), text)
        }
        XCTAssertNil(BareItem(integer: 1_000_000_000_000_000))
        XCTAssertNil(DecimalValue(rawMilliUnits: -1_000_000_000_000_000))
        var rng = XorShift(seed: 0xD1617)
        for _ in 0..<2_000 {
            let n = rng.range(-999_999_999_999_999...999_999_999_999_999)
            XCTAssertEqual(try p.parseItem(String(n)).value, .integer(n))
            let d = DecimalValue(rawMilliUnits: n)!
            XCTAssertEqual(try p.parseItem(BareItem.decimal(d).serialize()).value, .decimal(d))
        }
    }

    /// Duplicate keys on the wire: the last value wins and the first
    /// position is kept, checked against a simple reference model.
    func testDuplicateKeysAgainstReferenceModel() throws {
        var rng = XorShift(seed: 0xD0B1E)
        let keys = ["a", "b", "c", "d"]
        for _ in 0..<500 {
            var order: [String] = []
            var latest: [String: Int] = [:]
            var parts: [String] = []
            for _ in 0..<rng.range(1...8) {
                let k = rng.pick(keys)
                let v = rng.range(-5...5)
                if latest[k] == nil { order.append(k) }
                latest[k] = v
                parts.append("\(k)=\(v)")
            }
            let d = try StructuredFieldParser().parseDictionary(parts.joined(separator: ", "))
            XCTAssertEqual(d.entries.map(\.key), order)
            for k in order {
                XCTAssertEqual(d.value(forKey: k), .item(StructuredFieldItem(value: .integer(latest[k]!))))
            }
            let item = try StructuredFieldParser().parseItem("x;" + parts.joined(separator: ";"))
            XCTAssertEqual(item.parameters.entries.map(\.key), order)
        }
    }
}

/// Codable round trip: encode, serialize, parse, decode gives the value back
/// (Doubles come back rounded to three fractional digits).
final class CodablePropertyTests: XCTestCase {
    struct Record: Codable, Equatable {
        let n: Int
        let s: String
        let flag: Bool
        let xs: [Int]
        let when: Date
        let blob: Data
        let tok: StructuredFieldToken
        let x: Double
    }

    func testCodableRoundTripOfRandomRecords() throws {
        var gen = EdgeGenerator(rng: XorShift(seed: 0xC0DAB1E))
        for i in 0..<300 {
            let x = Double(gen.rng.range(-999_999_999...999_999_999)) / 1_000
            let r = Record(
                n: gen.number(),
                s: gen.scalarText(asciiOnly: true),
                flag: gen.rng.coin(),
                xs: (0..<gen.rng.below(4)).map { _ in gen.number() },
                when: Date(timeIntervalSince1970: TimeInterval(gen.rng.range(-4_000_000_000...4_000_000_000))),
                blob: Data((0..<gen.rng.below(6)).map { _ in UInt8(truncatingIfNeeded: gen.rng.next()) }),
                tok: StructuredFieldToken(rawValue: gen.token())!,
                x: x
            )
            let wire = try StructuredFieldEncoder().encode(r).serialize()
            let back = try Record(from: StructuredFieldDecoder(dictionary: StructuredFieldParser().parseDictionary(wire)))
            XCTAssertEqual(back, r, "record #\(i) \(wire)")
        }
    }
}
