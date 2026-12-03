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
///   properties become parameters).
public struct StructuredFieldEncoder: Encoder {
    /// A node in the value tree being built.
    public enum Node {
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
        let box = Box()
        storage.current = box
        return KeyedEncodingContainer(KeyedContainer(keyed: Key.self, box: box, encoder: self))
    }

    public func unkeyedContainer() -> UnkeyedEncodingContainer {
        let box = Box()
        storage.current = box
        return UnkeyedContainer(box: box, encoder: self)
    }

    public func singleValueContainer() -> SingleValueEncodingContainer {
        let box = Box()
        storage.current = box
        return SingleContainer(box: box, encoder: self)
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
        guard let box = storage.current, let node = box.makeNode() else {
            throw FieldCodingError("no value was encoded")
        }
        return node
    }
}

// MARK: - Shared box

extension StructuredFieldEncoder {
    /// A reference-type holder for the box currently being built. The
    /// encoder is a value type, so containers (also value types) share this
    /// reference to read and write the in-progress node.
    final class Storage {
        var current: Box?
        init() {}
    }

    /// A reference-type box that accumulates the node being built.
    final class Box {
        var node: Node?
        // Keyed: entries in order, plus whether a `value` key was seen.
        var keyedEntries: [(key: String, node: Node)] = []
        var hasValue = false
        // Unkeyed: members in order.
        var members: [Member] = []
        // Single: the bare item.
        var bare: BareItem?

        init() {}
        init(node: Node) { self.node = node }

        /// Produce the node once all values have been encoded.
        func makeNode() -> Node? {
            if let node { return node }
            if let bare { return .bare(bare) }
            if !keyedEntries.isEmpty {
                // Item if there is a `value` key, else Dictionary.
                if hasValue {
                    guard let valueEntry = keyedEntries.first(where: { $0.key == "value" }) else {
                        return nil
                    }
                    guard case .bare(let valueBare) = valueEntry.node else {
                        return nil
                    }
                    var params: [(key: String, value: BareItem)] = []
                    for entry in keyedEntries where entry.key != "value" {
                        guard case .bare(let pBare) = entry.node else {
                            return nil
                        }
                        params.append((key: entry.key, value: pBare))
                    }
                    guard let parameters = Parameters(entries: params) else { return nil }
                    return .item(Item(value: valueBare, parameters: parameters))
                } else {
                    var dictEntries: [(key: String, value: Member)] = []
                    for entry in keyedEntries {
                        switch entry.node {
                        case .bare(let b):
                            dictEntries.append((key: entry.key, value: .item(Item(value: b, parameters: Parameters()))))
                        case .item(let i):
                            dictEntries.append((key: entry.key, value: .item(i)))
                        case .innerList(let il):
                            dictEntries.append((key: entry.key, value: .innerList(InnerList(items: il.items, parameters: il.parameters))))
                        case .list, .dictionary:
                            return nil
                        }
                    }
                    guard let dict = Dictionary(entries: dictEntries) else { return nil }
                    return .dictionary(dict)
                }
            }
            if !members.isEmpty {
                // Inner list (nested) — a top-level list is handled by the
                // caller wrapping this in a List.
                var items: [Item] = []
                var ok = true
                for m in members {
                    if case .item(let i) = m { items.append(i) } else { ok = false; break }
                }
                guard ok else { return nil }
                // A nested unkeyed container is an Inner List with no params.
                return .innerList(InnerList(items: items, parameters: Parameters()))
            }
            return nil
        }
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

// MARK: - Keyed container

private struct KeyedContainer<Key: CodingKey>: KeyedEncodingContainerProtocol {
    let box: StructuredFieldEncoder.Box
    let encoder: StructuredFieldEncoder
    let codingPath: [CodingKey]

    init(keyed: Key.Type, box: StructuredFieldEncoder.Box, encoder: StructuredFieldEncoder) {
        self.box = box
        self.encoder = encoder
        self.codingPath = encoder.codingPath
    }

    mutating func encodeNil(forKey key: Key) throws {
        // Absent: record nothing.
    }

    mutating func encode(_ value: Bool, forKey key: Key) throws {
        try append(.boolean(value), forKey: key)
    }

    mutating func encode(_ value: String, forKey key: Key) throws {
        try append(.string(value), forKey: key)
    }

    mutating func encode(_ value: Double, forKey key: Key) throws {
        try append(try decimal(from: value), forKey: key)
    }

