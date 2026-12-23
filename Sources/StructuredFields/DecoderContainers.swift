import Foundation

struct DecoderSingleContainer: SingleValueDecodingContainer {
    let decoder: StructuredFieldDecoder
    var codingPath: [CodingKey] { decoder.codingPath }

    func decodeNil() -> Bool { false }
    func decode(_ type: Bool.Type) throws -> Bool { try decoder.primitive(type) }
    func decode(_ type: String.Type) throws -> String { try decoder.primitive(type) }
    func decode(_ type: Double.Type) throws -> Double { try decoder.primitive(type) }
    func decode(_ type: Float.Type) throws -> Float { try decoder.primitive(type) }
    func decode(_ type: Int.Type) throws -> Int { try decoder.integer(type) }
    func decode(_ type: Int8.Type) throws -> Int8 { try decoder.integer(type) }
    func decode(_ type: Int16.Type) throws -> Int16 { try decoder.integer(type) }
    func decode(_ type: Int32.Type) throws -> Int32 { try decoder.integer(type) }
    func decode(_ type: Int64.Type) throws -> Int64 { try decoder.integer(type) }
    func decode(_ type: UInt.Type) throws -> UInt { try decoder.integer(type) }
    func decode(_ type: UInt8.Type) throws -> UInt8 { try decoder.integer(type) }
    func decode(_ type: UInt16.Type) throws -> UInt16 { try decoder.integer(type) }
    func decode(_ type: UInt32.Type) throws -> UInt32 { try decoder.integer(type) }
    func decode(_ type: UInt64.Type) throws -> UInt64 { try decoder.integer(type) }
    func decode<T: Decodable>(_ type: T.Type) throws -> T { try decoder.decode(type) }
}

/// The members of a Dictionary, or the bare value of an Item under the key
/// `value` with its parameters.
struct DecoderKeyedContainer<Key: CodingKey>: KeyedDecodingContainerProtocol {
    let decoder: StructuredFieldDecoder
    private let names: [String]
    private let nodes: [String: StructuredFieldDecoder.Node]
    /// What a missing entry is called.
    private let entryName: String

    var codingPath: [CodingKey] { decoder.codingPath }
    var allKeys: [Key] { names.compactMap(Key.init(stringValue:)) }

    init(dictionary: StructuredFieldDictionary, decoder: StructuredFieldDecoder) {
        self.decoder = decoder
        entryName = "key"
        names = dictionary.entries.map(\.key)
        nodes = .init(dictionary.entries.map { ($0.key, .init($0.value)) }, uniquingKeysWith: { _, last in last })
    }

    init(item: StructuredFieldItem, decoder: StructuredFieldDecoder) {
        self.decoder = decoder
        entryName = "parameter"
        // The value of the Item hides a parameter with the name `value`.
        names = ["value"] + item.parameters.entries.map(\.key).filter { $0 != "value" }
        nodes = .init([("value", .bare(item.value))] + item.parameters.entries.map { ($0.key, .bare($0.value)) }, uniquingKeysWith: { first, _ in first })
    }

    private func child(_ key: Key) throws -> StructuredFieldDecoder {
        guard let node = nodes[key.stringValue] else {
            throw FieldCodingError("missing \(entryName) \(key.stringValue) at \(decoder.pathString)")
        }
        return decoder.child(node, key: key)
    }

    func contains(_ key: Key) -> Bool { nodes[key.stringValue] != nil }
    func decodeNil(forKey key: Key) throws -> Bool { !contains(key) }
    func decode(_ type: Bool.Type, forKey key: Key) throws -> Bool { try child(key).primitive(type) }
    func decode(_ type: String.Type, forKey key: Key) throws -> String { try child(key).primitive(type) }
    func decode(_ type: Double.Type, forKey key: Key) throws -> Double { try child(key).primitive(type) }
    func decode(_ type: Float.Type, forKey key: Key) throws -> Float { try child(key).primitive(type) }
    func decode(_ type: Int.Type, forKey key: Key) throws -> Int { try child(key).integer(type) }
    func decode(_ type: Int8.Type, forKey key: Key) throws -> Int8 { try child(key).integer(type) }
    func decode(_ type: Int16.Type, forKey key: Key) throws -> Int16 { try child(key).integer(type) }
    func decode(_ type: Int32.Type, forKey key: Key) throws -> Int32 { try child(key).integer(type) }
    func decode(_ type: Int64.Type, forKey key: Key) throws -> Int64 { try child(key).integer(type) }
    func decode(_ type: UInt.Type, forKey key: Key) throws -> UInt { try child(key).integer(type) }
    func decode(_ type: UInt8.Type, forKey key: Key) throws -> UInt8 { try child(key).integer(type) }
    func decode(_ type: UInt16.Type, forKey key: Key) throws -> UInt16 { try child(key).integer(type) }
    func decode(_ type: UInt32.Type, forKey key: Key) throws -> UInt32 { try child(key).integer(type) }
    func decode(_ type: UInt64.Type, forKey key: Key) throws -> UInt64 { try child(key).integer(type) }
    func decode<T: Decodable>(_ type: T.Type, forKey key: Key) throws -> T { try child(key).decode(type) }

