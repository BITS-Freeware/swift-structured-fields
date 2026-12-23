import Foundation

/// One parameter: a key and a bare value.
public struct StructuredFieldParameter: Equatable, Hashable, Sendable {
    /// The key (a valid key).
    public let key: String
    /// The value.
    public let value: BareItem

    /// Creates a parameter.
    public init(key: String, value: BareItem) {
        self.key = key
        self.value = value
    }
}

/// An ordered collection of parameters: key to bare item.
///
/// Keys are unique and validated as keys (non-empty, token characters). On
/// parse, when a key repeats the last value wins; this type enforces
/// uniqueness, so the parser replaces the earlier entry.
public struct StructuredFieldParameters: Equatable, Hashable, Sendable {
    /// The entries in order.
    public private(set) var entries: [StructuredFieldParameter]

    /// Creates an empty parameter collection.
    public init() {
        entries = []
    }

    /// Creates a parameter collection from ordered key/value pairs, or `nil`
    /// if any key is invalid or any key repeats.
    public init?(entries: [(key: String, value: BareItem)]) {
        var seen = Set<String>()
        var result: [StructuredFieldParameter] = []
        for e in entries {
            guard BareItem.isValidKey(e.key) else { return nil }
            guard seen.insert(e.key).inserted else { return nil }
            result.append(StructuredFieldParameter(key: e.key, value: e.value))
        }
        self.entries = result
    }

    /// Creates a collection from entries already known to have valid,
    /// unique keys (used by the parser, which tracks keys itself).
    init(uncheckedEntries: [StructuredFieldParameter]) {
        entries = uncheckedEntries
    }

    /// The number of entries.
    public var count: Int { entries.count }

    /// Whether the collection is empty.
    public var isEmpty: Bool { entries.isEmpty }

    /// The value for a key, or `nil` if absent.
    public func value(forKey key: String) -> BareItem? {
        entries.first { $0.key == key }?.value
    }

    /// Returns a copy with `key` set to `value`, replacing any existing entry
    /// for `key` in place (last value wins).
    public func replacingValue(_ value: BareItem, forKey key: String) -> StructuredFieldParameters {
        var copy = self
        if let i = copy.entries.firstIndex(where: { $0.key == key }) {
            copy.entries[i] = StructuredFieldParameter(key: key, value: value)
        } else {
            copy.entries.append(StructuredFieldParameter(key: key, value: value))
        }
        return copy
    }
}
