import Foundation

struct EncoderSingleContainer: SingleValueEncodingContainer {
    let box: StructuredFieldEncoder.Box
    let encoder: StructuredFieldEncoder
    var codingPath: [CodingKey] { encoder.codingPath }

    /// Encodes nothing, which is an error where a value is needed.
    func encodeNil() throws {}
    func encode(_ value: Bool) throws { box.node = .bare(.boolean(value)) }
    func encode(_ value: String) throws { box.node = .bare(try encoder.stringBare(value)) }
    func encode(_ value: Double) throws { box.node = .bare(try encoder.decimalBare(value)) }
    func encode(_ value: Float) throws { box.node = .bare(try encoder.decimalBare(value)) }
    func encode(_ value: Int) throws { box.node = .bare(try encoder.integerBare(value)) }
    func encode(_ value: Int8) throws { box.node = .bare(try encoder.integerBare(value)) }
    func encode(_ value: Int16) throws { box.node = .bare(try encoder.integerBare(value)) }
    func encode(_ value: Int32) throws { box.node = .bare(try encoder.integerBare(value)) }
    func encode(_ value: Int64) throws { box.node = .bare(try encoder.integerBare(value)) }
    func encode(_ value: UInt) throws { box.node = .bare(try encoder.integerBare(value)) }
    func encode(_ value: UInt8) throws { box.node = .bare(try encoder.integerBare(value)) }
    func encode(_ value: UInt16) throws { box.node = .bare(try encoder.integerBare(value)) }
    func encode(_ value: UInt32) throws { box.node = .bare(try encoder.integerBare(value)) }
    func encode(_ value: UInt64) throws { box.node = .bare(try encoder.integerBare(value)) }
    func encode<T: Encodable>(_ value: T) throws { box.node = try encoder.node(for: value) }
}

struct EncoderKeyedContainer<Key: CodingKey>: KeyedEncodingContainerProtocol {
    let box: StructuredFieldEncoder.Box
    let encoder: StructuredFieldEncoder
    var codingPath: [CodingKey] { encoder.codingPath }

    private func add(_ bare: BareItem, _ key: Key) {
        box.entries.append((key.stringValue, .node(.bare(bare))))
    }

    /// A nil member is left out.
    func encodeNil(forKey key: Key) throws {}
    func encode(_ value: Bool, forKey key: Key) throws { add(.boolean(value), key) }
    func encode(_ value: String, forKey key: Key) throws { try add(encoder.child(key).stringBare(value), key) }
    func encode(_ value: Double, forKey key: Key) throws { try add(encoder.child(key).decimalBare(value), key) }
    func encode(_ value: Float, forKey key: Key) throws { try add(encoder.child(key).decimalBare(value), key) }
    func encode(_ value: Int, forKey key: Key) throws { try add(encoder.child(key).integerBare(value), key) }
    func encode(_ value: Int8, forKey key: Key) throws { try add(encoder.child(key).integerBare(value), key) }
    func encode(_ value: Int16, forKey key: Key) throws { try add(encoder.child(key).integerBare(value), key) }
    func encode(_ value: Int32, forKey key: Key) throws { try add(encoder.child(key).integerBare(value), key) }
    func encode(_ value: Int64, forKey key: Key) throws { try add(encoder.child(key).integerBare(value), key) }
    func encode(_ value: UInt, forKey key: Key) throws { try add(encoder.child(key).integerBare(value), key) }
    func encode(_ value: UInt8, forKey key: Key) throws { try add(encoder.child(key).integerBare(value), key) }
    func encode(_ value: UInt16, forKey key: Key) throws { try add(encoder.child(key).integerBare(value), key) }
    func encode(_ value: UInt32, forKey key: Key) throws { try add(encoder.child(key).integerBare(value), key) }
    func encode(_ value: UInt64, forKey key: Key) throws { try add(encoder.child(key).integerBare(value), key) }
    func encode<T: Encodable>(_ value: T, forKey key: Key) throws {
        box.entries.append((key.stringValue, .node(try encoder.child(key).node(for: value))))
    }

    private func nested(_ key: Key) -> StructuredFieldEncoder {
        let child = encoder.child(key)
        box.entries.append((key.stringValue, .encoder(child)))
        return child
    }

    func nestedContainer<NestedKey: CodingKey>(keyedBy type: NestedKey.Type, forKey key: Key) -> KeyedEncodingContainer<NestedKey> {
        nested(key).container(keyedBy: type)
    }

    func nestedUnkeyedContainer(forKey key: Key) -> UnkeyedEncodingContainer { nested(key).unkeyedContainer() }
    func superEncoder(forKey key: Key) -> Encoder { nested(key) }

    func superEncoder() -> Encoder {
        box.error = FieldCodingError("superEncoder is not supported: a structured field cannot nest a super class at \(encoder.pathString)")
        return StructuredFieldEncoder(codingPath: codingPath)
    }
}

struct EncoderUnkeyedContainer: UnkeyedEncodingContainer {
    let box: StructuredFieldEncoder.Box
    let encoder: StructuredFieldEncoder
    var codingPath: [CodingKey] { encoder.codingPath }
    var count: Int { box.members.count }

    private var child: StructuredFieldEncoder { encoder.child(IndexKey(index: count)) }

    private func add(_ bare: BareItem) {
        box.members.append(.node(.bare(bare)))
    }

    func encodeNil() throws {
        throw FieldCodingError("a List has no nil, at \(child.pathString)")
    }

    func encode(_ value: Bool) throws { add(.boolean(value)) }
    func encode(_ value: String) throws { try add(child.stringBare(value)) }
    func encode(_ value: Double) throws { try add(child.decimalBare(value)) }
    func encode(_ value: Float) throws { try add(child.decimalBare(value)) }
    func encode(_ value: Int) throws { try add(child.integerBare(value)) }
    func encode(_ value: Int8) throws { try add(child.integerBare(value)) }
    func encode(_ value: Int16) throws { try add(child.integerBare(value)) }
    func encode(_ value: Int32) throws { try add(child.integerBare(value)) }
    func encode(_ value: Int64) throws { try add(child.integerBare(value)) }
    func encode(_ value: UInt) throws { try add(child.integerBare(value)) }
    func encode(_ value: UInt8) throws { try add(child.integerBare(value)) }
    func encode(_ value: UInt16) throws { try add(child.integerBare(value)) }
    func encode(_ value: UInt32) throws { try add(child.integerBare(value)) }
    func encode(_ value: UInt64) throws { try add(child.integerBare(value)) }
    func encode<T: Encodable>(_ value: T) throws { box.members.append(.node(try child.node(for: value))) }

    private func nested() -> StructuredFieldEncoder {
        let child = self.child
        box.members.append(.encoder(child))
        return child
    }

    func nestedContainer<NestedKey: CodingKey>(keyedBy type: NestedKey.Type) -> KeyedEncodingContainer<NestedKey> {
        nested().container(keyedBy: type)
    }

    func nestedUnkeyedContainer() -> UnkeyedEncodingContainer { nested().unkeyedContainer() }
    func superEncoder() -> Encoder { nested() }
}