    mutating func encode(_ value: Float, forKey key: Key) throws {
        try append(try decimal(from: value), forKey: key)
    }

    mutating func encode(_ value: Int, forKey key: Key) throws {
        try append(.integer(value), forKey: key)
    }

    mutating func encode(_ value: Int8, forKey key: Key) throws {
        try append(.integer(Int(value)), forKey: key)
    }

    mutating func encode(_ value: Int16, forKey key: Key) throws {
        try append(.integer(Int(value)), forKey: key)
    }

    mutating func encode(_ value: Int32, forKey key: Key) throws {
        try append(.integer(Int(value)), forKey: key)
    }

    mutating func encode(_ value: Int64, forKey key: Key) throws {
        try append(.integer(Int(value)), forKey: key)
    }

    mutating func encode(_ value: UInt, forKey key: Key) throws {
        try append(.integer(Int(value)), forKey: key)
    }

    mutating func encode(_ value: UInt8, forKey key: Key) throws {
        try append(.integer(Int(value)), forKey: key)
    }

    mutating func encode(_ value: UInt16, forKey key: Key) throws {
        try append(.integer(Int(value)), forKey: key)
    }

    mutating func encode(_ value: UInt32, forKey key: Key) throws {
        try append(.integer(Int(value)), forKey: key)
    }

    mutating func encode(_ value: UInt64, forKey key: Key) throws {
        try append(.integer(Int(value)), forKey: key)
    }

    mutating func encode<T: Encodable>(_ value: T, forKey key: Key) throws {
        let node = try encodeNode(value)
        box.keyedEntries.append((key.stringValue, node))
        if key.stringValue == "value" { box.hasValue = true }
    }

    mutating func nestedContainer<NestedKey: CodingKey>(keyedBy type: NestedKey.Type, forKey key: Key) -> KeyedEncodingContainer<NestedKey> {
        fatalError("nested keyed containers are not supported")
    }

    mutating func nestedUnkeyedContainer(forKey key: Key) -> UnkeyedEncodingContainer {
        let childBox = StructuredFieldEncoder.Box()
        let child = encoder.child(.innerList(InnerList(items: [], parameters: Parameters())), key: key)
        child.storage.current = childBox
        return UnkeyedContainer(box: childBox, encoder: child)
    }

    mutating func superEncoder() -> Encoder {
        fatalError("superEncoder is not supported")
    }

    mutating func superEncoder(forKey key: Key) -> Encoder {
        fatalError("superEncoder is not supported")
    }

    // MARK: - Internal

    private mutating func append(_ bare: BareItem, forKey key: Key) throws {
        box.keyedEntries.append((key.stringValue, .bare(bare)))
        if key.stringValue == "value" { box.hasValue = true }
    }

    /// Encode an arbitrary value into a node.
    func encodeNode<T: Encodable>(_ value: T) throws -> StructuredFieldEncoder.Node {
        if let token = value as? Token {
            guard let t = BareItem(token: token.rawValue) else {
                throw FieldCodingError("invalid token \(token.rawValue) at \(encoder.pathString)")
            }
            return .bare(t)
        }
        if let ds = value as? DisplayString {
            return .bare(.displayString(ds.rawValue))
        }
        if let s = value as? String {
            guard let str = BareItem(string: s) else {
                throw FieldCodingError("invalid string \(s) at \(encoder.pathString)")
            }
            return .bare(str)
        }
        if let d = value as? Decimal {
            guard let dv = DecimalValue(decimal: d) else {
                throw FieldCodingError("decimal \(d) out of range at \(encoder.pathString)")
            }
            return .bare(.decimal(dv))
        }
        if let date = value as? Date {
            return .bare(.date(Int(date.timeIntervalSince1970.rounded())))
        }
        if let data = value as? Data {
            return .bare(.byteSequence(data))
        }
        let child = StructuredFieldEncoder(node: .bare(.boolean(false)), codingPath: encoder.codingPath)
        try value.encode(to: child)
        return try child.finish()
    }

    private func decimal(from value: Double) throws -> BareItem {
        let d = Decimal(value)
        guard let dv = DecimalValue(decimal: d) else {
            throw FieldCodingError("decimal \(d) out of range at \(encoder.pathString)")
        }
        return .decimal(dv)
    }

