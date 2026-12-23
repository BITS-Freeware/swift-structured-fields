import Foundation

/// Errors thrown by the parser when input is not a valid structured field.
public struct StructuredFieldParseError: Error, Equatable, Sendable {
    public let message: String
    public init(_ message: String) { self.message = message }
}

/// A cursor over the bytes of a field line, used by the parser.
struct Cursor {
    let bytes: [UInt8]
    var pos: Int

    init(_ s: String) {
        self.bytes = Array(s.utf8)
        self.pos = 0
    }

    var atEnd: Bool { pos >= bytes.count }
    var current: UInt8? { atEnd ? nil : bytes[pos] }

    mutating func advance() { pos += 1 }

    /// Whether the next byte is OWS (space or tab).
    var isOWS: Bool {
        guard let b = current else { return false }
        return b == 0x20 || b == 0x09
    }

    /// Consume OWS (space/tab).
    mutating func skipOWS() {
        while isOWS { advance() }
    }

    /// Consume spaces only (0x20). A tab is not consumed, so it will fail
    /// any following guard that expects a delimiter or end-of-input.
    mutating func skipSpaces() {
        while current == 0x20 { advance() }
    }
}

/// The parser for RFC 9651 structured field values.
public struct StructuredFieldParser: Sendable {
    public init() {}

    // MARK: - Entry points

    /// Parse a single item (header_type "item").
    ///
    /// Leading and trailing whitespace around the item is spaces only; a tab
    /// at the boundary is rejected (per the conformance suite). Internal OWS
    /// (between parameters) allows spaces and tabs.
    public func parseItem(_ s: String) throws -> StructuredFieldItem {
        var c = Cursor(s)
        c.skipSpaces()
        let item = try parseItem(&c)
        c.skipSpaces()
        guard c.atEnd else { throw StructuredFieldParseError("trailing data after item") }
        return item
    }

    // MARK: - Item

    /// Parse an item: a bare value followed by optional parameters.
    /// No OWS is allowed before `;` (RFC 9651); only spaces (not tabs)
    /// are allowed after `;`.
    /// Duplicate parameter keys: last value wins, first position kept.
    func parseItem(_ c: inout Cursor) throws -> StructuredFieldItem {
        let bare = try parseBare(&c)
        let parameters = try parseParameters(&c)
        return StructuredFieldItem(value: bare, parameters: parameters)
    }

    /// Parse zero or more `;key[=value]` parameters. Duplicate keys: last
    /// value wins, first position kept. Linear in the input length.
    func parseParameters(_ c: inout Cursor) throws -> StructuredFieldParameters {
        var acc = OrderedAccumulator<BareItem>()
        while c.current == 0x3B { // ;
            c.advance()
            c.skipSpaces()
            let param = try parseParam(&c)
            acc.set(param.value, forKey: param.key)
        }
        return acc.parameters
    }

    // MARK: - Parameters

    /// Parse a single parameter: `key [ "=" item-bare ]`.
    /// A bare key (no `=`) has the value `true`.
    /// No OWS is allowed before or after `=` (RFC 9651).
    func parseParam(_ c: inout Cursor) throws -> (key: String, value: BareItem) {
        let key = try parseKey(&c)
        if c.current == 0x3D /* = */ {
            c.advance()
            let value = try parseBare(&c)
            return (key, value)
        }
        return (key, .boolean(true))
    }

    /// Parse a key: first lcalpha or "*", then lcalpha/DIGIT/_/-/./*.
    func parseKey(_ c: inout Cursor) throws -> String {
        var chars: [UInt8] = []
        guard let first = c.current, BareItem.isKeyFirstChar(first) else {
            throw StructuredFieldParseError("invalid key start")
        }
        chars.append(first)
        c.advance()
        while let b = c.current, BareItem.isKeyChar(b) {
            chars.append(b)
            c.advance()
        }
        return String(decoding: chars, as: UTF8.self)
    }

    // MARK: - Bare items

    /// Parse a bare item, disambiguated by its first character.
    func parseBare(_ c: inout Cursor) throws -> BareItem {
        guard let first = c.current else { throw StructuredFieldParseError("empty bare item") }
        switch first {
        case 0x40: return try parseDate(&c)        // @
        case 0x3A: return try parseByteSequence(&c) // :
        case 0x25: return try parseDisplayString(&c) // %
        case 0x22: return try parseString(&c)      // "
        case 0x3F: return try parseBoolean(&c)     // ?
        default:
            if BareItem.isDigit(first) || first == 0x2D /* - */ {
                return try parseNumber(&c)
            }
            return try parseToken(&c)
        }
    }

