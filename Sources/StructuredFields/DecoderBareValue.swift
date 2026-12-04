import Foundation

// MARK: - Bare value decoding

enum BareValue {
    /// Whether `type` is one of the Foundation or library types that map to
    /// a single bare item but whose own `Decodable` conformance expects some
    /// other shape (for example `Date` reads a `Double`).
    static func isBareType<T>(_ type: T.Type) -> Bool {
        type == Token.self || type == DisplayString.self || type == Decimal.self
            || type == Date.self || type == Data.self
    }

    static func decode<T>(_ bare: BareItem, as type: T.Type, path: String) throws -> T {
        if type == Bool.self, case .boolean(let b) = bare {
            return b as! T
        }
        if type == String.self, case .string(let s) = bare {
            return s as! T
        }
        if type == Int.self, case .integer(let i) = bare {
            return i as! T
        }
        if type == Int8.self, case .integer(let i) = bare {
            guard let v = Int8(exactly: i) else { throw FieldCodingError("integer \(i) out of Int8 range at \(path)") }
            return v as! T
        }
        if type == Int16.self, case .integer(let i) = bare {
            guard let v = Int16(exactly: i) else { throw FieldCodingError("integer \(i) out of Int16 range at \(path)") }
            return v as! T
        }
        if type == Int32.self, case .integer(let i) = bare {
            guard let v = Int32(exactly: i) else { throw FieldCodingError("integer \(i) out of Int32 range at \(path)") }
            return v as! T
        }
        if type == Int64.self, case .integer(let i) = bare {
            guard let v = Int64(exactly: i) else { throw FieldCodingError("integer \(i) out of Int64 range at \(path)") }
            return v as! T
        }
        if type == UInt.self, case .integer(let i) = bare {
            guard let v = UInt(exactly: i) else { throw FieldCodingError("integer \(i) out of UInt range at \(path)") }
            return v as! T
        }
        if type == UInt8.self, case .integer(let i) = bare {
            guard let v = UInt8(exactly: i) else { throw FieldCodingError("integer \(i) out of UInt8 range at \(path)") }
            return v as! T
        }
        if type == UInt16.self, case .integer(let i) = bare {
            guard let v = UInt16(exactly: i) else { throw FieldCodingError("integer \(i) out of UInt16 range at \(path)") }
            return v as! T
        }
        if type == UInt32.self, case .integer(let i) = bare {
            guard let v = UInt32(exactly: i) else { throw FieldCodingError("integer \(i) out of UInt32 range at \(path)") }
            return v as! T
        }
        if type == UInt64.self, case .integer(let i) = bare {
            guard let v = UInt64(exactly: i) else { throw FieldCodingError("integer \(i) out of UInt64 range at \(path)") }
            return v as! T
        }
        if type == Double.self {
            switch bare {
            case .decimal(let d): return d.doubleValue as! T
            case .integer(let i): return Double(i) as! T
            default: break
            }
        }
        if type == Float.self {
            switch bare {
            case .decimal(let d): return Float(d.doubleValue) as! T
            case .integer(let i): return Float(i) as! T
            default: break
            }
        }
        if type == Date.self, case .date(let seconds) = bare {
            return Date(timeIntervalSince1970: TimeInterval(seconds)) as! T
        }
        if type == Data.self, case .byteSequence(let data) = bare {
            return data as! T
        }
        if type == Decimal.self, case .decimal(let d) = bare {
            guard let decimal = Decimal(string: d.description, locale: Locale(identifier: "en_US_POSIX")) else {
                throw FieldCodingError("cannot decode Decimal from \(d) at \(path)")
            }
            return decimal as! T
        }
        if type == Token.self, case .token(let t) = bare {
            return Token(unchecked: t) as! T
        }
        if type == DisplayString.self, case .displayString(let s) = bare {
            return DisplayString(rawValue: s) as! T
        }
        throw FieldCodingError("cannot decode \(String(describing: type)) from \(bare) at \(path)")
    }
}

// MARK: - Coding key for array indices

struct AnyCodingKey: CodingKey {
    let index: Int
    var intValue: Int? { index }
    var stringValue: String { "\(index)" }
    init(index: Int) { self.index = index }
    init?(intValue: Int) { self.init(index: intValue) }
    init?(stringValue: String) {
        guard let i = Int(stringValue) else { return nil }
        self.init(index: i)
    }
}