    private func decimal(from value: Float) throws -> BareItem {
        let d = Decimal(Double(value))
        guard let dv = DecimalValue(decimal: d) else {
            throw FieldCodingError("decimal \(d) out of range at \(encoder.pathString)")
        }
        return .decimal(dv)
    }
}

// MARK: - Unkeyed container

private struct UnkeyedContainer: UnkeyedEncodingContainer {
    let box: StructuredFieldEncoder.Box
    let encoder: StructuredFieldEncoder
    let codingPath: [CodingKey]

    init(box: StructuredFieldEncoder.Box, encoder: StructuredFieldEncoder) {
        self.box = box
        self.encoder = encoder
        self.codingPath = encoder.codingPath
    }

    var count: Int { box.members.count }

    mutating func encodeNil() throws {}

    mutating func encode(_ value: Bool) throws {
        try appendBare(.boolean(value))
    }

    mutating func encode(_ value: String) throws {
        try appendBare(.string(value))
    }

    mutating func encode(_ value: Double) throws {
        try appendBare(try decimal(from: value))
    }

    mutating func encode(_ value: Float) throws {
        try appendBare(try decimal(from: value))
    }

    mutating func encode(_ value: Int) throws {
        try appendBare(.integer(value))
    }

    mutating func encode(_ value: Int8) throws {
        try appendBare(.integer(Int(value)))
    }

    mutating func encode(_ value: Int16) throws {
        try appendBare(.integer(Int(value)))
    }

    mutating func encode(_ value: Int32) throws {
        try appendBare(.integer(Int(value)))
    }

    mutating func encode(_ value: Int64) throws {
        try appendBare(.integer(Int(value)))
    }

    mutating func encode(_ value: UInt) throws {
        try appendBare(.integer(Int(value)))
    }

    mutating func encode(_ value: UInt8) throws {
        try appendBare(.integer(Int(value)))
    }

    mutating func encode(_ value: UInt16) throws {
        try appendBare(.integer(Int(value)))
    }

    mutating func encode(_ value: UInt32) throws {
        try appendBare(.integer(Int(value)))
    }

    mutating func encode(_ value: UInt64) throws {
        try appendBare(.integer(Int(value)))
    }

    mutating func encode<T: Encodable>(_ value: T) throws {
        let node = try encodeNode(value)
        switch node {
        case .item(let i): box.members.append(.item(i))
        case .innerList(let il): box.members.append(.innerList(il))
        case .bare(let b): box.members.append(.item(Item(value: b, parameters: Parameters())))
        case .list, .dictionary:
            throw FieldCodingError("a List or Dictionary cannot be an element of a list at \(encoder.pathString)")
        }
    }

    mutating func nestedContainer<NestedKey: CodingKey>(keyedBy type: NestedKey.Type) -> KeyedEncodingContainer<NestedKey> {
        fatalError("nested keyed containers are not supported")
    }

    mutating func nestedUnkeyedContainer() -> UnkeyedEncodingContainer {
        fatalError("nested unkeyed containers are not supported")
    }

    mutating func superEncoder() -> Encoder {
        fatalError("superEncoder is not supported")
    }

    // MARK: - Internal

    private mutating func appendBare(_ bare: BareItem) throws {
        box.members.append(.item(Item(value: bare, parameters: Parameters())))
    }

    func encodeNode<T: Encodable>(_ value: T) throws -> StructuredFieldEncoder.Node {
        if let token = value as? Token {
            guard let t = BareItem(token: token.rawValue) else {
                throw FieldCodingError("invalid token \(token.rawValue) at \(encoder.pathString)")
            }
            return .bare(t)
        }
        if let ds = value as? DisplayString {
            return .bare(.displayString(ds.rawValue))
        }
        if let s = value as? String {
            guard let str = BareItem(string: s) else {
                throw FieldCodingError("invalid string \(s) at \(encoder.pathString)")
            }
            return .bare(str)
        }
        if let d = value as? Decimal {
            guard let dv = DecimalValue(decimal: d) else {
                throw FieldCodingError("decimal \(d) out of range at \(encoder.pathString)")
            }
            return .bare(.decimal(dv))
        }
        if let date = value as? Date {
            return .bare(.date(Int(date.timeIntervalSince1970.rounded())))
        }
        if let data = value as? Data {
            return .bare(.byteSequence(data))
        }
        let child = StructuredFieldEncoder(node: .bare(.boolean(false)), codingPath: encoder.codingPath)
        try value.encode(to: child)
        return try child.finish()
    }

