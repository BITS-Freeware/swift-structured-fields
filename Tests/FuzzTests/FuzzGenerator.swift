import Foundation
import StructuredFields

/// A deterministic SplitMix64 RNG so the fuzz checks are reproducible.
struct SplitMix64: RandomNumberGenerator {
    private var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
}

/// A seeded generator of random RFC 9651 structures.
///
/// Inner lists contain only items (bare values with parameters); they cannot
/// nest inside each other, so the only nesting is list/dictionary member ->
/// inner list -> item.
struct FuzzGenerator {
    var rng: SplitMix64

    init(seed: UInt64) {
        rng = SplitMix64(seed: seed)
    }

    mutating func int(_ range: ClosedRange<Int>) -> Int {
        Int.random(in: range, using: &rng)
    }

    mutating func bool() -> Bool {
        Bool.random(using: &rng)
    }

    mutating func choice<T>(_ array: [T]) -> T {
        array[int(0...array.count - 1)]
    }

    // MARK: - Bare items

    /// A random bare item of a random type.
    mutating func bareItem() -> BareItem {
        switch int(0...7) {
        case 0:
            return .integer(int(-999_999_999_999_999...999_999_999_999_999))
        case 1:
            return .decimal(DecimalValue(rawMilliUnits: int(-999_999_999_999_999...999_999_999_999_999))!)
        case 2:
            return .string(stringBare())
        case 3:
            return .token(tokenBare())
        case 4:
            return .byteSequence(Data((0..<int(0...12)).map { _ in UInt8.random(in: 0...255, using: &rng) }))
        case 5:
            return .boolean(bool())
        case 6:
            return .date(int(-1_000_000_000...1_000_000_000))
        default:
            return .displayString(displayStringBare())
        }
    }

    /// A random String bare item: printable ASCII only (0x20...0x7E),
    /// including `"` and `\` to exercise escaping.
    mutating func stringBare() -> String {
        let n = int(0...10)
        var bytes: [UInt8] = []
        for _ in 0..<n {
            bytes.append(UInt8.random(in: 0x20...0x7E, using: &rng))
        }
        if n > 0 && bool() {
            bytes.append(choice([0x22, 0x5C])) // " or \
        }
        return String(decoding: bytes, as: UTF8.self)
    }

    /// A random Token bare item: first ALPHA or "*", rest tchar, ":" or "/".
    mutating func tokenBare() -> String {
        var bytes: [UInt8] = [UInt8.random(in: 0x41...0x5A, using: &rng)]
        for _ in 0..<int(0...7) {
            bytes.append(choice(Self.tokenChars))
        }
        return String(decoding: bytes, as: UTF8.self)
    }

    /// A random Display String bare item: any UTF-8 string, including
    /// control characters, `"` and `%` to exercise percent-encoding.
    mutating func displayStringBare() -> String {
        let n = int(0...10)
        var bytes: [UInt8] = []
        for _ in 0..<n {
            bytes.append(UInt8.random(in: 0...255, using: &rng))
        }
        if n > 0 && bool() {
            bytes.append(choice([0x22, 0x25])) // " or %
        }
        return String(decoding: bytes, as: UTF8.self)
    }

    // MARK: - Parameters, items, members

    /// A random parameter collection: 0...3 entries with unique keys.
    mutating func parameters() -> StructuredFieldParameters {
        var keys = Array(Self.paramKeys.shuffled(using: &rng))
        let n = int(0...min(3, keys.count))
        keys.removeSubrange(n..<keys.count)
        return StructuredFieldParameters(entries: keys.map { ($0, bareItem()) })!
    }

    /// A random item: a bare value with optional parameters.
    mutating func item() -> StructuredFieldItem {
        StructuredFieldItem(value: bareItem(), parameters: parameters())
    }

    /// A random inner list: 0...3 items with optional parameters.
    mutating func innerList() -> InnerList {
        let n = int(0...3)
        var items: [StructuredFieldItem] = []
        for _ in 0..<n {
            items.append(item())
        }
        return InnerList(items: items, parameters: parameters())
    }

    /// A random member: an item or an inner list.
    mutating func member() -> StructuredFieldMember {
        bool() ? .innerList(innerList()) : .item(item())
    }

    // MARK: - Top-level shapes

    /// A random list: 0...4 members.
    mutating func list() -> StructuredFieldList {
        let n = int(0...4)
        return StructuredFieldList(members: (0..<n).map { _ in member() })
    }

    /// A random dictionary: 0...4 entries with unique keys.
    mutating func dictionary() -> StructuredFieldDictionary {
        var keys = Array(Self.dictKeys.shuffled(using: &rng))
        let n = int(0...min(4, keys.count))
        keys.removeSubrange(n..<keys.count)
        return StructuredFieldDictionary(entries: keys.map { ($0, member()) })!
    }
}

/// Keys used for random parameters (all valid, distinct).
extension FuzzGenerator {
    static let paramKeys = ["a", "b", "c1", "d-e", "f.g", "h_i", "*j"]
}

/// Keys used for random dictionary entries (all valid, distinct).
extension FuzzGenerator {
    static let dictKeys = ["alpha", "beta", "gamma-1", "delta_2", "eps.3", "zeta"]
}

/// tchar characters plus ":" and "/" for random tokens.
extension FuzzGenerator {
    static let tokenChars: [UInt8] = [
        0x21, 0x23, 0x24, 0x25, 0x26, 0x27, 0x2A, 0x2B, 0x2D, 0x2E,
        0x5E, 0x5F, 0x60, 0x7C, 0x7E, 0x3A, 0x2F,
        0x30, 0x31, 0x32, 0x41, 0x42, 0x61, 0x62,
    ]
}
