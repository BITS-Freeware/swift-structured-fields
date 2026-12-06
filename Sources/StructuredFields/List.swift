import Foundation

/// A member of a List, or the value of a Dictionary member: either an Item or
/// an InnerList.
public enum Member: Equatable, Hashable, Sendable {
    case item(Item)
    case innerList(InnerList)

    /// Creates a member from an item.
    public init(item: Item) {
        self = .item(item)
    }

    /// Creates a member from an inner list.
    public init(innerList: InnerList) {
        self = .innerList(innerList)
    }
}

/// A List: an ordered sequence of members.
public struct List: Equatable, Hashable, Sendable {
    /// The members, in order.
    public let members: [Member]

    /// Creates a list from members.
    public init(members: [Member]) {
        self.members = members
    }

    /// Creates an empty list.
    public init() {
        self.members = []
    }

    /// The number of members.
    public var count: Int { members.count }

    /// Whether the list is empty.
    public var isEmpty: Bool { members.isEmpty }
}

/// One dictionary entry: a key and a member value.
public struct DictionaryEntry: Equatable, Hashable, Sendable {
    /// The key (a valid key).
    public let key: String
    /// The value.
    public let value: Member

    /// Creates a dictionary entry.
    public init(key: String, value: Member) {
        self.key = key
        self.value = value
    }
}

/// A Dictionary: an ordered collection of key to member.
///
/// Keys are unique and validated as keys. On parse, when a key repeats the
/// last value wins; this type enforces uniqueness, so the parser replaces the
/// earlier entry.
public struct Dictionary: Equatable, Hashable, Sendable {
    /// The entries in order.
    public private(set) var entries: [DictionaryEntry]

    /// Creates an empty dictionary.
    public init() {
        entries = []
    }

    /// Creates a dictionary from ordered key/value pairs, or `nil` if any key
    /// is invalid or any key repeats.
    public init?(entries: [(key: String, value: Member)]) {
        var seen = Set<String>()
        var result: [DictionaryEntry] = []
        for e in entries {
            guard BareItem.isValidKey(e.key) else { return nil }
            guard seen.insert(e.key).inserted else { return nil }
            result.append(DictionaryEntry(key: e.key, value: e.value))
        }
        self.entries = result
    }

    /// Creates a dictionary from entries already known to have valid,
    /// unique keys (used by the parser, which tracks keys itself).
    init(uncheckedEntries: [DictionaryEntry]) {
        entries = uncheckedEntries
    }

    /// The number of entries.
    public var count: Int { entries.count }

    /// Whether the dictionary is empty.
    public var isEmpty: Bool { entries.isEmpty }

    /// The value for a key, or `nil` if absent.
    public func value(forKey key: String) -> Member? {
        entries.first { $0.key == key }?.value
    }

    /// Returns a copy with `key` set to `value`, replacing any existing entry
    /// for `key` in place (last value wins).
    public func replacingValue(_ value: Member, forKey key: String) -> Dictionary {
        var copy = self
        if let i = copy.entries.firstIndex(where: { $0.key == key }) {
            copy.entries[i] = DictionaryEntry(key: key, value: value)
        } else {
            copy.entries.append(DictionaryEntry(key: key, value: value))
        }
        return copy
    }
}
