import Foundation

/// Errors thrown by the parser when input is not a valid structured field.
public struct ParseError: Error, Equatable {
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

    /// The remaining bytes as a String.
    var rest: String { String(decoding: Array(bytes[pos...]), as: UTF8.self) }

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
///
/// M2 implements item parsing (bare items and parameters). List and
/// dictionary parsing are added in M3.
public struct Parser: Sendable {
    public init() {}

    // MARK: - Entry points

    /// Parse a single item (header_type "item").
    ///
    /// Leading and trailing whitespace around the item is spaces only; a tab
    /// at the boundary is rejected (per the conformance suite). Internal OWS
    /// (between parameters) allows spaces and tabs.
    public func parseItem(_ s: String) throws -> Item {
        var c = Cursor(s)
        c.skipSpaces()
        let item = try parseItem(&c)
        c.skipSpaces()
        guard c.atEnd else { throw ParseError("trailing data after item") }
        return item
    }

    // MARK: - Item

    /// Parse an item: a bare value followed by optional parameters.
    /// No OWS is allowed before `;` (RFC 9651); only spaces (not tabs)
    /// are allowed after `;`.
    /// Duplicate parameter keys: last value wins, first position kept.
    private func parseItem(_ c: inout Cursor) throws -> Item {
        let bare = try parseBare(&c)
        var params: [(key: String, value: BareItem)] = []
        while c.current == 0x3B { // ;
            c.advance()
            c.skipSpaces()
            let param = try parseParam(&c)
            if let i = params.firstIndex(where: { $0.key == param.key }) {
                params[i] = param
            } else {
                params.append(param)
            }
        }
        guard let parameters = Parameters(entries: params) else {
            throw ParseError("invalid parameter key")
        }
        return Item(value: bare, parameters: parameters)
    }

    // MARK: - Parameters

    /// Parse a single parameter: `key [ "=" item-bare ]`.
    /// A bare key (no `=`) has the value `true`.
    /// No OWS is allowed before or after `=` (RFC 9651).
    private func parseParam(_ c: inout Cursor) throws -> (key: String, value: BareItem) {
        let key = try parseKey(&c)
        if c.current == 0x3D /* = */ {
            c.advance()
            let value = try parseBare(&c)
            return (key, value)
        }
        return (key, .boolean(true))
    }

