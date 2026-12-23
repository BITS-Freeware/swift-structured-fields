import Foundation

/// Decodes a `Codable` type from a parsed structured field value (RFC 9651).
///
/// The mapping from Swift types to structured field shapes is:
///
/// - `Int` → integer, `Decimal` → decimal, `String` → string, `Bool` →
///   boolean, `Data` → byte sequence, `Date` → date, `StructuredFieldToken` → token,
///   `DisplayString` → display string.
/// - An array `[T]` → a List (at the top level) or an Inner List (nested).
/// - A struct → a Dictionary (at the top level) or an Item (when it has a
///   property named `value`, which becomes the bare value and the other
///   properties become parameters).
///
/// The shape is determined by the parsed value, and the Swift type must match
/// it. A mismatch fails with a clear error.
public struct StructuredFieldDecoder: Decoder {
    /// A node in the parsed value tree.
    enum Node {
        case bare(BareItem)
        case item(StructuredFieldItem)
        case list(StructuredFieldList)
        case innerList(InnerList)
        case dictionary(StructuredFieldDictionary)
    }

    let node: Node
    public let codingPath: [CodingKey]
    public var userInfo: [CodingUserInfoKey: Any] = [:]

    /// Creates a decoder for a parsed Item (header_type "item").
    public init(item: StructuredFieldItem, codingPath: [CodingKey] = []) {
        self.init(node: .item(item), codingPath: codingPath)
    }

    /// Creates a decoder for a parsed List (header_type "list").
    public init(list: StructuredFieldList, codingPath: [CodingKey] = []) {
        self.init(node: .list(list), codingPath: codingPath)
    }

    /// Creates a decoder for a parsed Dictionary (header_type "dictionary").
    public init(dictionary: StructuredFieldDictionary, codingPath: [CodingKey] = []) {
        self.init(node: .dictionary(dictionary), codingPath: codingPath)
    }

    /// Creates a decoder for a header value.
    public init(header: StructuredFieldHeader, codingPath: [CodingKey] = []) {
        switch header {
        case .item(let item): self.init(item: item, codingPath: codingPath)
        case .list(let list): self.init(list: list, codingPath: codingPath)
        case .dictionary(let dictionary): self.init(dictionary: dictionary, codingPath: codingPath)
        }
    }

    init(node: Node, codingPath: [CodingKey]) {
        self.node = node
        self.codingPath = codingPath
    }

    /// Decodes a value of any supported type. Unlike `T(from: decoder)`, this
    /// also works for `Date`, `Decimal`, `Data`, `StructuredFieldToken`, and `DisplayString`,
    /// whose own way to decode is made for other formats.
    public func decode<T: Decodable>(_ type: T.Type) throws -> T {
        if BareValue.isBareType(type) { return try BareValue.decode(bare(), as: type, path: pathString) }
        return try T(from: self)
    }

    // MARK: - Decoder

    public func container<Key: CodingKey>(keyedBy type: Key.Type) throws -> KeyedDecodingContainer<Key> {
        switch node {
        case .dictionary(let dictionary):
            return KeyedDecodingContainer(DecoderKeyedContainer<Key>(dictionary: dictionary, decoder: self))
        case .item(let item):
            return KeyedDecodingContainer(DecoderKeyedContainer<Key>(item: item, decoder: self))
        default:
            throw FieldCodingError("expected a Dictionary or Item at \(pathString), got \(shapeName)")
        }
    }

    public func unkeyedContainer() throws -> UnkeyedDecodingContainer {
        switch node {
        case .list(let list):
            return DecoderUnkeyedContainer(nodes: list.members.map(Node.init), decoder: self)
        case .innerList(let list):
            return DecoderUnkeyedContainer(nodes: list.items.map(Node.item), decoder: self)
        default:
            throw FieldCodingError("expected a List or Inner List at \(pathString), got \(shapeName)")
        }
    }

    public func singleValueContainer() throws -> SingleValueDecodingContainer {
        DecoderSingleContainer(decoder: self)
    }

    // MARK: - Helpers

    var pathString: String {
        codingPath.isEmpty ? "the top level" : codingPath.map(\.stringValue).joined(separator: ".")
    }

    var shapeName: String {
        switch node {
        case .bare: return "a bare item"
        case .item: return "an Item"
        case .list: return "a List"
        case .innerList: return "an Inner List"
        case .dictionary: return "a Dictionary"
        }
    }

    /// A child decoder for a nested node.
    func child(_ node: Node, key: CodingKey) -> StructuredFieldDecoder {
        var child = StructuredFieldDecoder(node: node, codingPath: codingPath + [key])
        child.userInfo = userInfo
        return child
    }

    /// The bare item here. The parameters of an Item are ignored.
    private func bare() throws -> BareItem {
        switch node {
        case .bare(let bare): return bare
        case .item(let item): return item.value
        default: throw FieldCodingError("expected a bare item at \(pathString), got \(shapeName)")
        }
    }

    /// Decodes one of the types that `Decoder` has a method for.
    func primitive<T>(_ type: T.Type) throws -> T { try BareValue.decode(bare(), as: type, path: pathString) }
    func integer<T: FixedWidthInteger>(_ type: T.Type) throws -> T { try BareValue.integer(bare(), as: type, path: pathString) }
}

extension StructuredFieldDecoder.Node {
    init(_ member: StructuredFieldMember) {
        switch member {
        case .item(let item): self = .item(item)
        case .innerList(let list): self = .innerList(list)
        }
    }
}
