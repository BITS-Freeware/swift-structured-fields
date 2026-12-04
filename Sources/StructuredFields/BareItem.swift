import Foundation

/// A bare item: one of the eight value types of RFC 9651 section 3.
///
/// - integer: an integer within plus or minus 999,999,999,999,999.
/// - decimal: an exact decimal with at most 12 integer digits and 3
///   fractional digits.
/// - string: printable ASCII only, quoted with double quotes on the wire.
/// - token: a token with its allowed characters.
/// - byteSequence: a byte sequence, base64 on the wire.
/// - boolean: true or false.
/// - date: seconds since the Unix epoch.
/// - displayString: a percent-encoded UTF-8 string on the wire.
public enum BareItem: Equatable, Hashable, Sendable {
    case integer(Int)
    case decimal(DecimalValue)
    case string(String)
    case token(String)
    case byteSequence(Data)
    case boolean(Bool)
    case date(Int)
    case displayString(String)

    /// The largest magnitude allowed for an integer bare item:
    /// 999,999,999,999,999 (15 digits).
    public static let maxIntegerMagnitude = 999_999_999_999_999

    /// Creates a validated integer bare item, or `nil` if the magnitude
    /// exceeds 999,999,999,999,999.
    public init?(integer: Int) {
        guard integer.magnitude <= UInt(BareItem.maxIntegerMagnitude) else { return nil }
        self = .integer(integer)
    }

    /// Creates a decimal bare item. The value is already bounded by
    /// `DecimalValue` (at most 12 integer digits and 3 fractional digits).
    public init(decimal: DecimalValue) {
        self = .decimal(decimal)
    }

    /// Creates a validated string bare item, or `nil` if it contains a
    /// character that is not printable ASCII (0x20...0x7E). Tab is not
    /// allowed inside a String.
    public init?(string: String) {
        guard BareItem.isPrintableASCII(string) else { return nil }
        self = .string(string)
    }

    /// Creates a validated token bare item, or `nil` if it is empty or
    /// contains a character that is not a token character.
    public init?(token: String) {
        guard !token.isEmpty, BareItem.isToken(token) else { return nil }
        self = .token(token)
    }

    /// Creates a byte-sequence bare item. Any `Data` is valid.
    public init(byteSequence: Data) {
        self = .byteSequence(byteSequence)
    }

    /// Creates a boolean bare item.
    public init(boolean: Bool) {
        self = .boolean(boolean)
    }

    /// Creates a date bare item. Any integer seconds value is valid.
    public init(date: Int) {
        self = .date(date)
    }

    /// Creates a display-string bare item. Any `String` is valid; the
    /// percent-encoding is applied on the wire.
    public init(displayString: String) {
        self = .displayString(displayString)
    }

    // MARK: - Character validation

    /// Whether every character is a printable-ASCII character allowed inside
    /// a String: 0x20...0x7E. Tab (0x09) is NOT allowed inside a String.
    public static func isPrintableASCII(_ s: String) -> Bool {
        for b in s.utf8 {
            if !(0x20...0x7E).contains(b) { return false }
        }
        return true
    }

    // MARK: Token characters (RFC 9651 3.3.4, 4.2.6; tchar from RFC 7230)

    /// Whether a byte is an ALPHA character.
    public static func isAlpha(_ b: UInt8) -> Bool {
        (0x41...0x5A).contains(b) || (0x61...0x7A).contains(b)
    }

    /// Whether a byte is a lowercase ALPHA character (lcalpha).
    public static func isLCAlpha(_ b: UInt8) -> Bool {
        (0x61...0x7A).contains(b)
    }

    /// Whether a byte is a DIGIT character.
    public static func isDigit(_ b: UInt8) -> Bool {
        (0x30...0x39).contains(b)
    }

    /// Whether a byte is a tchar (RFC 7230 3.2.6).
    public static func isTchar(_ b: UInt8) -> Bool {
        switch b {
        case 0x21, 0x23, 0x24, 0x25, 0x26, 0x27, 0x2A, 0x2B, 0x2D, 0x2E,
             0x5E, 0x5F, 0x60, 0x7C, 0x7E:
            return true
        default:
            return isDigit(b) || isAlpha(b)
        }
    }

    /// Whether a byte is a valid first character of a Token: ALPHA or "*".
    public static func isTokenFirstChar(_ b: UInt8) -> Bool {
        isAlpha(b) || b == 0x2A
    }

    /// Whether a byte is a valid character of a Token: tchar, ":" or "/".
    public static func isTokenChar(_ b: UInt8) -> Bool {
        isTchar(b) || b == 0x3A || b == 0x2F
    }

    /// Whether a string is a valid Token: non-empty, first character ALPHA or
    /// "*", and every character in tchar, ":" or "/".
    public static func isToken(_ s: String) -> Bool {
        guard let first = s.utf8.first else { return false }
        guard isTokenFirstChar(first) else { return false }
        for b in s.utf8 where !isTokenChar(b) { return false }
        return true
    }

    // MARK: Key characters (RFC 9651 3.3.4, 4.2.3.3)

    /// Whether a byte is a valid first character of a key: lcalpha or "*".
    public static func isKeyFirstChar(_ b: UInt8) -> Bool {
        isLCAlpha(b) || b == 0x2A
    }

    /// Whether a byte is a valid character of a key: lcalpha, DIGIT, "_",
    /// "-", "." or "*".
    public static func isKeyChar(_ b: UInt8) -> Bool {
        isLCAlpha(b) || isDigit(b) || b == 0x5F || b == 0x2D || b == 0x2E || b == 0x2A
    }

    /// Whether a string is a valid key: non-empty, first character lcalpha or
    /// "*", and every character in lcalpha, DIGIT, "_", "-", "." or "*".
    public static func isValidKey(_ s: String) -> Bool {
        guard let first = s.utf8.first else { return false }
        guard isKeyFirstChar(first) else { return false }
        for b in s.utf8 where !isKeyChar(b) { return false }
        return true
    }
}
