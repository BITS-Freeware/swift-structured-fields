import Foundation

/// A parsed HTTP Structured Field Value, in one of its three shapes.
///
/// This is the value you read from or write to an HTTP header. It wraps the
/// library's `Item`, `List` and `Dictionary` types and knows how to parse a
/// raw header value (auto-detecting the shape) and to serialize back to the
/// wire form.
public enum StructuredFieldHeader: Equatable {
    case item(Item)
    case list(List)
    case dictionary(Dictionary)

    /// Parse a single raw header value, auto-detecting the field shape.
    ///
    /// The value is tried as an Item, then a List, then a Dictionary. The
    /// first shape that parses wins. An empty or whitespace-only value, or a
    /// value that parses as none of the three shapes, throws a `ParseError`.
    public init(_ raw: String) throws {
        let trimmed = raw.trimmingCharacters(in: .whitespaces)
        if trimmed.isEmpty {
            throw ParseError("empty structured field value")
        }
        if let item = try? Parser().parseItem(trimmed) {
            self = .item(item)
            return
        }
        if let list = try? Parser().parseList(trimmed) {
            self = .list(list)
            return
        }
        if let dict = try? Parser().parseDictionary(trimmed) {
            self = .dictionary(dict)
            return
        }
        throw ParseError("not a valid structured field value: \(raw)")
    }

    /// Combine repeated header lines for one field into a single value.
    ///
    /// A field of type List may appear on multiple header lines; the lines
    /// are combined by joining them with a single `, ` and parsing the result
    /// as a List. A field of type Item or Dictionary must appear on exactly
    /// one line; if more than one line is given for such a field this throws.
    ///
    /// - Parameter lines: the raw values of every header line for the field,
    ///   in order. Must contain at least one line.
    public init(combining lines: [String]) throws {
        let nonEmpty = lines.map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        if nonEmpty.isEmpty {
            throw ParseError("no structured field lines to combine")
        }
        if nonEmpty.count == 1 {
            try self.init(nonEmpty[0])
            return
        }
        // Multiple lines: only a List may repeat.
        let combined = nonEmpty.joined(separator: ", ")
        guard let list = try? Parser().parseList(combined) else {
            throw ParseError("repeated header lines are only valid for a List field")
        }
        self = .list(list)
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
    /// Returns `nil` if the field is not present. Throws a `ParseError` if
    /// the value is present but is not a valid structured field value.
    public func structuredField(_ name: String) throws -> StructuredFieldHeader? {
        guard let raw = value(forHTTPHeaderField: name) else { return nil }
        return try StructuredFieldHeader(combining: [raw])
    }

    /// Write a structured field by name, replacing any existing value.
    public mutating func setStructuredField(_ name: String, _ value: StructuredFieldHeader) {
        setValue(value.serialize(), forHTTPHeaderField: name)
    }
}

// MARK: - HTTPURLResponse

extension HTTPURLResponse {
    /// Read a structured field by name, combining any repeated header lines.
    ///
    /// Returns `nil` if the field is not present. Throws a `ParseError` if
    /// the value is present but is not a valid structured field value.
    public func structuredField(_ name: String) throws -> StructuredFieldHeader? {
        guard let raw = allHeaderFields[name] as? String else { return nil }
        return try StructuredFieldHeader(combining: [raw])
    }
}

#endif