    /// Parse a date: `@` followed by an integer (seconds since epoch).
    ///
    /// The magnitude is limited to 999,999,999,999,999 (15 digits).
    func parseDate(_ c: inout Cursor) throws -> BareItem {
        c.advance() // consume @
        var negative = false
        if c.current == 0x2D /* - */ {
            negative = true
            c.advance()
        }
        var chars: [UInt8] = []
        while let b = c.current, BareItem.isDigit(b) {
            chars.append(b)
            c.advance()
        }
        guard !chars.isEmpty else { throw StructuredFieldParseError("date needs digits") }
        guard chars.count <= 15 else { throw StructuredFieldParseError("date out of range") }
        let n = Int(String(decoding: chars, as: UTF8.self)) ?? 0
        guard n <= 999_999_999_999_999 else { throw StructuredFieldParseError("date out of range") }
        return .date(negative ? -n : n)
    }

    /// Parse a byte sequence: `:` base64 `:`.
    ///
    /// The base64 is delimited by a colon on each side. Empty base64 (i.e.
    /// `::`) is a valid empty byte sequence. Padding `=` is only allowed as
    /// trailing padding (never at the start or in the middle). The standard
    /// base64 alphabet is used; base64url (`-`, `_`) is rejected.
    func parseByteSequence(_ c: inout Cursor) throws -> BareItem {
        c.advance() // consume opening :
        var chars: [UInt8] = []
        while let b = c.current, isBase64Char(b) {
            chars.append(b)
            c.advance()
        }
        guard c.current == 0x3A /* : */ else {
            throw StructuredFieldParseError("byte sequence needs closing delimiter")
        }
        c.advance() // consume closing :
        guard let data = decodeBase64(chars) else { throw StructuredFieldParseError("invalid base64") }
        return .byteSequence(data)
    }

    /// Decodes base64 whose padding may be left out in part or in whole
    /// (RFC 9651 section 4.2.7), but not be longer than it takes or stand
    /// anywhere but at the end.
    private func decodeBase64(_ text: [UInt8]) -> Data? {
        let digits = text.prefix { $0 != 0x3D }
        // A single leftover digit holds only 6 bits. Foundation before Swift 6
        // decodes it anyway, so it is refused here.
        guard digits.count % 4 != 1 else { return nil }
        let padding = (4 - digits.count % 4) % 4
        let given = text[digits.endIndex...]
        guard given.count <= padding, given.allSatisfy({ $0 == 0x3D }) else { return nil }
        return Data(base64Encoded: Data(digits + Array(repeating: 0x3D, count: padding)))
    }

    /// Parse a display string: `%` followed by percent-encoded UTF-8.
    func parseDisplayString(_ c: inout Cursor) throws -> BareItem {
        c.advance() // consume %
        guard c.current == 0x22 else {
            throw StructuredFieldParseError("display string needs opening quote")
        }
        c.advance() // consume opening "
        var out: [UInt8] = []
        while let b = c.current {
            if b == 0x22 {
                break // closing quote
            } else if b == 0x25 /* % */ {
                // percent-encoded byte
                c.advance()
                guard c.pos + 1 < c.bytes.count else {
                    throw StructuredFieldParseError("truncated percent escape")
                }
                // Capital digits are an error (RFC 9651 section 4.2.10).
                guard let hi = hexValue(c.bytes[c.pos]), let lo = hexValue(c.bytes[c.pos + 1]) else {
                    throw StructuredFieldParseError("invalid percent escape")
                }
                out.append(UInt8(hi * 16 + lo))
                c.advance(); c.advance()
            } else if isDisplayStringChar(b) {
                out.append(b)
                c.advance()
            } else {
                throw StructuredFieldParseError("invalid display string character")
            }
        }
        guard c.current == 0x22 else {
            throw StructuredFieldParseError("unterminated display string")
        }
        c.advance() // consume closing "
        // Decoding repairs what is not UTF-8, and so changes it.
        let text = String(decoding: out, as: UTF8.self)
        guard text.utf8.elementsEqual(out) else {
            throw StructuredFieldParseError("invalid UTF-8 in display string")
        }
        return .displayString(text)
    }

    /// Parse a string: a double-quoted value with printable-ASCII content.
    ///
    /// Only two escapes are allowed: an escaped double quote and an escaped
    /// backslash. Every other backslash-escape is invalid. Raw (unescaped)
    /// bytes must be printable ASCII 0x20...0x7E, excluding the quote and
    /// backslash themselves.
    func parseString(_ c: inout Cursor) throws -> BareItem {
        c.advance() // consume opening "
        var chars: [UInt8] = []
        while let b = c.current {
            if b == 0x22 {
                break // closing quote
            } else if b == 0x5C {
                c.advance()
                guard let esc = c.current, esc == 0x22 || esc == 0x5C else {
                    throw StructuredFieldParseError("invalid string escape")
                }
                chars.append(esc)
                c.advance()
            } else if (0x20...0x7E).contains(b) {
                chars.append(b)
                c.advance()
            } else {
                throw StructuredFieldParseError("string contains non-printable-ASCII")
            }
        }
        guard c.current == 0x22 else { throw StructuredFieldParseError("unterminated string") }
        c.advance() // consume closing "
        let s = String(decoding: chars, as: UTF8.self)
        guard let item = BareItem(string: s) else {
            throw StructuredFieldParseError("string contains non-printable-ASCII")
        }
        return item
    }

