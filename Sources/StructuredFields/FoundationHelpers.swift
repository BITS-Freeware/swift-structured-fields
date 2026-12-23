import Foundation

/// The shape of a structured field, as defined by the specification of the
/// header that carries it (RFC 9651 §3).
public enum StructuredFieldType: Sendable, Equatable {
    case item
    case list
    case dictionary
}

/// A parsed HTTP Structured Field Value, in one of its three shapes.
///
/// This is the value you read from or write to an HTTP header. It wraps the
/// library's `StructuredFieldItem`, `StructuredFieldList` and `StructuredFieldDictionary` types and knows how to parse a
/// raw header value and to serialize back to the wire form.
///
/// A header's shape is fixed by the specification that defines it. When you
/// know it, pass it (`init(_:as:)`); the untyped initializers guess and
/// cannot tell, for example, the Dictionary `a` from the Item `a`.
public enum StructuredFieldHeader: Equatable, Sendable {
    case item(StructuredFieldItem)
    case list(StructuredFieldList)
    case dictionary(StructuredFieldDictionary)

    /// Parse a single raw header value as a known shape.
    ///
    /// Only spaces (not tabs or other whitespace) are ignored at the start
    /// and end. As in RFC 9651 §4.2, an empty value is an empty List or
    /// Dictionary, and an error for an Item.
    public init(_ raw: String, as type: StructuredFieldType) throws {
        switch type {
        case .item: self = .item(try StructuredFieldParser().parseItem(raw))
        case .list: self = .list(try StructuredFieldParser().parseList(raw))
        case .dictionary: self = .dictionary(try StructuredFieldParser().parseDictionary(raw))
        }
    }

    /// Parse a single raw header value, guessing the field shape.
    ///
    /// The value is tried as an Item, then a List, then a Dictionary. The
    /// first shape that parses wins, so a one-key Dictionary such as `a`
    /// parses as the Item `a`; use `init(_:as:)` when the shape is known.
    /// Only spaces are ignored at the start and end (a tab or a non-breaking
    /// space is rejected). An empty value, or a value that parses as none of
    /// the three shapes, throws a `StructuredFieldParseError`.
    public init(_ raw: String) throws {
        if raw.utf8.allSatisfy({ $0 == 0x20 }) {
            throw StructuredFieldParseError("empty structured field value")
        }
        if let item = try? StructuredFieldParser().parseItem(raw) {
            self = .item(item)
            return
        }
        if let list = try? StructuredFieldParser().parseList(raw) {
            self = .list(list)
            return
        }
        if let dict = try? StructuredFieldParser().parseDictionary(raw) {
            self = .dictionary(dict)
            return
        }
        throw StructuredFieldParseError("not a valid structured field value")
    }

    /// Combine repeated header lines for one field of a known shape.
    ///
    /// Per RFC 9651 §4.2 every line, empty ones included, is joined with
    /// `, ` and the result is parsed as the field's type. So an empty line
    /// between two List members is an error, and an Item split over two
    /// lines parses only if the joined text is one Item (for example a
    /// String that contains `, `).
    public init(combining lines: [String], as type: StructuredFieldType) throws {
        try self.init(lines.joined(separator: ", "), as: type)
    }

    /// Combine repeated header lines for one field, guessing its shape.
    ///
    /// The lines are joined with `, ` and parsed as a List, or, if that
    /// fails, as a Dictionary (RFC 9651 §4.2). A single line is parsed as by
    /// `init(_:)`. Unlike RFC 9651 and `init(combining:as:)`, empty lines
    /// are skipped. Use `init(combining:as:)` when the shape is known.
    ///
    /// - Parameter lines: the raw values of every header line for the field,
    ///   in order. Must contain at least one non-empty line.
    public init(combining lines: [String]) throws {
        let nonEmpty = lines.filter { !$0.utf8.allSatisfy { $0 == 0x20 } }
        if nonEmpty.isEmpty {
            throw StructuredFieldParseError("no structured field lines to combine")
        }
        if nonEmpty.count == 1 {
            try self.init(nonEmpty[0])
            return
        }
        let combined = nonEmpty.joined(separator: ", ")
        if let list = try? StructuredFieldParser().parseList(combined) {
            self = .list(list)
        } else if let dict = try? StructuredFieldParser().parseDictionary(combined) {
            self = .dictionary(dict)
        } else {
            throw StructuredFieldParseError("repeated header lines do not form a valid List or Dictionary")
        }
    }

    /// The wire form of this field value.
    public func serialize() -> String {
        switch self {
        case .item(let item): return item.serialize()
        case .list(let list): return list.serialize()
        case .dictionary(let dict): return dict.serialize()
        }
    }
}

// URLRequest and HTTPURLResponse are Apple Foundation types; they do not
// exist on Linux, so the extensions below are Apple-only. The
// `StructuredFieldHeader` type above is available on every platform.
#if canImport(ObjectiveC)

// MARK: - URLRequest

extension URLRequest {
    /// Read a structured field by name, combining any repeated header lines.
    ///
    /// Returns `nil` if the field is not present. Throws a `StructuredFieldParseError` if
    /// the value is present but is not a valid structured field value.
    public func structuredField(_ name: String, as type: StructuredFieldType? = nil) throws -> StructuredFieldHeader? {
        guard let raw = value(forHTTPHeaderField: name) else { return nil }
        guard let type else { return try StructuredFieldHeader(combining: [raw]) }
        return try StructuredFieldHeader(combining: [raw], as: type)
    }

    /// Write a structured field by name, replacing any existing value.
    ///
    /// The value is not checked, but cannot start another header line. For
    /// text that comes from elsewhere, call `serializeChecked()` first.
    public mutating func setStructuredField(_ name: String, _ value: StructuredFieldHeader) {
        setValue(value.serialize(), forHTTPHeaderField: name)
    }
}

// MARK: - HTTPURLResponse

extension HTTPURLResponse {
    /// Read a structured field by name, combining any repeated header lines.
    ///
    /// Returns `nil` if the field is not present. Throws a `StructuredFieldParseError` if
    /// the value is present but is not a valid structured field value.
    public func structuredField(_ name: String, as type: StructuredFieldType? = nil) throws -> StructuredFieldHeader? {
        guard let raw = value(forHTTPHeaderField: name) else { return nil }
        guard let type else { return try StructuredFieldHeader(combining: [raw]) }
        return try StructuredFieldHeader(combining: [raw], as: type)
    }
}

#endif
