import Foundation

/// Decodes a `Codable` type from a parsed structured field value (RFC 9651).
///
/// The mapping from Swift types to structured field shapes is:
///
/// - `Int` → integer, `Decimal` → decimal, `String` → string, `Bool` →
///   boolean, `Data` → byte sequence, `Date` → date, `Token` → token,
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
        case item(Item)
        case list(List)
        case innerList(InnerList)
        case dictionary(Dictionary)
    }

    private let node: Node
    public let codingPath: [CodingKey]
    public let userInfo: [CodingUserInfoKey: Any]

    /// Creates a decoder for a parsed Item (header_type "item").
    public init(item: Item, codingPath: [CodingKey] = []) {
        self.node = .item(item)
        self.codingPath = codingPath
        self.userInfo = [:]
    }

    /// Creates a decoder for a parsed List (header_type "list").
    public init(list: List, codingPath: [CodingKey] = []) {
        self.node = .list(list)
        self.codingPath = codingPath
        self.userInfo = [:]
    }

    /// Creates a decoder for a parsed Dictionary (header_type "dictionary").
    public init(dictionary: Dictionary, codingPath: [CodingKey] = []) {
        self.node = .dictionary(dictionary)
        self.codingPath = codingPath
        self.userInfo = [:]
    }

    init(node: Node, codingPath: [CodingKey]) {
        self.node = node
        self.codingPath = codingPath
        self.userInfo = [:]
    }

    // MARK: - Decoder

    public func container<Key: CodingKey>(keyedBy type: Key.Type) throws -> KeyedDecodingContainer<Key> {
        switch node {
        case .dictionary(let d):
            return KeyedDecodingContainer(KeyedContainer(keyed: Key.self, dictionary: d, decoder: self))
        case .item(let item):
            return KeyedDecodingContainer(KeyedContainer(keyed: Key.self, item: item, decoder: self))
        default:
            throw FieldCodingError("expected a Dictionary or Item at \(pathString), got \(shapeName)")
        }
    }

    public func unkeyedContainer() throws -> UnkeyedDecodingContainer {
        switch node {
        case .list(let l):
            return UnkeyedContainer(members: l.members, decoder: self)
        case .innerList(let il):
            return UnkeyedContainer(members: il.items.map { Member(item: $0) }, decoder: self)
        default:
            throw FieldCodingError("expected a List or Inner List at \(pathString), got \(shapeName)")
        }
    }

    public func singleValueContainer() throws -> SingleValueDecodingContainer {
        switch node {
        case .bare(let bare):
            return SingleContainer(bare: bare, decoder: self)
        case .item(let item):
            // An Item's value is its bare value; parameters are ignored here.
            return SingleContainer(bare: item.value, decoder: self)
        default:
            throw FieldCodingError("expected a bare item at \(pathString), got \(shapeName)")
        }
    }

    // MARK: - Helpers

    var pathString: String {
        codingPath.map { $0.stringValue }.joined(separator: ".")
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
    func child(_ child: Node, key: CodingKey?) -> StructuredFieldDecoder {
        var path = codingPath
        if let key { path.append(key) }
        return StructuredFieldDecoder(node: child, codingPath: path)
    }
}

// MARK: - Keyed container

private struct KeyedContainer<Key: CodingKey>: KeyedDecodingContainerProtocol {
    let decoder: StructuredFieldDecoder
    let codingPath: [CodingKey]
    let allKeys: [Key]
    private let dictionary: Dictionary?
    private let item: Item?

    init(keyed: Key.Type, dictionary: Dictionary, decoder: StructuredFieldDecoder) {
        self.dictionary = dictionary
        self.item = nil
        self.decoder = decoder
        self.codingPath = decoder.codingPath
        self.allKeys = dictionary.entries.compactMap { Key(stringValue: $0.key) }
    }

    init(keyed: Key.Type, item: Item, decoder: StructuredFieldDecoder) {
        self.dictionary = nil
        self.item = item
        self.decoder = decoder
        self.codingPath = decoder.codingPath
        var keys: [Key] = []
        if let v = Key(stringValue: "value") { keys.append(v) }
        for p in item.parameters.entries {
            if let k = Key(stringValue: p.key) { keys.append(k) }
        }
        self.allKeys = keys
    }

