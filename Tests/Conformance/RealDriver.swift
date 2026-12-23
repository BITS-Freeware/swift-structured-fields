import Foundation
import StructuredFields

/// The real conformance driver.
///
/// M2 implements parsing for `header_type == "item"` cases (bare items and
/// parameters). M3 adds list and dictionary parsing. M4 adds serialisation
/// and the round-trip check: `serialize` turns a serialisation case's
/// `expected` value into field lines, and `roundTrip` parses a parse case's
/// `raw` lines and re-serialises them.
public struct RealDriver: ConformanceDriver {
    public init() {}

    public func parse(_ c: ConformanceCase) throws -> ConformanceValue {
        let input = (c.raw ?? []).joined(separator: ", ")
        switch c.headerType {
        case .item:
            let item = try StructuredFieldParser().parseItem(input)
            return ConformanceValue(item: item)
        case .list:
            let list = try StructuredFieldParser().parseList(input)
            return ConformanceValue(list: list)
        case .dictionary:
            let dict = try StructuredFieldParser().parseDictionary(input)
            return ConformanceValue(dictionary: dict)
        }
    }

    public func serialize(_ c: ConformanceCase) throws -> [String] {
        try serializeValue(c.expected, headerType: c.headerType)
    }

    /// Parse the case's `raw` field lines into the library model and
    /// serialise the result back to field lines. Parsing into the library
    /// model (rather than the suite's value tree) keeps the exact
    /// `DecimalValue` milli-units, so the round-trip is lossless.
    public func roundTrip(_ c: ConformanceCase) throws -> [String] {
        let input = (c.raw ?? []).joined(separator: ", ")
        switch c.headerType {
        case .item:
            let s = try StructuredFieldParser().parseItem(input).serialize()
            return s.isEmpty ? [] : [s]
        case .list:
            let s = try StructuredFieldParser().parseList(input).serialize()
            return s.isEmpty ? [] : [s]
        case .dictionary:
            let s = try StructuredFieldParser().parseDictionary(input).serialize()
            return s.isEmpty ? [] : [s]
        }
    }

    public func serializeValue(_ v: ConformanceValue, headerType: HeaderType) throws -> [String] {
        switch headerType {
        case .item:
            guard case .item(let bare, let params) = v else {
                throw ConformanceDriverError.notImplemented
            }
            let bareItem = try bare.toBareItem()
            let paramEntries = try params.map {
                (key: $0.key, value: try $0.value.toBareItem())
            }
            guard let parameters = StructuredFieldParameters(entries: paramEntries) else {
                throw ConformanceDriverError.notImplemented
            }
            let item = StructuredFieldItem(value: bareItem, parameters: parameters)
            let s = item.serialize()
            return s.isEmpty ? [] : [s]
        case .list:
            guard case .list(let members) = v else {
                throw ConformanceDriverError.notImplemented
            }
            let list = try StructuredFieldList(members: members.map { try $0.toMember() })
            let s = list.serialize()
            return s.isEmpty ? [] : [s]
        case .dictionary:
            guard case .dictionary(let pairs) = v else {
                throw ConformanceDriverError.notImplemented
            }
            let entries = try pairs.map {
                (key: $0.key, value: try $0.item.toMember())
            }
            guard let dict = StructuredFieldDictionary(entries: entries) else {
                throw ConformanceDriverError.notImplemented
            }
            let s = dict.serialize()
            return s.isEmpty ? [] : [s]
        }
    }
}

// MARK: - Mapping the library model to the suite's value tree

extension ConformanceValue {
    /// Build the suite's value tree from a parsed `StructuredFieldItem`.
    init(item: StructuredFieldItem) {
        let params = item.parameters.entries.map {
            ConformanceParam(key: $0.key, value: ConformanceValue(bare: $0.value))
        }
        self = .item(ConformanceValue(bare: item.value), params)
    }

    /// Build the suite's value tree from a parsed `StructuredFieldList`.
    init(list: StructuredFieldList) {
        self = .list(list.members.map { ConformanceValue(member: $0) })
    }

    /// Build the suite's value tree from a parsed `StructuredFieldDictionary`.
    init(dictionary: StructuredFieldDictionary) {
        self = .dictionary(dictionary.entries.map {
            ConformancePair(key: $0.key, item: ConformanceValue(member: $0.value))
        })
    }

