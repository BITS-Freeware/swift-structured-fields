import Foundation

/// An exact decimal number, as RFC 9651 defines it for a Decimal bare item:
/// at most 12 integer digits and at most 3 fractional digits.
///
/// The value is kept exactly, not as a `Double`. It is stored as an integer
/// count of milli-units, so the real value is `rawValue / 1000`. For example
/// `123.456` is `123456` and `-0.5` is `-500`.
///
/// The bound `abs(rawValue) <= 999_999_999_999_999` is exactly the statement
/// "at most 12 integer digits and 3 fractional digits": the integer part is
/// `abs(rawValue) / 1000`, which then has at most 12 digits.
public struct DecimalValue: Equatable, Hashable, Sendable, CustomStringConvertible {
    /// The value in milli-units. `abs(rawValue) <= 999_999_999_999_999`.
    public let rawValue: Int

    /// The largest magnitude allowed: 999,999,999,999,999 (12 integer digits,
    /// 3 fractional digits).
    public static let maxMagnitude = 999_999_999_999_999

    /// Creates a decimal from its integer and fractional parts, or `nil` if
    /// either part is out of range.
    ///
    /// - Parameters:
    ///   - integer: the integer part, `0...999_999_999_999`.
    ///   - fractional: the fractional part as an integer, `0...999`.
    ///   - negative: whether the value is negative.
    public init?(integer: Int, fractional: Int, negative: Bool) {
        guard (0...999_999_999_999).contains(integer) else { return nil }
        guard (0...999).contains(fractional) else { return nil }
        let magnitude = integer * 1_000 + fractional
        self.rawValue = negative ? -magnitude : magnitude
    }

    /// Creates a decimal from its exact milli-unit value, or `nil` if the
    /// magnitude exceeds the 12-integer-digit / 3-fractional-digit bound.
    public init?(rawMilliUnits: Int) {
        guard rawMilliUnits.magnitude <= UInt(DecimalValue.maxMagnitude) else { return nil }
        self.rawValue = rawMilliUnits
    }

    /// The integer part, without its sign.
    public var integerPart: Int { abs(rawValue) / 1_000 }

    /// The fractional part as an integer, `0...999`.
    public var fractionalPart: Int { abs(rawValue) % 1_000 }

    /// Whether the value is negative (zero is not negative).
    public var isNegative: Bool { rawValue < 0 }

    /// Creates a decimal from a Foundation `Decimal`, or `nil` if the value
    /// cannot be represented exactly in milli-units (i.e. it has more than
    /// three fractional digits) or its magnitude exceeds the bound.
    ///
    /// This Foundation's `Decimal` exposes only `description` and
    /// `exponent`, so the conversion parses the canonical `description`
    /// (optional `-`, integer part, optional `.` and fractional digits)
    /// exactly, rather than truncating a fractional milli-unit.
    public init?(decimal: Decimal) {
        // This Foundation's `Decimal` exposes only `description` and
        // `exponent`, not the `NSDecimal` mantissa. `description` is the
        // canonical decimal form (optional `-`, integer part, optional
        // `.` and fractional digits), so parse it exactly.
        let s = decimal.description
        var body = s
        var negative = false
        if body.hasPrefix("-") {
            negative = true
            body.removeFirst()
        }
        let parts = body.split(separator: ".", maxSplits: 1, omittingEmptySubsequences: false)
        guard parts.count <= 2 else { return nil }
        let intStr = parts[0]
        let fracStr = parts.count == 2 ? parts[1] : ""
        guard let integer = Int(intStr), integer >= 0 else { return nil }
        guard (0...999_999_999_999).contains(integer) else { return nil }
        // More than three fractional digits cannot be represented exactly.
        guard fracStr.count <= 3 else { return nil }
        let fractional = Int(fracStr.padding(toLength: 3, withPad: "0", startingAt: 0)) ?? 0
        guard (0...999).contains(fractional) else { return nil }
        let magnitude = integer * 1_000 + fractional
        guard magnitude <= DecimalValue.maxMagnitude else { return nil }
        self.rawValue = negative ? -magnitude : magnitude
    }

    /// The value as a `Double`. Lossy: for exactness use `rawValue` or
    /// `description`. Provided for convenience and tests only.
    public var doubleValue: Double { Double(rawValue) / 1_000 }

    /// The canonical decimal form: the integer part, a `.` and exactly three
    /// fractional digits, with a leading `-` when negative. For example
    /// `123.456`, `-0.500`, `0.001`.
    public var description: String {
        let sign = isNegative ? "-" : ""
        let frac = String(format: "%03d", fractionalPart)
        return "\(sign)\(integerPart).\(frac)"
    }
}
