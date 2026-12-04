import Foundation

// MARK: - RFC 9651 §4.1 Serialisation

extension BareItem {
    /// The wire form of this bare item (RFC 9651 §4.1).
    public func serialize() -> String {
        switch self {
        case .integer(let i):
            return String(i)
        case .decimal(let d):
            return d.serialize()
        case .string(let s):
            return "\"" + s.escapedString() + "\""
        case .token(let t):
            return t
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
        let sign = isNegative ? "-" : ""
        let intPart = integerPart
        var frac = String(format: "%03d", fractionalPart)
        while frac.count > 1 && frac.hasSuffix("0") {
            frac = String(frac.dropLast())
        }
        return "\(sign)\(intPart).\(frac)"
    }
}

extension String {
    /// Escape `"` and `\` for use inside a quoted String (RFC 9651 §4.1.6).
    func escapedString() -> String {
        var out = ""
        for ch in self {
            switch ch {
            case "\"": out += "\\\""
            case "\\": out += "\\\\"
            default: out.append(ch)
            }
        }
        return out
    }

    /// Percent-encode for a Display String (RFC 9651 §4.1.11): a
    /// `display-string-octet` is any byte in `%x20-7E` except `"` (`%x22`)
    /// and `%` (`%x25`); every other byte is written as a lowercase
    /// `pct-encoded` (`%xx`).
    func percentEncoded() -> String {
        var out = ""
        for byte in utf8 {
            if (byte >= 0x20 && byte <= 0x7E) && byte != 0x22 && byte != 0x25 {
                out.append(Character(UnicodeScalar(byte)))
            } else {
                out += String(format: "%%%02x", byte)
            }
        }
        return out
    }
}

extension Parameters {
    /// The wire form of the parameters: `;key=value` for each entry, or
    /// `;key` when the value is `true` (RFC 9651 §4.1.1.2).
    public func serialize() -> String {
        var out = ""
        for p in entries {
            out += ";" + p.key
            if case .boolean(true) = p.value {
                // bare key, no value
            } else {
                out += "=" + p.value.serialize()
            }
        }
        return out
    }
}

extension Item {
    /// The wire form of this item (RFC 9651 §4.1.3).
    public func serialize() -> String {
        value.serialize() + parameters.serialize()
    }
}

extension Member {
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

extension List {
    /// The wire form of this list (RFC 9651 §4.1.1).
    /// An empty list serialises to the empty string (field omitted).
    public func serialize() -> String {
        members.map { $0.serialize() }.joined(separator: ", ")
    }
}

extension Dictionary {
    /// The wire form of this dictionary (RFC 9651 §4.1.2).
    /// An empty dictionary serialises to the empty string (field omitted).
    public func serialize() -> String {
        var parts: [String] = []
        for e in entries {
            switch e.value {
            case .item(let item):
                if case .boolean(true) = item.value {
                    // A boolean-true value is written as a bare key; its
                    // parameters follow the key (RFC 9651 §4.1.2).
                    parts.append(e.key + item.parameters.serialize())
                } else {
                    parts.append(e.key + "=" + item.serialize())
                }
            case .innerList(let inner):
                parts.append(e.key + "=" + inner.serialize())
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