    /// Parse a key: first lcalpha or "*", then lcalpha/DIGIT/_/-/./*.
    private func parseKey(_ c: inout Cursor) throws -> String {
        var chars: [UInt8] = []
        guard let first = c.current, BareItem.isKeyFirstChar(first) else {
            throw ParseError("invalid key start")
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
    private func parseBare(_ c: inout Cursor) throws -> BareItem {
        guard let first = c.current else { throw ParseError("empty bare item") }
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
    private func parseDate(_ c: inout Cursor) throws -> BareItem {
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
        guard !chars.isEmpty else { throw ParseError("date needs digits") }
        guard chars.count <= 15 else { throw ParseError("date out of range") }
        let n = Int(String(decoding: chars, as: UTF8.self)) ?? 0
        guard n <= 999_999_999_999_999 else { throw ParseError("date out of range") }
        return .date(negative ? -n : n)
    }

    /// Parse a byte sequence: `:` base64 `:`.
    ///
    /// The base64 is delimited by a colon on each side. Empty base64 (i.e.
    /// `::`) is a valid empty byte sequence. Padding `=` is only allowed as
    /// trailing padding (never at the start or in the middle). The standard
    /// base64 alphabet is used; base64url (`-`, `_`) is rejected.
    private func parseByteSequence(_ c: inout Cursor) throws -> BareItem {
        c.advance() // consume opening :
        var chars: [UInt8] = []
        while let b = c.current, isBase64Char(b) {
            chars.append(b)
            c.advance()
        }
        guard c.current == 0x3A /* : */ else {
            throw ParseError("byte sequence needs closing delimiter")
        }
        c.advance() // consume closing :
        // Padding `=` may only appear as a trailing run.
        let s = String(decoding: chars, as: UTF8.self)
        if let firstEq = s.firstIndex(of: "=") {
            let after = s[s.index(after: firstEq)...]
            if after.contains(where: { $0 != "=" }) {
                throw ParseError("invalid base64 padding")
            }
        }
        guard let data = base64Decode(s) else {
            throw ParseError("invalid base64")
        }
        return .byteSequence(data)
    }

    /// Parse a display string: `%` followed by percent-encoded UTF-8.
    private func parseDisplayString(_ c: inout Cursor) throws -> BareItem {
        c.advance() // consume %
        guard c.current == 0x22 else {
            throw ParseError("display string needs opening quote")
        }
        c.advance() // consume opening "
        var out: [UInt8] = []
        while let b = c.current {
            if b == 0x22 {
                break // closing quote
            } else if b == 0x25 /* % */ {
                // percent-encoded byte
                c.advance()
                guard let h = c.current, let l = bytes(c, 2) else {
                    throw ParseError("truncated percent escape")
                }
                _ = h
                guard let hi = hexValue(l.0), let lo = hexValue(l.1) else {
                    throw ParseError("invalid percent escape")
                }
                out.append(UInt8(hi * 16 + lo))
                c.advance(); c.advance()
            } else if isDisplayStringChar(b) {
                out.append(b)
                c.advance()
            } else {
                throw ParseError("invalid display string character")
            }
        }
        guard c.current == 0x22 else {
            throw ParseError("unterminated display string")
        }
        c.advance() // consume closing "
        // Validate the bytes are valid UTF-8.
        guard String(bytes: out, encoding: .utf8) != nil else {
            throw ParseError("invalid UTF-8 in display string")
        }
        return .displayString(String(decoding: out, as: UTF8.self))
    }

    /// Parse a string: a double-quoted value with printable-ASCII content.
    ///
    /// Only two escapes are allowed: an escaped double quote and an escaped
    /// backslash. Every other backslash-escape is invalid. Raw (unescaped)
    /// bytes must be printable ASCII 0x20...0x7E, excluding the quote and
    /// backslash themselves.
    private func parseString(_ c: inout Cursor) throws -> BareItem {
        c.advance() // consume opening "
        var chars: [UInt8] = []
        while let b = c.current {
            if b == 0x22 {
                break // closing quote
            } else if b == 0x5C {
                c.advance()
                guard let esc = c.current, esc == 0x22 || esc == 0x5C else {
                    throw ParseError("invalid string escape")
                }
                chars.append(esc)
                c.advance()
            } else if (0x20...0x7E).contains(b) {
                chars.append(b)
                c.advance()
            } else {
                throw ParseError("string contains non-printable-ASCII")
            }
        }
        guard c.current == 0x22 else { throw ParseError("unterminated string") }
        c.advance() // consume closing "
        let s = String(decoding: chars, as: UTF8.self)
        guard let item = BareItem(string: s) else {
            throw ParseError("string contains non-printable-ASCII")
        }
        return item
    }

    /// Parse a boolean: `?1` (true) or `?0` (false).
    private func parseBoolean(_ c: inout Cursor) throws -> BareItem {
        c.advance() // consume ?
        guard let b = c.current else { throw ParseError("invalid boolean") }
        if b == 0x31 /* 1 */ {
            c.advance()
            return .boolean(true)
        } else if b == 0x30 /* 0 */ {
            c.advance()
            return .boolean(false)
        }
        throw ParseError("invalid boolean")
    }

    /// Parse a number: an integer or a decimal.
    private func parseNumber(_ c: inout Cursor) throws -> BareItem {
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
        guard !intChars.isEmpty else { throw ParseError("number needs digits") }
        // If there is a fractional part, it is a decimal.
        if c.current == 0x2E /* . */ {
            c.advance()
            var fracChars: [UInt8] = []
            while let b = c.current, BareItem.isDigit(b) {
                fracChars.append(b)
                c.advance()
            }
            guard !fracChars.isEmpty else { throw ParseError("decimal needs fractional digits") }
            guard fracChars.count <= 3 else { throw ParseError("too many fractional digits") }
            // RFC 9651: at most 15 digits total (integer + fractional).
            guard intChars.count + fracChars.count <= 15 else {
                throw ParseError("too many digits")
            }
            let intPart = Int(String(decoding: intChars, as: UTF8.self)) ?? 0
            // Pad the fractional part to three digits.
            var frac = String(decoding: fracChars, as: UTF8.self)
            while frac.count < 3 { frac.append("0") }
            let fracPart = Int(frac) ?? 0
            guard let dv = DecimalValue(integer: intPart, fractional: fracPart, negative: negative) else {
                throw ParseError("decimal out of range")
            }
            return .decimal(dv)
        }
        // Otherwise it is an integer.
        // RFC 9651: at most 15 digits total (leading zeros count).
        guard intChars.count <= 15 else { throw ParseError("integer too long") }
        let intPart = Int(String(decoding: intChars, as: UTF8.self)) ?? 0
        guard let item = BareItem(integer: negative ? -intPart : intPart) else {
            throw ParseError("integer out of range")
        }
        return item
    }

    /// Parse a token: first ALPHA or "*", then tchar/://.
    private func parseToken(_ c: inout Cursor) throws -> BareItem {
        var chars: [UInt8] = []
        guard let first = c.current, BareItem.isTokenFirstChar(first) else {
            throw ParseError("invalid token start")
        }
        chars.append(first)
        c.advance()
        while let b = c.current, BareItem.isTokenChar(b) {
            chars.append(b)
            c.advance()
        }
        let s = String(decoding: chars, as: UTF8.self)
        guard let item = BareItem(token: s) else {
            throw ParseError("invalid token")
        }
        return item
    }

    // MARK: - Helpers

    /// The next two bytes, or `nil` if fewer than two remain.
    private func bytes(_ c: Cursor, _ n: Int) -> (UInt8, UInt8)? {
        guard c.pos + n < c.bytes.count else { return nil }
        return (c.bytes[c.pos], c.bytes[c.pos + 1])
    }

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

    /// Decode a base64 string, allowing the lenient padding the suite uses.
    private func base64Decode(_ s: String) -> Data? {
        // Normalize: strip any padding, then re-pad to a multiple of 4.
        var t = s.replacingOccurrences(of: "=", with: "")
        while t.count % 4 != 0 { t.append("=") }
        return Data(base64Encoded: t)
    }

    // MARK: - Lists and dictionaries (M3)

    /// Parse a List from a single field line (or several joined with `", "`).
    /// Leading and trailing whitespace is spaces only; a tab at the boundary
    /// is rejected. OWS (spaces and tabs) is allowed around commas.
    public func parseList(_ input: String) throws -> List {
        var c = Cursor(input)
        c.skipSpaces()
        guard c.current != nil else { return List() }
        var members: [Member] = []
        repeat {
            members.append(try parseMember(&c))
            c.skipOWS()
            if c.current == 0x2C { // ,
                c.advance()
                c.skipOWS()
            } else {
                break
            }
        } while true
        c.skipSpaces()
        guard c.current == nil else { throw ParseError("trailing data in list") }
        return List(members: members)
    }

    /// Parse a Dictionary from a single field line (or several joined with `", "`).
    /// Leading and trailing whitespace is spaces only; a tab at the boundary
    /// is rejected. OWS (spaces and tabs) is allowed around commas.
    public func parseDictionary(_ input: String) throws -> Dictionary {
        var c = Cursor(input)
        c.skipSpaces()
        guard c.current != nil else { return Dictionary() }
        var dict = Dictionary()
        repeat {
            let key = try parseKey(&c)
            if c.current == 0x3D { // =
                c.advance()
                let value = try parseMember(&c)
                dict = dict.replacingValue(value, forKey: key)
            } else {
                // Missing value: the key is followed by `,` or end.
                // The value is the boolean `true`, possibly with params.
                var params: [(key: String, value: BareItem)] = []
                while c.current == 0x3B {
                    c.advance()
                    c.skipSpaces()
                    let param = try parseParam(&c)
                    if let i = params.firstIndex(where: { $0.key == param.key }) {
                        params[i] = param
                    } else {
                        params.append(param)
                    }
                }
                let parameters = Parameters(entries: params) ?? Parameters()
                let boolItem = Item(value: .boolean(true), parameters: parameters)
                dict = dict.replacingValue(.item(boolItem), forKey: key)
            }
            c.skipOWS()
            if c.current == 0x2C { // ,
                c.advance()
                c.skipOWS()
            } else {
                break
            }
        } while true
        c.skipSpaces()
        guard c.current == nil else { throw ParseError("trailing data in dictionary") }
        return dict
    }

    /// Parse a single member: an inner list `(...)` or a bare item with
    /// optional parameters. No OWS is allowed before the member (the caller
    /// is responsible for skipping any allowed OWS).
    private func parseMember(_ c: inout Cursor) throws -> Member {
        if c.current == 0x28 { // (
            return .innerList(try parseInnerListContents(&c))
        }
        return .item(try parseItem(&c))
    }

    /// Parse the contents of an inner list, up to and including the closing
    /// `)`. Items are separated by one or more spaces (0x20); a tab or a
    /// missing separator is a failure. Parameters after the closing `)`
    /// belong to the inner list itself.
    private func parseInnerListContents(_ c: inout Cursor) throws -> InnerList {
        guard c.current == 0x28 else { throw ParseError("expected '('") } // (
        c.advance()
        var items: [Item] = []
        c.skipSpaces()
        if c.current == 0x29 { // )
            c.advance()
        } else {
            repeat {
                items.append(try parseItem(&c))
                // After an item, the next byte must be a space (separator), a
                // closing paren, or end-of-input. A tab or any other byte is
                // a failure.
                guard c.current == 0x20 || c.current == 0x29 || c.current == nil else {
                    throw ParseError("inner list items must be separated by a space")
                }
                if c.current == 0x20 {
                    c.advance()
                    c.skipSpaces()
                    // After skipping spaces, if we hit ')' we're done.
                    if c.current == 0x29 {
                        break
                    }
                } else {
                    break
                }
            } while true
            guard c.current == 0x29 else { throw ParseError("expected ')' in inner list") } // )
            c.advance()
        }
        // Parse parameters attached to the inner list itself.
        var params = Parameters()
        while c.current == 0x3B { // ;
            c.advance()
            c.skipSpaces()
            let param = try parseParam(&c)
            params = params.replacingValue(param.value, forKey: param.key)
        }
        return InnerList(items: items, parameters: params)
    }
}
