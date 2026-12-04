import Foundation

// MARK: - Unkeyed container

struct DecoderUnkeyedContainer: UnkeyedDecodingContainer {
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
        let position = currentIndex
        let member = try nextMember()
        // A Token, Display String, Decimal, Date or Data is a bare item, not
        // a keyed struct, so route it through BareValue.decode instead of
        // synthesized Codable.
        if BareValue.isBareType(type) {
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
        let child = decoder.child(node, key: AnyCodingKey(index: position))
        return try T(from: child)
    }

    /// The member at the current index, which then advances; throws when
    /// the container is at its end.
    private func nextMember() throws -> Member {
        guard !isAtEnd else {
            throw FieldCodingError("no more members (there are \(members.count)) at \(decoder.pathString)")
        }
        defer { index.value += 1 }
        return members[currentIndex]
    }

    private func decodeBare<T: Decodable>(as type: T.Type) throws -> T {
        let position = currentIndex
        let member = try nextMember()
        guard case .item(let i) = member else {
            throw FieldCodingError("expected a bare item in list at \(decoder.pathString)")
        }
        let child = decoder.child(.bare(i.value), key: AnyCodingKey(index: position))
        return try T(from: child)
    }
}

/// A mutable index box for the unkeyed container.
final class IndexBox {
    var value: Int = 0
}

// MARK: - Single-value container

struct DecoderSingleContainer: SingleValueDecodingContainer {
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
        if BareValue.isBareType(type) {
            return try BareValue.decode(bare, as: type, path: decoder.pathString)
        }
        let child = StructuredFieldDecoder(node: .bare(bare), codingPath: decoder.codingPath)
        return try T(from: child)
    }
}
