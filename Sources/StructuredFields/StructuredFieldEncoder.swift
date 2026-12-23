import Foundation

/// Encodes a `Codable` type to a structured field value (RFC 9651) and
/// serializes it to its canonical wire form.
///
/// The mapping mirrors `StructuredFieldDecoder`:
///
/// - `Int` → integer, `Decimal` → decimal, `String` → string, `Bool` →
///   boolean, `Data` → byte sequence, `Date` → date, `StructuredFieldToken` → token,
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
        case item(StructuredFieldItem)
        case list(StructuredFieldList)
        case innerList(InnerList)
        case dictionary(StructuredFieldDictionary)
    }

    public let codingPath: [CodingKey]
    public var userInfo: [CodingUserInfoKey: Any] = [:]

    /// Shared mutable state, so containers (value types) can write the node
    /// being built and the top-level encoder can read it back.
    private let storage = Storage()

    /// Creates an encoder for a top-level value.
    public init(codingPath: [CodingKey] = []) {
        self.codingPath = codingPath
    }

    /// Encodes a `Codable` value and returns the top-level node.
    ///
    /// A top-level array is a `StructuredFieldList`; a nested array is an `InnerList`. This
    /// mirrors the decoder, which is built from a parsed `StructuredFieldItem`, `StructuredFieldList`, or
    /// `StructuredFieldDictionary`.
    public func encode<T: Encodable>(_ value: T) throws -> Node {
        let node = try sibling().node(for: value)
        if case .innerList(let inner) = node {
            return .list(StructuredFieldList(members: inner.items.map { StructuredFieldMember(item: $0) }))
        }
        return node
    }

    // MARK: - Encoder

    public func container<Key: CodingKey>(keyedBy type: Key.Type) -> KeyedEncodingContainer<Key> {
        KeyedEncodingContainer(EncoderKeyedContainer<Key>(box: box(.keyed), encoder: self))
    }

    public func unkeyedContainer() -> UnkeyedEncodingContainer {
        EncoderUnkeyedContainer(box: box(.unkeyed), encoder: self)
    }

    public func singleValueContainer() -> SingleValueEncodingContainer {
        EncoderSingleContainer(box: box(.single), encoder: self)
    }

    // MARK: - Helpers

    /// The box of the container of this kind. A type may ask for its
    /// container more than once, and then goes on with the same one.
    private func box(_ kind: Box.Kind) -> Box {
        if let current = storage.current, current.kind == kind { return current }
        let box = Box(kind: kind)
        storage.current = box
        return box
    }

    var pathString: String {
        codingPath.isEmpty ? "the top level" : codingPath.map(\.stringValue).joined(separator: ".")
    }

    /// An encoder for the value under `key`.
    func child(_ key: CodingKey) -> StructuredFieldEncoder {
        var child = StructuredFieldEncoder(codingPath: codingPath + [key])
        child.userInfo = userInfo
        return child
    }

    /// An encoder at the same place that has encoded nothing yet.
    private func sibling() -> StructuredFieldEncoder {
        var sibling = StructuredFieldEncoder(codingPath: codingPath)
        sibling.userInfo = userInfo
        return sibling
    }

    /// The node that was encoded here.
    func finish() throws -> Node {
        guard let node = try storage.current?.makeNode(path: pathString) else {
            throw FieldCodingError("no value was encoded at \(pathString)")
        }
        return node
    }
}

// MARK: - Shared value conversion

extension StructuredFieldEncoder {
    /// Encodes any `Encodable` into a node, handling the types that map
    /// directly to bare items.
    func node<T: Encodable>(for value: T) throws -> Node {
        switch value {
        case let token as StructuredFieldToken:
            guard let bare = BareItem(token: token.rawValue) else {
                throw FieldCodingError("invalid token \(token.rawValue) at \(pathString)")
            }
            return .bare(bare)
        case let string as DisplayString: return .bare(.displayString(string.rawValue))
        case let string as String: return .bare(try stringBare(string))
        case let decimal as Decimal: return .bare(try decimalBare(decimal))
        case let date as Date: return .bare(try dateBare(date))
        case let data as Data: return .bare(.byteSequence(data))
        default:
            let encoder = sibling()
            try value.encode(to: encoder)
            return try encoder.finish()
        }
    }

    func stringBare(_ value: String) throws -> BareItem {
        guard let bare = BareItem(string: value) else {
            throw FieldCodingError("invalid string \(value) at \(pathString): a String is printable ASCII, and a DisplayString any text")
        }
        return bare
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