    func nestedContainer<NestedKey: CodingKey>(keyedBy type: NestedKey.Type, forKey key: Key) throws -> KeyedDecodingContainer<NestedKey> {
        try child(key).container(keyedBy: type)
    }

    func nestedUnkeyedContainer(forKey key: Key) throws -> UnkeyedDecodingContainer { try child(key).unkeyedContainer() }
    func superDecoder(forKey key: Key) throws -> Decoder { try child(key) }

    func superDecoder() throws -> Decoder {
        throw FieldCodingError("superDecoder is not supported: a structured field cannot nest a super class at \(decoder.pathString)")
    }
}

/// The members of a List or the Items of an Inner List.
struct DecoderUnkeyedContainer: UnkeyedDecodingContainer {
    let decoder: StructuredFieldDecoder
    let nodes: [StructuredFieldDecoder.Node]
    private(set) var currentIndex = 0

    var codingPath: [CodingKey] { decoder.codingPath }
    var count: Int? { nodes.count }
    var isAtEnd: Bool { currentIndex >= nodes.count }

    init(nodes: [StructuredFieldDecoder.Node], decoder: StructuredFieldDecoder) {
        self.nodes = nodes
        self.decoder = decoder
    }

    /// Reads the current member with `body`, and moves on only if that works.
    private mutating func next<T>(_ body: (StructuredFieldDecoder) throws -> T) throws -> T {
        guard !isAtEnd else {
            throw FieldCodingError("no more members (there are \(nodes.count)) at \(decoder.pathString)")
        }
        let result = try body(decoder.child(nodes[currentIndex], key: IndexKey(index: currentIndex)))
        currentIndex += 1
        return result
    }

    func decodeNil() throws -> Bool { false }
    mutating func decode(_ type: Bool.Type) throws -> Bool { try next { try $0.primitive(type) } }
    mutating func decode(_ type: String.Type) throws -> String { try next { try $0.primitive(type) } }
    mutating func decode(_ type: Double.Type) throws -> Double { try next { try $0.primitive(type) } }
    mutating func decode(_ type: Float.Type) throws -> Float { try next { try $0.primitive(type) } }
    mutating func decode(_ type: Int.Type) throws -> Int { try next { try $0.integer(type) } }
    mutating func decode(_ type: Int8.Type) throws -> Int8 { try next { try $0.integer(type) } }
    mutating func decode(_ type: Int16.Type) throws -> Int16 { try next { try $0.integer(type) } }
    mutating func decode(_ type: Int32.Type) throws -> Int32 { try next { try $0.integer(type) } }
    mutating func decode(_ type: Int64.Type) throws -> Int64 { try next { try $0.integer(type) } }
    mutating func decode(_ type: UInt.Type) throws -> UInt { try next { try $0.integer(type) } }
    mutating func decode(_ type: UInt8.Type) throws -> UInt8 { try next { try $0.integer(type) } }
    mutating func decode(_ type: UInt16.Type) throws -> UInt16 { try next { try $0.integer(type) } }
    mutating func decode(_ type: UInt32.Type) throws -> UInt32 { try next { try $0.integer(type) } }
    mutating func decode(_ type: UInt64.Type) throws -> UInt64 { try next { try $0.integer(type) } }
    mutating func decode<T: Decodable>(_ type: T.Type) throws -> T { try next { try $0.decode(type) } }

    mutating func nestedContainer<NestedKey: CodingKey>(keyedBy type: NestedKey.Type) throws -> KeyedDecodingContainer<NestedKey> {
        try next { try $0.container(keyedBy: type) }
    }

    mutating func nestedUnkeyedContainer() throws -> UnkeyedDecodingContainer { try next { try $0.unkeyedContainer() } }
    mutating func superDecoder() throws -> Decoder { try next { $0 } }
}

/// The coding key of a position in a list.
struct IndexKey: CodingKey {
    let index: Int
    var intValue: Int? { index }
    var stringValue: String { "\(index)" }
    init(index: Int) { self.index = index }
    init?(intValue: Int) { self.init(index: intValue) }
    init?(stringValue: String) { nil }
}
