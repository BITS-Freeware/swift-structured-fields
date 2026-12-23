import Foundation

/// Thrown by `serializeChecked()` for a value that has no wire form.
public struct StructuredFieldSerializationError: Error, Equatable, Sendable {
    public let message: String
    public init(_ message: String) { self.message = message }
}

// The failures of RFC 9651 section 4.1. A value from the parser, the encoder,
// or a failable initializer has none of them.

extension BareItem {
    func check() throws {
        switch self {
        case .integer(let number) where BareItem(integer: number) == nil:
            throw StructuredFieldSerializationError("integer \(number) has more than 15 digits")
        case .date(let seconds) where BareItem(integer: seconds) == nil:
            throw StructuredFieldSerializationError("date \(seconds) has more than 15 digits")
        case .string(let text) where !BareItem.isPrintableASCII(text):
            throw StructuredFieldSerializationError("a String holds a character that is not printable ASCII")
        case .token(let text) where !BareItem.isToken(text):
            throw StructuredFieldSerializationError("a Token is empty or holds a character that it cannot")
        default: return
        }
    }

    /// The wire form of this bare item, or an error if it has none.
    public func serializeChecked() throws -> String {
        try check()
        return serialize()
    }
}

private func checkKey(_ key: String) throws {
    guard BareItem.isValidKey(key) else { throw StructuredFieldSerializationError("a key is empty or holds a character that it cannot") }
}

extension StructuredFieldParameters {
    func check() throws {
        for entry in entries {
            try checkKey(entry.key)
            try entry.value.check()
        }
    }

    /// The wire form of the parameters, or an error if they have none.
    public func serializeChecked() throws -> String {
        try check()
        return serialize()
    }
}

extension StructuredFieldItem {
    func check() throws {
        try value.check()
        try parameters.check()
    }

    /// The wire form of this Item, or an error if it has none.
    public func serializeChecked() throws -> String {
        try check()
        return serialize()
    }
}

extension InnerList {
    func check() throws {
        try items.forEach { try $0.check() }
        try parameters.check()
    }

    /// The wire form of this Inner List, or an error if it has none.
    public func serializeChecked() throws -> String {
        try check()
        return serialize()
    }
}

extension StructuredFieldMember {
    func check() throws {
        switch self {
        case .item(let item): try item.check()
        case .innerList(let list): try list.check()
        }
    }

    /// The wire form of this member, or an error if it has none.
    public func serializeChecked() throws -> String {
        try check()
        return serialize()
    }
}

extension StructuredFieldList {
    func check() throws { try members.forEach { try $0.check() } }

    /// The wire form of this List, or an error if it has none.
    public func serializeChecked() throws -> String {
        try check()
        return serialize()
    }
}

extension StructuredFieldDictionary {
    func check() throws {
        for entry in entries {
            try checkKey(entry.key)
            try entry.value.check()
        }
    }

    /// The wire form of this Dictionary, or an error if it has none.
    public func serializeChecked() throws -> String {
        try check()
        return serialize()
    }
}

extension StructuredFieldHeader {
    /// The wire form of this field value, or an error if it has none.
    public func serializeChecked() throws -> String {
        switch self {
        case .item(let item): return try item.serializeChecked()
        case .list(let list): return try list.serializeChecked()
        case .dictionary(let dictionary): return try dictionary.serializeChecked()
        }
    }
}