    /// Build the suite's value tree from a list/dictionary `StructuredFieldMember`.
    ///
    /// An item member is `[value, params]`. An inner-list member is an item
    /// whose value is a list: `[[item, ...], params]`.
    init(member: StructuredFieldMember) {
        switch member {
        case .item(let item):
            self = ConformanceValue(item: item)
        case .innerList(let inner):
            let params = inner.parameters.entries.map {
                ConformanceParam(key: $0.key, value: ConformanceValue(bare: $0.value))
            }
            self = .item(.list(inner.items.map { ConformanceValue(item: $0) }), params)
        }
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

// MARK: - Converting the suite's value tree to library types

extension ConformanceValue {
    /// Convert a bare value to a `BareItem`, throwing if the value is
    /// out of range or invalid for the library.
    func toBareItem() throws -> BareItem {
        switch self {
        case .number(let d):
            return try d.toBareNumber()
        case .string(let s):
            guard let item = BareItem(string: s) else {
                throw ConformanceDriverError.notImplemented
            }
            return item
        case .boolean(let b):
            return BareItem(boolean: b)
        case .token(let t):
            guard let item = BareItem(token: t) else {
                throw ConformanceDriverError.notImplemented
            }
            return item
        case .binary(let b32):
            guard let data = Base32.decode(b32) else {
                throw ConformanceDriverError.notImplemented
            }
            return BareItem(byteSequence: data)
        case .date(let d):
            return BareItem(date: d)
        case .displayString(let s):
            return BareItem(displayString: s)
        case .item, .list, .dictionary:
            throw ConformanceDriverError.notImplemented
        }
    }

    /// Convert a list/dictionary member (an `.item` in the suite tree) to a
    /// library `StructuredFieldMember`. An item whose bare value is a `.list` becomes an
    /// `InnerList`.
    func toMember() throws -> StructuredFieldMember {
        guard case .item(let bare, let params) = self else {
            throw ConformanceDriverError.notImplemented
        }
        let paramEntries = try params.map {
            (key: $0.key, value: try $0.value.toBareItem())
        }
        let paramList = StructuredFieldParameters(entries: paramEntries) ?? StructuredFieldParameters()
        if case .list(let items) = bare {
            let innerItems = try items.map { try $0.toItem() }
            return .innerList(InnerList(items: innerItems, parameters: paramList))
        } else {
            let bareItem = try bare.toBareItem()
            return .item(StructuredFieldItem(value: bareItem, parameters: paramList))
        }
    }

    /// Convert an item (an `.item` in the suite tree) to a library `StructuredFieldItem`.
    func toItem() throws -> StructuredFieldItem {
        guard case .item(let bare, let params) = self else {
            throw ConformanceDriverError.notImplemented
        }
        let paramEntries = try params.map {
            (key: $0.key, value: try $0.value.toBareItem())
        }
        let paramList = StructuredFieldParameters(entries: paramEntries) ?? StructuredFieldParameters()
        let bareItem = try bare.toBareItem()
        return StructuredFieldItem(value: bareItem, parameters: paramList)
    }
}

extension Double {
    /// Convert a JSON number to a `BareItem` (integer or decimal), throwing
    /// if the value is out of range.
    ///
    /// The value is interpreted as its written decimal digits (via
    /// `String(describing:)`), not as the binary double, so that
    /// round-half-even rounding is exact.
    func toBareNumber() throws -> BareItem {
        let s = String(describing: self)
        if self == floor(self) {
            let i = Int(s) ?? Int.max
            guard let item = BareItem(integer: i) else {
                throw ConformanceDriverError.notImplemented
            }
            return item
        }
        // Decimal: parse the written digits and round to milli-units.
        // The milli-unit value is intPart*1000 + round(fracPart*1000 / 10^len).
        // Compute the fractional part separately to avoid overflow.
        var str = s
        var negative = false
        if str.hasPrefix("-") {
            negative = true
            str = String(str.dropFirst())
        }
        let parts = str.split(separator: ".", omittingEmptySubsequences: false)
        let intPart = Int(parts[0]) ?? 0
        let fracPart = parts.count > 1 ? parts[1] : ""
        let len = fracPart.count
        var pow10 = 1
        for _ in 0..<len { pow10 *= 10 }
        // Integer milli-units part (always fits: intPart <= 999_999_999_999)
        let intMilli = intPart * 1000
        // Fractional part: round(fracPart * 1000 / 10^len)
        let b = (Int(fracPart) ?? 0) * 1000
        let d = pow10
        let q2 = b / d
        let r2 = b % d
        let twoR2 = 2 * r2
        let fracMilli: Int
        if twoR2 < d {
            fracMilli = q2
        } else if twoR2 > d {
            fracMilli = q2 + 1
        } else {
            fracMilli = (q2 % 2 == 0) ? q2 : q2 + 1
        }
        let milliUnits = intMilli + fracMilli
        let signedMilli = negative ? -milliUnits : milliUnits
        guard let dec = DecimalValue(rawMilliUnits: signedMilli) else {
            throw ConformanceDriverError.notImplemented
        }
        return BareItem(decimal: dec)
    }
}

// MARK: - Base32 decode (RFC 4648)

extension Base32 {
    static func decode(_ s: String) -> Data? {
        let alphabet = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZ234567")
        let lookup: [Character: Int] = {
            var d: [Character: Int] = [:]
            for (i, c) in alphabet.enumerated() { d[c] = i }
            return d
        }()
        var cleaned = ""
        for c in s {
            if c == "=" { break }
            cleaned.append(c)
        }
        var value = 0
        var bits = 0
        var out = [UInt8]()
        for c in cleaned {
            guard let v = lookup[c] else { return nil }
            value = (value << 5) | v
            bits += 5
            if bits >= 8 {
                bits -= 8
                out.append(UInt8((value >> bits) & 0xFF))
            }
        }
        return Data(out)
    }
}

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
