import Foundation

// MARK: - Keyed container

struct EncoderKeyedContainer<Key: CodingKey>: KeyedEncodingContainerProtocol {
    let box: StructuredFieldEncoder.Box
    let encoder: StructuredFieldEncoder
    let codingPath: [CodingKey]

    init(box: StructuredFieldEncoder.Box, encoder: StructuredFieldEncoder) {
        self.box = box
        self.encoder = encoder
        self.codingPath = encoder.codingPath
    }

    mutating func encodeNil(forKey key: Key) throws {}
    mutating func encode(_ value: Bool, forKey key: Key) throws { record(.bare(.boolean(value)), key) }
    mutating func encode(_ value: String, forKey key: Key) throws { try encodeValue(value, key) }
    mutating func encode(_ value: Double, forKey key: Key) throws { record(.bare(try encoder.decimalBare(value)), key) }
    mutating func encode(_ value: Float, forKey key: Key) throws { record(.bare(try encoder.decimalBare(value)), key) }
    mutating func encode(_ value: Int, forKey key: Key) throws { try encodeInteger(value, key) }
    mutating func encode(_ value: Int8, forKey key: Key) throws { try encodeInteger(value, key) }
    mutating func encode(_ value: Int16, forKey key: Key) throws { try encodeInteger(value, key) }
    mutating func encode(_ value: Int32, forKey key: Key) throws { try encodeInteger(value, key) }
    mutating func encode(_ value: Int64, forKey key: Key) throws { try encodeInteger(value, key) }
    mutating func encode(_ value: UInt, forKey key: Key) throws { try encodeInteger(value, key) }
    mutating func encode(_ value: UInt8, forKey key: Key) throws { try encodeInteger(value, key) }
    mutating func encode(_ value: UInt16, forKey key: Key) throws { try encodeInteger(value, key) }
    mutating func encode(_ value: UInt32, forKey key: Key) throws { try encodeInteger(value, key) }
    mutating func encode(_ value: UInt64, forKey key: Key) throws { try encodeInteger(value, key) }

    mutating func encode<T: Encodable>(_ value: T, forKey key: Key) throws {
        try encodeValue(value, key)
    }

    mutating func nestedContainer<NestedKey: CodingKey>(keyedBy type: NestedKey.Type, forKey key: Key) -> KeyedEncodingContainer<NestedKey> {
        box.error = FieldCodingError("nested keyed containers are not supported at \(encoder.pathString)")
        return KeyedEncodingContainer(EncoderKeyedContainer<NestedKey>(box: StructuredFieldEncoder.Box(kind: .keyed), encoder: encoder))
    }

    mutating func nestedUnkeyedContainer(forKey key: Key) -> UnkeyedEncodingContainer {
        let childBox = StructuredFieldEncoder.Box(kind: .unkeyed)
        let child = encoder.child(.innerList(InnerList(items: [])), key: key)
        child.storage.current = childBox
        box.keyedEntries.append(.init(key: key.stringValue, node: nil, child: childBox))
        if key.stringValue == "value" { box.hasValue = true }
        return EncoderUnkeyedContainer(box: childBox, encoder: child)
    }

    mutating func superEncoder() -> Encoder {
        box.error = FieldCodingError("superEncoder is not supported at \(encoder.pathString)")
        return StructuredFieldEncoder(codingPath: codingPath)
    }

    mutating func superEncoder(forKey key: Key) -> Encoder {
        superEncoder()
    }

    private func record(_ node: StructuredFieldEncoder.Node, _ key: Key) {
        box.keyedEntries.append(.init(key: key.stringValue, node: node, child: nil))
        if key.stringValue == "value" { box.hasValue = true }
    }

    private func encodeInteger<T: BinaryInteger>(_ value: T, _ key: Key) throws {
        record(.bare(try encoder.integerBare(value)), key)
    }

    private func encodeValue<T: Encodable>(_ value: T, _ key: Key) throws {
        record(try encoder.encodeNode(value), key)
    }
}

// MARK: - Unkeyed container