    var count: Int { allKeys.count }

    func nestedContainer<NestedKey: CodingKey>(keyedBy type: NestedKey.Type, forKey key: Key) throws -> KeyedDecodingContainer<NestedKey> {
        let node = try node(forKey: key)
        let child = decoder.child(node, key: key)
        return try child.container(keyedBy: type)
    }

    func nestedUnkeyedContainer(forKey key: Key) throws -> UnkeyedDecodingContainer {
        let node = try node(forKey: key)
        let child = decoder.child(node, key: key)
        return try child.unkeyedContainer()
    }

    func container<NestedKey: CodingKey>(keyedBy type: NestedKey.Type, forKey key: Key) throws -> KeyedDecodingContainer<NestedKey> {
        let node = try node(forKey: key)
        let child = decoder.child(node, key: key)
        return try child.container(keyedBy: type)
    }

    func superDecoder() throws -> Decoder {
        throw FieldCodingError("superDecoder is not supported")
    }

    func superDecoder(forKey key: Key) throws -> Decoder {
        throw FieldCodingError("superDecoder(forKey:) is not supported")
    }

    func decodeNil(forKey key: Key) throws -> Bool {
        !contains(key)
    }

    func decode(_ type: Bool.Type, forKey key: Key) throws -> Bool {
        try decodeBare(forKey: key, as: Bool.self)
    }

    func decode(_ type: String.Type, forKey key: Key) throws -> String {
        try decodeBare(forKey: key, as: String.self)
    }

    func decode(_ type: Double.Type, forKey key: Key) throws -> Double {
        try decodeBare(forKey: key, as: Double.self)
    }

    func decode(_ type: Float.Type, forKey key: Key) throws -> Float {
        try decodeBare(forKey: key, as: Float.self)
    }

    func decode(_ type: Int.Type, forKey key: Key) throws -> Int {
        try decodeBare(forKey: key, as: Int.self)
    }

    func decode(_ type: Int8.Type, forKey key: Key) throws -> Int8 {
        try decodeBare(forKey: key, as: Int8.self)
    }

    func decode(_ type: Int16.Type, forKey key: Key) throws -> Int16 {
        try decodeBare(forKey: key, as: Int16.self)
    }

    func decode(_ type: Int32.Type, forKey key: Key) throws -> Int32 {
        try decodeBare(forKey: key, as: Int32.self)
    }

    func decode(_ type: Int64.Type, forKey key: Key) throws -> Int64 {
        try decodeBare(forKey: key, as: Int64.self)
    }

    func decode(_ type: UInt.Type, forKey key: Key) throws -> UInt {
        try decodeBare(forKey: key, as: UInt.self)
    }

    func decode(_ type: UInt8.Type, forKey key: Key) throws -> UInt8 {
        try decodeBare(forKey: key, as: UInt8.self)
    }

    func decode(_ type: UInt16.Type, forKey key: Key) throws -> UInt16 {
        try decodeBare(forKey: key, as: UInt16.self)
    }

    func decode(_ type: UInt32.Type, forKey key: Key) throws -> UInt32 {
        try decodeBare(forKey: key, as: UInt32.self)
    }

    func decode(_ type: UInt64.Type, forKey key: Key) throws -> UInt64 {
        try decodeBare(forKey: key, as: UInt64.self)
    }

    func decode<T: Decodable>(_ type: T.Type, forKey key: Key) throws -> T {
        let node = try node(forKey: key)
        // A Token, Display String, Decimal, Date or Data is a bare item, not
        // a keyed struct, so route it through BareValue.decode instead of
        // synthesized Codable.
        if (type == Token.self || type == DisplayString.self || type == Decimal.self
            || type == Date.self || type == Data.self), case .bare(let bare) = node {
            return try BareValue.decode(bare, as: type, path: decoder.pathString)
        }
        let child = decoder.child(node, key: key)
        return try T(from: child)
    }

    // MARK: - Internal

    public func contains(_ key: Key) -> Bool {
        if let dict = dictionary {
            return dict.value(forKey: key.stringValue) != nil
        } else if let item = item {
            if key.stringValue == "value" { return true }
            return item.parameters.value(forKey: key.stringValue) != nil
        }
        return false
    }

