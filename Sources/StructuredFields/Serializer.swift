import Foundation

// Serializing (RFC 9651 section 4.1).
//
// The cases of `BareItem` and `replacingValue(_:forKey:)` take values that have
// no wire form, such as a String that is not ASCII. `serialize()` cannot fail
// and does not check for them, but leaves out control characters, so that no
// value can end a header line and start another. `serializeChecked()` throws.

extension BareItem {
    /// The wire form of this bare item (RFC 9651 section 4.1.3.1). See
    /// `serializeChecked()` for values that may not have one.
    public func serialize() -> String {
        switch self {
        case .integer(let i):
            return String(i)
        case .decimal(let d):
            return d.serialize()
        case .string(let s):
            return "\"" + s.withoutControls.escapedString() + "\""
        case .token(let t):
            return t.withoutControls
        case .byteSequence(let data):
            return ":" + data.base64EncodedString() + ":"
        case .boolean(let b):
            return b ? "?1" : "?0"
        case .date(let d):
            return "@" + String(d)
        case .displayString(let s):
            return "%\"" + s.percentEncoded() + "\""
        }
    }
}

extension DecimalValue {
    /// The canonical wire form: integer part, a `.` and the fractional part
    /// with trailing zeros stripped (at least one fractional digit kept).
    /// For example `123.456`, `-0.5`, `10.0`, `0.0`.
    public func serialize() -> String {
        var digits = String(fractionalPart + 1000).dropFirst()
        while digits.count > 1, digits.last == "0" { digits.removeLast() }
        return "\(isNegative ? "-" : "")\(integerPart).\(digits)"
    }
}

extension String {
    /// Escape `"` and `\` for use inside a quoted String (RFC 9651 §4.1.6).
    func escapedString() -> String {
        // By scalar: a combining mark after a quote is part of its Character.
        var out = String.UnicodeScalarView()
        for scalar in unicodeScalars {
            if scalar == "\"" || scalar == "\\" { out.append("\\") }
            out.append(scalar)
        }
        return String(out)
    }

    /// This text without control characters.
    var withoutControls: String {
        func isControl(_ byte: UInt8) -> Bool { byte < 0x20 || byte == 0x7F }
        guard utf8.contains(where: isControl) else { return self }
        return String(decoding: utf8.filter { !isControl($0) }, as: UTF8.self)
    }

    /// Percent-encode for a Display String (RFC 9651 section 4.1.11): a byte
    /// in `%x20-7E` except `"` and `%` stands for itself, and every other one
    /// is `%` with two lowercase hexadecimal digits.
    func percentEncoded() -> String {
        let digits = Array("0123456789abcdef".utf8)
        var out: [UInt8] = []
        for byte in utf8 {
            if (0x20...0x7E).contains(byte) && byte != 0x22 && byte != 0x25 {
                out.append(byte)
            } else {
                out += [0x25, digits[Int(byte >> 4)], digits[Int(byte & 0xF)]]
            }
        }
        return String(decoding: out, as: UTF8.self)
    }
}

extension StructuredFieldParameters {
    /// The wire form of the parameters: `;key=value` for each entry, or
    /// `;key` when the value is `true` (RFC 9651 §4.1.1.2).
    public func serialize() -> String {
        var out = ""
        for p in entries {
            out += ";" + p.key.withoutControls
            if case .boolean(true) = p.value {
                // bare key, no value
            } else {
                out += "=" + p.value.serialize()
            }
        }
        return out
    }
}

extension StructuredFieldItem {
    /// The wire form of this item (RFC 9651 §4.1.3).
    public func serialize() -> String {
        value.serialize() + parameters.serialize()
    }
}

extension StructuredFieldMember {
    /// The wire form of this list/dictionary member.
    public func serialize() -> String {
        switch self {
        case .item(let item):
            return item.serialize()
        case .innerList(let inner):
            return inner.serialize()
        }
    }
}

extension InnerList {
    /// The wire form of this inner list: `(a b)` with parameters after `)`.
    public func serialize() -> String {
        let items = self.items.map { $0.serialize() }.joined(separator: " ")
        return "(" + items + ")" + parameters.serialize()
    }
}

extension StructuredFieldList {
    /// The wire form of this list (RFC 9651 §4.1.1).
    /// An empty list serializes to the empty string (field omitted).
    public func serialize() -> String {
        members.map { $0.serialize() }.joined(separator: ", ")
    }
}

extension StructuredFieldDictionary {
    /// The wire form of this dictionary (RFC 9651 §4.1.2).
    /// An empty dictionary serializes to the empty string (field omitted).
    public func serialize() -> String {
        var parts: [String] = []
        for e in entries {
            let key = e.key.withoutControls
            switch e.value {
            case .item(let item):
                if case .boolean(true) = item.value {
                    // A boolean-true value is written as a bare key; its
                    // parameters follow the key (RFC 9651 §4.1.2).
                    parts.append(key + item.parameters.serialize())
                } else {
                    parts.append(key + "=" + item.serialize())
                }
            case .innerList(let inner):
                parts.append(key + "=" + inner.serialize())
            }
        }
        return parts.joined(separator: ", ")
    }
}

extension StructuredFieldEncoder.Node {
    /// The wire form of this node (RFC 9651 §4.1).
    public func serialize() -> String {
        switch self {
        case .bare(let b): return b.serialize()
        case .item(let i): return i.serialize()
        case .list(let l): return l.serialize()
        case .innerList(let il): return il.serialize()
        case .dictionary(let d): return d.serialize()
        }
    }
}