    /// Parse a boolean: `?1` (true) or `?0` (false).
    func parseBoolean(_ c: inout Cursor) throws -> BareItem {
        c.advance() // consume ?
        guard let b = c.current else { throw StructuredFieldParseError("invalid boolean") }
        if b == 0x31 /* 1 */ {
            c.advance()
            return .boolean(true)
        } else if b == 0x30 /* 0 */ {
            c.advance()
            return .boolean(false)
        }
        throw StructuredFieldParseError("invalid boolean")
    }

    /// Parse a number: an integer or a decimal.
    func parseNumber(_ c: inout Cursor) throws -> BareItem {
        var negative = false
        if c.current == 0x2D /* - */ {
            negative = true
            c.advance()
        }
        // Integer part.
        var intChars: [UInt8] = []
        while let b = c.current, BareItem.isDigit(b) {
            intChars.append(b)
            c.advance()
        }
        guard !intChars.isEmpty else { throw StructuredFieldParseError("number needs digits") }
        // If there is a fractional part, it is a decimal.
        if c.current == 0x2E /* . */ {
            // The limits count the digits as they are written, leading zeros
            // included (RFC 9651 section 4.2.4).
            guard intChars.count <= 12 else { throw StructuredFieldParseError("too many integer digits in decimal") }
            c.advance()
            var fracChars: [UInt8] = []
            while let b = c.current, BareItem.isDigit(b) {
                fracChars.append(b)
                c.advance()
            }
            guard !fracChars.isEmpty else { throw StructuredFieldParseError("decimal needs fractional digits") }
            guard fracChars.count <= 3 else { throw StructuredFieldParseError("too many fractional digits") }
            let intPart = Int(String(decoding: intChars, as: UTF8.self)) ?? 0
            // Pad the fractional part to three digits.
            var frac = String(decoding: fracChars, as: UTF8.self)
            while frac.count < 3 { frac.append("0") }
            let fracPart = Int(frac) ?? 0
            guard let dv = DecimalValue(integer: intPart, fractional: fracPart, negative: negative) else {
                throw StructuredFieldParseError("decimal out of range")
            }
            return .decimal(dv)
        }
        // Otherwise it is an integer.
        // RFC 9651: at most 15 digits total (leading zeros count).
        guard intChars.count <= 15 else { throw StructuredFieldParseError("integer too long") }
        let intPart = Int(String(decoding: intChars, as: UTF8.self)) ?? 0
        guard let item = BareItem(integer: negative ? -intPart : intPart) else {
            throw StructuredFieldParseError("integer out of range")
        }
        return item
    }

    /// Parse a token: first ALPHA or "*", then tchar/://.
    func parseToken(_ c: inout Cursor) throws -> BareItem {
        var chars: [UInt8] = []
        guard let first = c.current, BareItem.isTokenFirstChar(first) else {
            throw StructuredFieldParseError("invalid token start")
        }
        chars.append(first)
        c.advance()
        while let b = c.current, BareItem.isTokenChar(b) {
            chars.append(b)
            c.advance()
        }
        let s = String(decoding: chars, as: UTF8.self)
        guard let item = BareItem(token: s) else {
            throw StructuredFieldParseError("invalid token")
        }
        return item
    }

    // MARK: - Helpers

    private func hexValue(_ b: UInt8) -> Int? {
        switch b {
        case 0x30...0x39: return Int(b - 0x30)
        case 0x61...0x66: return Int(b - 0x61 + 10)
        default: return nil
        }
    }

    private func isBase64Char(_ b: UInt8) -> Bool {
        switch b {
        case 0x41...0x5A, 0x61...0x7A, 0x30...0x39, 0x2B, 0x2F, 0x3D:
            return true
        default:
            return false
        }
    }

    /// A display string's unescaped content is any printable-ASCII byte
    /// (0x20...0x7E) other than the double quote (the delimiter) and the
    /// percent sign (the escape introducer), both handled by the caller.
    /// Tab and other control bytes are not allowed.
    private func isDisplayStringChar(_ b: UInt8) -> Bool {
        return (0x20...0x7E).contains(b)
    }
}
