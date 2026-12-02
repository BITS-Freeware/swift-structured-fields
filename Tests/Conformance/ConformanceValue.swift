import Foundation

/// A value from a conformance suite file, decoded from its JSON form.
///
/// The suite encodes a structured field value as a JSON tree:
/// - an *item* is a two-element array `[value, parameters]`;
/// - a *list* is an array of items;
/// - a *dictionary* is an array of `[key, item]` pairs;
/// - a *parameter* is a two-element array `[key, value]` whose value is a
///   bare item (never a list);
/// - a *bare item* is a JSON number, string or boolean, or an object with a
///   `__type` key (`token`, `binary`, `date`, `displaystring`) and a `value`.
///
/// The tree is kept as data; the driver compares it against the library's
/// model once the model exists (M1 onward).
public indirect enum ConformanceValue: Equatable, Sendable {
    /// A bare item: integer or decimal.
    case number(Double)
    /// A bare item: string.
    case string(String)
    /// A bare item: boolean.
    case boolean(Bool)
    /// A bare item: token.
    case token(String)
    /// A bare item: byte sequence (base32 in the suite).
    case binary(String)
    /// A bare item: date (seconds since the Unix epoch).
    case date(Int)
    /// A bare item: display string.
    case displayString(String)
    /// An item: a bare value with parameters.
    case item(ConformanceValue, [ConformanceParam])
    /// A list of items.
    case list([ConformanceValue])
    /// A dictionary of items, in order.
    case dictionary([ConformancePair])

    /// A parameter: a key and a bare value.
    public struct ConformanceParam: Equatable, Sendable {
        public let key: String
        public let value: ConformanceValue
        public init(key: String, value: ConformanceValue) {
            self.key = key
            self.value = value
        }
    }

    /// A dictionary member: a key and an item.
    public struct ConformancePair: Equatable, Sendable {
        public let key: String
        public let item: ConformanceValue
        public init(key: String, item: ConformanceValue) {
            self.key = key
            self.item = item
        }
    }
}