    /// The node for a key.
    private func node(forKey key: Key) throws -> StructuredFieldDecoder.Node {
        if let dict = dictionary {
            guard let member = dict.value(forKey: key.stringValue) else {
                throw FieldCodingError("missing key \(key.stringValue) at \(decoder.pathString)")
            }
            return node(from: member)
        } else if let item = item {
            if key.stringValue == "value" {
                return .bare(item.value)
            }
            guard let param = item.parameters.value(forKey: key.stringValue) else {
                throw FieldCodingError("missing parameter \(key.stringValue) at \(decoder.pathString)")
            }
            return .bare(param)
        }
        throw FieldCodingError("no value for key \(key.stringValue) at \(decoder.pathString)")
    }

    private func node(from member: Member) -> StructuredFieldDecoder.Node {
        switch member {
        case .item(let i): return .item(i)
        case .innerList(let il): return .innerList(il)
        }
    }

    /// Decode a bare item of a specific Swift type from a key.
    private func decodeBare<T: Decodable>(forKey key: Key, as type: T.Type) throws -> T {
        let bare: BareItem
        if let dict = dictionary {
            guard let member = dict.value(forKey: key.stringValue) else {
                throw FieldCodingError("missing key \(key.stringValue) at \(decoder.pathString)")
            }
            guard case .item(let i) = member else {
                throw FieldCodingError("key \(key.stringValue) is not a bare item at \(decoder.pathString)")
            }
            bare = i.value
        } else if let item = item {
            if key.stringValue == "value" {
                bare = item.value
            } else {
                guard let p = item.parameters.value(forKey: key.stringValue) else {
                    throw FieldCodingError("missing parameter \(key.stringValue) at \(decoder.pathString)")
                }
                bare = p
            }
        } else {
            throw FieldCodingError("no value for key \(key.stringValue) at \(decoder.pathString)")
        }
        let child = decoder.child(.bare(bare), key: key)
        return try T(from: child)
    }
}

// MARK: - Unkeyed container

private struct UnkeyedContainer: UnkeyedDecodingContainer {
    let decoder: StructuredFieldDecoder
    let codingPath: [CodingKey]
    let members: [Member]
    let index: IndexBox

    init(members: [Member], decoder: StructuredFieldDecoder) {
        self.members = members
        self.decoder = decoder
        self.codingPath = decoder.codingPath
        self.index = IndexBox()
    }

    var count: Int? { members.count }
    var isAtEnd: Bool { index.value >= members.count }
    var currentIndex: Int { index.value }

    func nestedContainer<NestedKey: CodingKey>(keyedBy type: NestedKey.Type) throws -> KeyedDecodingContainer<NestedKey> {
        throw FieldCodingError("nested keyed containers are not supported")
    }

    func nestedUnkeyedContainer() throws -> UnkeyedDecodingContainer {
        throw FieldCodingError("nested unkeyed containers are not supported")
    }

    func superDecoder() throws -> Decoder {
        throw FieldCodingError("superDecoder is not supported")
    }

    func decodeNil() throws -> Bool { false }

    func decode(_ type: Bool.Type) throws -> Bool {
        try decodeBare(as: Bool.self)
    }

    func decode(_ type: String.Type) throws -> String {
        try decodeBare(as: String.self)
    }

    func decode(_ type: Double.Type) throws -> Double {
        try decodeBare(as: Double.self)
    }

    func decode(_ type: Float.Type) throws -> Float {
        try decodeBare(as: Float.self)
    }

    func decode(_ type: Int.Type) throws -> Int {
        try decodeBare(as: Int.self)
    }

    func decode(_ type: Int8.Type) throws -> Int8 {
        try decodeBare(as: Int8.self)
    }

    func decode(_ type: Int16.Type) throws -> Int16 {
        try decodeBare(as: Int16.self)
    }

    func decode(_ type: Int32.Type) throws -> Int32 {
        try decodeBare(as: Int32.self)
    }

    func decode(_ type: Int64.Type) throws -> Int64 {
        try decodeBare(as: Int64.self)
    }

    func decode(_ type: UInt.Type) throws -> UInt {
        try decodeBare(as: UInt.self)
    }

    func decode(_ type: UInt8.Type) throws -> UInt8 {
        try decodeBare(as: UInt8.self)
    }

