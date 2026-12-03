import Foundation
import StructuredFields

/// The real conformance driver.
///
/// M2 implements parsing for `header_type == "item"` cases (bare items and
/// parameters). List and dictionary parsing arrive in M3, and serialisation
/// in M4; those cases still throw `notImplemented` and stay tolerated via
/// `expected-to-fail.json`.
public struct RealDriver: ConformanceDriver {
    public init() {}

    public func parse(_ c: ConformanceCase) throws -> ConformanceValue {
        guard c.headerType == .item else {
            throw ConformanceDriverError.notImplemented
        }
        let input = (c.raw ?? []).joined(separator: ", ")
        let item = try Parser().parseItem(input)
        return ConformanceValue(item: item)
    }

    public func serialize(_ c: ConformanceCase) throws -> [String] {
        throw ConformanceDriverError.notImplemented
    }
}

// MARK: - Mapping the library model to the suite's value tree

extension ConformanceValue {
    /// Build the suite's value tree from a parsed `Item`.
    init(item: Item) {
        let params = item.parameters.entries.map {
            ConformanceParam(key: $0.key, value: ConformanceValue(bare: $0.value))
        }
        self = .item(ConformanceValue(bare: item.value), params)
    }

    /// Build the suite's value tree from a bare item.
    init(bare: BareItem) {
        switch bare {
        case .integer(let i):
            self = .number(Double(i))
        case .decimal(let d):
            self = .number(d.doubleValue)
        case .string(let s):
            self = .string(s)
        case .token(let t):
            self = .token(t)
        case .byteSequence(let data):
            self = .binary(Base32.encode(data))
        case .boolean(let b):
            self = .boolean(b)
        case .date(let d):
            self = .date(d)
        case .displayString(let s):
            self = .displayString(s)
        }
    }
}

// MARK: - Base32 (RFC 4648)

/// Encodes bytes as standard base32 (RFC 4648), the form the conformance
/// suite uses for byte-sequence `expected` values.
enum Base32 {
    static let alphabet = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZ234567")

    static func encode(_ data: Data) -> String {
        let bytes = [UInt8](data)
        var out = ""
        var value = 0
        var bits = 0
        for byte in bytes {
            value = (value << 8) | Int(byte)
            bits += 8
            while bits >= 5 {
                bits -= 5
                out.append(alphabet[(value >> bits) & 31])
            }
        }
        if bits > 0 {
            let shifted = value << (5 - bits)
            out.append(alphabet[shifted & 31])
        }
        while out.count % 8 != 0 {
            out.append("=")
        }
        return out
    }
}