    private func decimal(from value: Double) throws -> BareItem {
        let d = Decimal(value)
        guard let dv = DecimalValue(decimal: d) else {
            throw FieldCodingError("decimal \(d) out of range at \(encoder.pathString)")
        }
        return .decimal(dv)
    }

    private func decimal(from value: Float) throws -> BareItem {
        let d = Decimal(Double(value))
        guard let dv = DecimalValue(decimal: d) else {
            throw FieldCodingError("decimal \(d) out of range at \(encoder.pathString)")
        }
        return .decimal(dv)
    }
}

// MARK: - Single-value container

private struct SingleContainer: SingleValueEncodingContainer {
    let box: StructuredFieldEncoder.Box
    let encoder: StructuredFieldEncoder
    let codingPath: [CodingKey]

    init(box: StructuredFieldEncoder.Box, encoder: StructuredFieldEncoder) {
        self.box = box
        self.encoder = encoder
        self.codingPath = encoder.codingPath
    }

    mutating func encodeNil() throws {}

    mutating func encode(_ value: Bool) throws {
        try setBare(.boolean(value))
    }

    mutating func encode(_ value: String) throws {
        try setBare(.string(value))
    }

    mutating func encode(_ value: Double) throws {
        try setBare(try decimal(from: value))
    }

    mutating func encode(_ value: Float) throws {
        try setBare(try decimal(from: value))
    }

    mutating func encode(_ value: Int) throws {
        try setBare(.integer(value))
    }

    mutating func encode(_ value: Int8) throws {
        try setBare(.integer(Int(value)))
    }

    mutating func encode(_ value: Int16) throws {
        try setBare(.integer(Int(value)))
    }

    mutating func encode(_ value: Int32) throws {
        try setBare(.integer(Int(value)))
    }

    mutating func encode(_ value: Int64) throws {
        try setBare(.integer(Int(value)))
    }

    mutating func encode(_ value: UInt) throws {
        try setBare(.integer(Int(value)))
    }

    mutating func encode(_ value: UInt8) throws {
        try setBare(.integer(Int(value)))
    }

    mutating func encode(_ value: UInt16) throws {
        try setBare(.integer(Int(value)))
    }

    mutating func encode(_ value: UInt32) throws {
        try setBare(.integer(Int(value)))
    }

    mutating func encode(_ value: UInt64) throws {
        try setBare(.integer(Int(value)))
    }

    mutating func encode<T: Encodable>(_ value: T) throws {
        if let token = value as? Token {
            guard let t = BareItem(token: token.rawValue) else {
                throw FieldCodingError("invalid token \(token.rawValue) at \(encoder.pathString)")
            }
            try setBare(t)
            return
        }
        if let ds = value as? DisplayString {
            try setBare(.displayString(ds.rawValue))
            return
        }
        if let s = value as? String {
            guard let str = BareItem(string: s) else {
                throw FieldCodingError("invalid string \(s) at \(encoder.pathString)")
            }
            try setBare(str)
            return
        }
        if let d = value as? Decimal {
            guard let dv = DecimalValue(decimal: d) else {
                throw FieldCodingError("decimal \(d) out of range at \(encoder.pathString)")
            }
            try setBare(.decimal(dv))
            return
        }
        if let date = value as? Date {
            try setBare(.date(Int(date.timeIntervalSince1970.rounded())))
            return
        }
        if let data = value as? Data {
            try setBare(.byteSequence(data))
            return
        }
        let child = StructuredFieldEncoder(node: .bare(.boolean(false)), codingPath: encoder.codingPath)
        try value.encode(to: child)
        let node = try child.finish()
        guard case .bare(let b) = node else {
            throw FieldCodingError("expected a bare item at \(encoder.pathString)")
        }
        try setBare(b)
    }

    private mutating func setBare(_ bare: BareItem) throws {
        box.bare = bare
    }

    private func decimal(from value: Double) throws -> BareItem {
        let d = Decimal(value)
        guard let dv = DecimalValue(decimal: d) else {
            throw FieldCodingError("decimal \(d) out of range at \(encoder.pathString)")
        }
        return .decimal(dv)
    }

    private func decimal(from value: Float) throws -> BareItem {
        let d = Decimal(Double(value))
        guard let dv = DecimalValue(decimal: d) else {
            throw FieldCodingError("decimal \(d) out of range at \(encoder.pathString)")
        }
        return .decimal(dv)
    }
}
