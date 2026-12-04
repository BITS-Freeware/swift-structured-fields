/// Builds an ordered, unique-key collection in linear time. When a key
/// repeats, the later value replaces the earlier one and the first position
/// is kept (RFC 9651 §4.2.2, §4.2.3.2).
struct OrderedAccumulator<Value> {
    private(set) var keys: [String] = []
    private(set) var values: [Value] = []
    private var index: [String: Int] = [:]

    init() {}

    var isEmpty: Bool { keys.isEmpty }

    mutating func set(_ value: Value, forKey key: String) {
        if let i = index[key] {
            values[i] = value
        } else {
            index[key] = keys.count
            keys.append(key)
            values.append(value)
        }
    }
}

extension OrderedAccumulator where Value == BareItem {
    /// The accumulated parameters. Keys were validated by the parser.
    var parameters: Parameters {
        Parameters(uncheckedEntries: zip(keys, values).map { Parameter(key: $0, value: $1) })
    }
}

extension OrderedAccumulator where Value == Member {
    /// The accumulated dictionary. Keys were validated by the parser.
    var dictionary: Dictionary {
        Dictionary(uncheckedEntries: zip(keys, values).map { DictionaryEntry(key: $0, value: $1) })
    }
}