struct EncoderUnkeyedContainer: UnkeyedEncodingContainer {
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
    mutating func encode(_ value: Bool) throws { appendBare(.boolean(value)) }
    mutating func encode(_ value: String) throws { try encodeGeneric(value) }
    mutating func encode(_ value: Double) throws { appendBare(try encoder.decimalBare(value)) }
    mutating func encode(_ value: Float) throws { appendBare(try encoder.decimalBare(value)) }
    mutating func encode(_ value: Int) throws { appendBare(try encoder.integerBare(value)) }
    mutating func encode(_ value: Int8) throws { appendBare(try encoder.integerBare(value)) }
    mutating func encode(_ value: Int16) throws { appendBare(try encoder.integerBare(value)) }
    mutating func encode(_ value: Int32) throws { appendBare(try encoder.integerBare(value)) }
    mutating func encode(_ value: Int64) throws { appendBare(try encoder.integerBare(value)) }
    mutating func encode(_ value: UInt) throws { appendBare(try encoder.integerBare(value)) }
    mutating func encode(_ value: UInt8) throws { appendBare(try encoder.integerBare(value)) }
    mutating func encode(_ value: UInt16) throws { appendBare(try encoder.integerBare(value)) }
    mutating func encode(_ value: UInt32) throws { appendBare(try encoder.integerBare(value)) }
    mutating func encode(_ value: UInt64) throws { appendBare(try encoder.integerBare(value)) }

    mutating func encode<T: Encodable>(_ value: T) throws {
        try encodeGeneric(value)
    }

    private mutating func encodeGeneric<T: Encodable>(_ value: T) throws {
        switch try encoder.encodeNode(value) {
        case .item(let i): box.members.append(.item(i))
        case .innerList(let il): box.members.append(.innerList(il))
        case .bare(let b): appendBare(b)
        case .list, .dictionary:
            throw FieldCodingError("a List or Dictionary cannot be an element of a list at \(encoder.pathString)")
        }
    }

    mutating func nestedContainer<NestedKey: CodingKey>(keyedBy type: NestedKey.Type) -> KeyedEncodingContainer<NestedKey> {
        box.error = FieldCodingError("nested keyed containers are not supported at \(encoder.pathString)")
        return KeyedEncodingContainer(EncoderKeyedContainer<NestedKey>(box: StructuredFieldEncoder.Box(kind: .keyed), encoder: encoder))
    }

    mutating func nestedUnkeyedContainer() -> UnkeyedEncodingContainer {
        box.error = FieldCodingError("nested unkeyed containers are not supported at \(encoder.pathString)")
        return EncoderUnkeyedContainer(box: StructuredFieldEncoder.Box(kind: .unkeyed), encoder: encoder)
    }

    mutating func superEncoder() -> Encoder {
        box.error = FieldCodingError("superEncoder is not supported at \(encoder.pathString)")
        return StructuredFieldEncoder(codingPath: codingPath)
    }

    private func appendBare(_ bare: BareItem) {
        box.members.append(.item(Item(value: bare)))
    }
}

// MARK: - Single-value container

struct EncoderSingleContainer: SingleValueEncodingContainer {
    let box: StructuredFieldEncoder.Box
    let encoder: StructuredFieldEncoder
    let codingPath: [CodingKey]

    init(box: StructuredFieldEncoder.Box, encoder: StructuredFieldEncoder) {
        self.box = box
        self.encoder = encoder
        self.codingPath = encoder.codingPath
    }

    mutating func encodeNil() throws {}
    mutating func encode(_ value: Bool) throws { box.bare = .boolean(value) }
    mutating func encode(_ value: String) throws { try encodeGeneric(value) }
    mutating func encode(_ value: Double) throws { box.bare = try encoder.decimalBare(value) }
    mutating func encode(_ value: Float) throws { box.bare = try encoder.decimalBare(value) }
    mutating func encode(_ value: Int) throws { box.bare = try encoder.integerBare(value) }
    mutating func encode(_ value: Int8) throws { box.bare = try encoder.integerBare(value) }
    mutating func encode(_ value: Int16) throws { box.bare = try encoder.integerBare(value) }
    mutating func encode(_ value: Int32) throws { box.bare = try encoder.integerBare(value) }
    mutating func encode(_ value: Int64) throws { box.bare = try encoder.integerBare(value) }
    mutating func encode(_ value: UInt) throws { box.bare = try encoder.integerBare(value) }
    mutating func encode(_ value: UInt8) throws { box.bare = try encoder.integerBare(value) }
    mutating func encode(_ value: UInt16) throws { box.bare = try encoder.integerBare(value) }
    mutating func encode(_ value: UInt32) throws { box.bare = try encoder.integerBare(value) }
    mutating func encode(_ value: UInt64) throws { box.bare = try encoder.integerBare(value) }

    mutating func encode<T: Encodable>(_ value: T) throws {
        try encodeGeneric(value)
    }

    private mutating func encodeGeneric<T: Encodable>(_ value: T) throws {
        guard case .bare(let b) = try encoder.encodeNode(value) else {
            throw FieldCodingError("expected a bare item at \(encoder.pathString)")
        }
        box.bare = b
    }
}
