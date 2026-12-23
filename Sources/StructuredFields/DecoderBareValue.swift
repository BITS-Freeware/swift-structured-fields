import Foundation

// MARK: - Bare value decoding

enum BareValue {
    /// Whether `type` is one of the Foundation or library types that map to
    /// a single bare item but whose own `Decodable` conformance expects some
    /// other shape (for example `Date` reads a `Double`).
    static func isBareType<T>(_ type: T.Type) -> Bool {
        type == StructuredFieldToken.self || type == DisplayString.self || type == Decimal.self
            || type == Date.self || type == Data.self
    }

    static func integer<T: FixedWidthInteger>(_ bare: BareItem, as type: T.Type, path: String) throws -> T {
        guard case .integer(let i) = bare else {
            throw FieldCodingError("cannot decode \(type) from \(bare) at \(path)")
        }
        guard let value = T(exactly: i) else { throw FieldCodingError("integer \(i) out of \(type) range at \(path)") }
        return value
    }

    static func decode<T>(_ bare: BareItem, as type: T.Type, path: String) throws -> T {
        if type == Bool.self, case .boolean(let b) = bare {
            return b as! T
        }
        if type == String.self, case .string(let s) = bare {
            return s as! T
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
        if type == Decimal.self, case .integer(let i) = bare {
            return Decimal(i) as! T
        }
        if type == Decimal.self, case .decimal(let d) = bare {
            guard let decimal = Decimal(string: d.description, locale: Locale(identifier: "en_US_POSIX")) else {
                throw FieldCodingError("cannot decode Decimal from \(d) at \(path)")
            }
            return decimal as! T
        }
        if type == StructuredFieldToken.self, case .token(let t) = bare {
            return StructuredFieldToken(unchecked: t) as! T
        }
        if type == DisplayString.self, case .displayString(let s) = bare {
            return DisplayString(rawValue: s) as! T
        }
        throw FieldCodingError("cannot decode \(String(describing: type)) from \(bare) at \(path)")
    }
}