    func decode(_ type: UInt16.Type) throws -> UInt16 {
        try decodeBare(as: UInt16.self)
    }

    func decode(_ type: UInt32.Type) throws -> UInt32 {
        try decodeBare(as: UInt32.self)
    }

    func decode(_ type: UInt64.Type) throws -> UInt64 {
        try decodeBare(as: UInt64.self)
    }

    func decode<T: Decodable>(_ type: T.Type) throws -> T {
        let member = members[currentIndex]
        index.value += 1
        // A Token, Display String, Decimal, Date or Data is a bare item, not
        // a keyed struct, so route it through BareValue.decode instead of
        // synthesized Codable.
        if type == Token.self || type == DisplayString.self || type == Decimal.self
            || type == Date.self || type == Data.self {
            guard case .item(let i) = member else {
                throw FieldCodingError("expected a bare item in list at \(decoder.pathString)")
            }
            return try BareValue.decode(i.value, as: type, path: decoder.pathString)
        }
        let node: StructuredFieldDecoder.Node
        switch member {
        case .item(let i): node = .item(i)
        case .innerList(let il): node = .innerList(il)
        }
        let child = decoder.child(node, key: AnyCodingKey(index: currentIndex))
        return try T(from: child)
    }

    private func decodeBare<T: Decodable>(as type: T.Type) throws -> T {
        let member = members[currentIndex]
        index.value += 1
        guard case .item(let i) = member else {
            throw FieldCodingError("expected a bare item in list at \(decoder.pathString)")
        }
        let child = decoder.child(.bare(i.value), key: AnyCodingKey(index: currentIndex))
        return try T(from: child)
    }
}

/// A mutable index box for the unkeyed container.
private final class IndexBox {
    var value: Int = 0
}

// MARK: - Single-value container

private struct SingleContainer: SingleValueDecodingContainer {
    let decoder: StructuredFieldDecoder
    let codingPath: [CodingKey]
    let bare: BareItem

    init(bare: BareItem, decoder: StructuredFieldDecoder) {
        self.bare = bare
        self.decoder = decoder
        self.codingPath = decoder.codingPath
    }

    func decodeNil() -> Bool { false }

    func decode(_ type: Bool.Type) throws -> Bool {
        try BareValue.decode(bare, as: Bool.self, path: decoder.pathString)
    }

    func decode(_ type: String.Type) throws -> String {
        try BareValue.decode(bare, as: String.self, path: decoder.pathString)
    }

    func decode(_ type: Double.Type) throws -> Double {
        try BareValue.decode(bare, as: Double.self, path: decoder.pathString)
    }

    func decode(_ type: Float.Type) throws -> Float {
        try BareValue.decode(bare, as: Float.self, path: decoder.pathString)
    }

    func decode(_ type: Int.Type) throws -> Int {
        try BareValue.decode(bare, as: Int.self, path: decoder.pathString)
    }

    func decode(_ type: Int8.Type) throws -> Int8 {
        try BareValue.decode(bare, as: Int8.self, path: decoder.pathString)
    }

    func decode(_ type: Int16.Type) throws -> Int16 {
        try BareValue.decode(bare, as: Int16.self, path: decoder.pathString)
    }

    func decode(_ type: Int32.Type) throws -> Int32 {
        try BareValue.decode(bare, as: Int32.self, path: decoder.pathString)
    }

    func decode(_ type: Int64.Type) throws -> Int64 {
        try BareValue.decode(bare, as: Int64.self, path: decoder.pathString)
    }

    func decode(_ type: UInt.Type) throws -> UInt {
        try BareValue.decode(bare, as: UInt.self, path: decoder.pathString)
    }

    func decode(_ type: UInt8.Type) throws -> UInt8 {
        try BareValue.decode(bare, as: UInt8.self, path: decoder.pathString)
    }

    func decode(_ type: UInt16.Type) throws -> UInt16 {
        try BareValue.decode(bare, as: UInt16.self, path: decoder.pathString)
    }

    func decode(_ type: UInt32.Type) throws -> UInt32 {
        try BareValue.decode(bare, as: UInt32.self, path: decoder.pathString)
    }

