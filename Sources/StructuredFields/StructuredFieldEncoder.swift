import Foundation

/// Encodes a `Codable` type to a structured field value (RFC 9651) and
/// serializes it to its canonical wire form.
///
/// The mapping mirrors `StructuredFieldDecoder`:
///
/// - `Int` → integer, `Decimal` → decimal, `String` → string, `Bool` →
///   boolean, `Data` → byte sequence, `Date` → date, `Token` → token,
///   `DisplayString` → display string.
/// - An array `[T]` → a List (at the top level) or an Inner List (nested).
/// - A struct → a Dictionary (at the top level) or an Item (when it has a
///   property named `value`, which becomes the bare value and the other
///   properties become parameters). An array-valued `value` makes the
///   struct a Dictionary with a `value` member instead.
public struct StructuredFieldEncoder: Encoder {
    /// A node in the value tree being built.
    public enum Node: Sendable {
        case bare(BareItem)
        case item(Item)
        case list(List)
        case innerList(InnerList)
        case dictionary(Dictionary)
    }

    public let codingPath: [CodingKey]
    public let userInfo: [CodingUserInfoKey: Any]

    /// Shared mutable state, so containers (value types) can write the node
    /// being built and the top-level encoder can read it back.
    let storage: Storage

    /// Creates an encoder for a top-level value.
    public init(codingPath: [CodingKey] = []) {
        self.codingPath = codingPath
        self.userInfo = [:]
        self.storage = Storage()
    }

    init(node: Node, codingPath: [CodingKey]) {
        self.codingPath = codingPath
        self.userInfo = [:]
        self.storage = Storage()
        self.storage.current = Box(node: node)
    }

    // MARK: - Encoder

    public func container<Key: CodingKey>(keyedBy type: Key.Type) -> KeyedEncodingContainer<Key> {
        let box = Box(kind: .keyed)
        storage.current = box
        return KeyedEncodingContainer(EncoderKeyedContainer<Key>(box: box, encoder: self))
    }

    public func unkeyedContainer() -> UnkeyedEncodingContainer {
        let box = Box(kind: .unkeyed)
        storage.current = box
        return EncoderUnkeyedContainer(box: box, encoder: self)
    }

    public func singleValueContainer() -> SingleValueEncodingContainer {
        let box = Box(kind: .single)
        storage.current = box
        return EncoderSingleContainer(box: box, encoder: self)
    }

    // MARK: - Helpers

    var pathString: String {
        codingPath.map { $0.stringValue }.joined(separator: ".")
    }

    /// A child encoder for a nested node.
    func child(_ child: Node, key: CodingKey?) -> StructuredFieldEncoder {
        var path = codingPath
        if let key { path.append(key) }
        return StructuredFieldEncoder(node: child, codingPath: path)
    }

    /// The node produced by the most recent top-level container.
    func finish() throws -> Node {
        guard let box = storage.current, let node = try box.makeNode(path: pathString) else {
            throw FieldCodingError("no value was encoded at \(pathString.isEmpty ? "the top level" : pathString)")
        }
        return node
    }
}

// MARK: - Top-level encode entry point

extension StructuredFieldEncoder {
    /// Encodes a `Codable` value and returns the resulting node.
    func encodeValue<T: Encodable>(_ value: T) throws -> Node {
        try value.encode(to: self)
        return try finish()
    }

    /// Encodes a `Codable` value and returns the top-level node.
    ///
    /// A top-level array is wrapped in a `List`; a nested array is an
    /// `InnerList`. This mirrors the decoder, which is built from a parsed
    /// `Item`, `List` or `Dictionary`.
    public func encode<T: Encodable>(_ value: T) throws -> Node {
        let node = try encodeValue(value)
        if case .innerList(let inner) = node {
            return .list(List(members: inner.items.map { Member(item: $0) }))
        }
        return node
    }
}

// MARK: - Shared value conversion

extension StructuredFieldEncoder {
    /// Encodes any `Encodable` into a node, handling the types that map
    /// directly to bare items.
    func encodeNode<T: Encodable>(_ value: T) throws -> Node {
        if let token = value as? Token {
            guard let t = BareItem(token: token.rawValue) else {
                throw FieldCodingError("invalid token \(token.rawValue) at \(pathString)")
            }
            return .bare(t)
        }
        if let ds = value as? DisplayString {
            return .bare(.displayString(ds.rawValue))
        }
        if let s = value as? String {
            guard let str = BareItem(string: s) else {
                throw FieldCodingError("invalid string \(s) at \(pathString)")
            }
            return .bare(str)
        }
        if let d = value as? Decimal {
            return .bare(try decimalBare(d))
        }
        if let date = value as? Date {
            return .bare(try dateBare(date))
        }
        if let data = value as? Data {
            return .bare(.byteSequence(data))
        }
        let child = StructuredFieldEncoder(codingPath: codingPath)
        try value.encode(to: child)
        return try child.finish()
    }

    /// An integer bare item, or an error if the value is outside RFC 9651's
    /// range of plus or minus 999,999,999,999,999.
    func integerBare<T: BinaryInteger>(_ value: T) throws -> BareItem {
        guard let i = Int(exactly: value), let bare = BareItem(integer: i) else {
            throw FieldCodingError("integer \(value) is outside the range of a structured field integer at \(pathString)")
        }
        return bare
    }

    /// A decimal bare item. Per RFC 9651 §4.1.5 the value is rounded to three
    /// fractional digits, half to even. The shortest decimal form of the value
    /// is rounded, so `0.5015` gives `0.502` as the httpwg suite requires.
    /// Non-finite or too-large values throw.
    func decimalBare(_ value: Double) throws -> BareItem {
        guard value.isFinite, let dv = DecimalValue(roundingNumeral: value.description) else {
            throw FieldCodingError("decimal \(value) out of range at \(pathString)")
        }
        return .decimal(dv)
    }

    func decimalBare(_ value: Float) throws -> BareItem {
        guard value.isFinite, let dv = DecimalValue(roundingNumeral: value.description) else {
            throw FieldCodingError("decimal \(value) out of range at \(pathString)")
        }
        return .decimal(dv)
    }

    func decimalBare(_ value: Decimal) throws -> BareItem {
        guard !value.isNaN, let dv = DecimalValue(roundingNumeral: value.description) else {
            throw FieldCodingError("decimal \(value) out of range at \(pathString)")
        }
        return .decimal(dv)
    }

    func dateBare(_ date: Date) throws -> BareItem {
        let seconds = date.timeIntervalSince1970.rounded()
        guard let i = Int(exactly: seconds), i.magnitude <= UInt(BareItem.maxIntegerMagnitude) else {
            throw FieldCodingError("date out of range at \(pathString)")
        }
        return .date(i)
    }
}