    func decode(_ type: UInt64.Type) throws -> UInt64 {
        try BareValue.decode(bare, as: UInt64.self, path: decoder.pathString)
    }

    func decode<T: Decodable>(_ type: T.Type) throws -> T {
        let child = StructuredFieldDecoder(node: .bare(bare), codingPath: decoder.codingPath)
        return try T(from: child)
    }
}

// MARK: - Bare value decoding

enum BareValue {
    static func decode<T>(_ bare: BareItem, as type: T.Type, path: String) throws -> T {
        if type == Bool.self, case .boolean(let b) = bare {
            return b as! T
        }
        if type == String.self, case .string(let s) = bare {
            return s as! T
        }
        if type == Int.self, case .integer(let i) = bare {
            return i as! T
        }
        if type == Int8.self, case .integer(let i) = bare {
            guard let v = Int8(exactly: i) else { throw FieldCodingError("integer \(i) out of Int8 range at \(path)") }
            return v as! T
        }
        if type == Int16.self, case .integer(let i) = bare {
            guard let v = Int16(exactly: i) else { throw FieldCodingError("integer \(i) out of Int16 range at \(path)") }
            return v as! T
        }
        if type == Int32.self, case .integer(let i) = bare {
            guard let v = Int32(exactly: i) else { throw FieldCodingError("integer \(i) out of Int32 range at \(path)") }
            return v as! T
        }
        if type == Int64.self, case .integer(let i) = bare {
            guard let v = Int64(exactly: i) else { throw FieldCodingError("integer \(i) out of Int64 range at \(path)") }
            return v as! T
        }
        if type == UInt.self, case .integer(let i) = bare {
            guard let v = UInt(exactly: i) else { throw FieldCodingError("integer \(i) out of UInt range at \(path)") }
            return v as! T
        }
        if type == UInt8.self, case .integer(let i) = bare {
            guard let v = UInt8(exactly: i) else { throw FieldCodingError("integer \(i) out of UInt8 range at \(path)") }
            return v as! T
        }
        if type == UInt16.self, case .integer(let i) = bare {
            guard let v = UInt16(exactly: i) else { throw FieldCodingError("integer \(i) out of UInt16 range at \(path)") }
            return v as! T
        }
        if type == UInt32.self, case .integer(let i) = bare {
            guard let v = UInt32(exactly: i) else { throw FieldCodingError("integer \(i) out of UInt32 range at \(path)") }
            return v as! T
        }
        if type == UInt64.self, case .integer(let i) = bare {
            guard let v = UInt64(exactly: i) else { throw FieldCodingError("integer \(i) out of UInt64 range at \(path)") }
            return v as! T
        }
        if type == Double.self {
            switch bare {
            case .decimal(let d): return d.doubleValue as! T
            case .integer(let i): return Double(i) as! T
            default: break
            }
        }
        if type == Float.self {
            switch bare {
            case .decimal(let d): return Float(d.doubleValue) as! T
            case .integer(let i): return Float(i) as! T
            default: break
            }
        }
        if type == Date.self, case .date(let seconds) = bare {
            return Date(timeIntervalSince1970: TimeInterval(seconds)) as! T
        }
        if type == Data.self, case .byteSequence(let data) = bare {
            return data as! T
        }
        if type == Decimal.self, case .decimal(let d) = bare {
            guard let decimal = Decimal(string: d.description, locale: Locale(identifier: "en_US_POSIX")) else {
                throw FieldCodingError("cannot decode Decimal from \(d) at \(path)")
            }
            return decimal as! T
        }
        if type == Token.self, case .token(let t) = bare {
            return Token(unchecked: t) as! T
        }
        if type == DisplayString.self, case .displayString(let s) = bare {
            return DisplayString(rawValue: s) as! T
        }
        throw FieldCodingError("cannot decode \(String(describing: type)) from \(bare) at \(path)")
    }
}

// MARK: - Coding key for array indices

struct AnyCodingKey: CodingKey {
    let index: Int
    var intValue: Int? { index }
    var stringValue: String { "\(index)" }
    init(index: Int) { self.index = index }
    init?(intValue: Int) { self.init(index: intValue) }
    init?(stringValue: String) {
        guard let i = Int(stringValue) else { return nil }
        self.init(index: i)
    }
}
