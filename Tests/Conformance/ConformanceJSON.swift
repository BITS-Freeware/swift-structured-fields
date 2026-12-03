import Foundation

/// A decoded JSON value, used to interpret the suite's `expected` trees.
public enum AnyJSON: Decodable, Equatable, Sendable {
    case null
    case bool(Bool)
    case int(Int)
    case double(Double)
    case string(String)
    case array([AnyJSON])
    case object([String: AnyJSON])

    public init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if c.decodeNil() {
            self = .null
        } else if let b = try? c.decode(Bool.self) {
            self = .bool(b)
        } else if let i = try? c.decode(Int.self) {
            self = .int(i)
        } else if let d = try? c.decode(Double.self) {
            self = .double(d)
        } else if let s = try? c.decode(String.self) {
            self = .string(s)
        } else if let a = try? c.decode([AnyJSON].self) {
            self = .array(a)
        } else if let o = try? c.decode([String: AnyJSON].self) {
            self = .object(o)
        } else {
            throw DecodingError.dataCorruptedError(in: c, debugDescription: "unsupported JSON value")
        }
    }
}

extension ConformanceValue {
    /// Decode the top-level `expected` tree for a case of the given header type.
    public static func decode(_ json: AnyJSON, headerType: HeaderType) -> ConformanceValue {
        switch headerType {
        case .item:
            return decodeItem(json)
        case .list:
            return decodeList(json)
        case .dictionary:
            return decodeDictionary(json)
        }
    }

    /// An item: a two-element array `[bare, params]`.
    static func decodeItem(_ json: AnyJSON) -> ConformanceValue {
        guard case .array(let a) = json, a.count == 2 else {
            return .string("<malformed item>")
        }
        let bare = decodeBare(a[0])
        let params = decodeParams(a[1])
        return .item(bare, params)
    }

    /// A list: an array of items.
    static func decodeList(_ json: AnyJSON) -> ConformanceValue {
        guard case .array(let a) = json else {
            return .list([])
        }
        return .list(a.map { decodeItem($0) })
    }

    /// A dictionary: an array of `[key, item]` pairs.
    static func decodeDictionary(_ json: AnyJSON) -> ConformanceValue {
        guard case .array(let a) = json else {
            return .dictionary([])
        }
        var pairs: [ConformancePair] = []
        for element in a {
            guard case .array(let pair) = element, pair.count == 2,
                  case .string(let key) = pair[0] else {
                continue
            }
            pairs.append(ConformancePair(key: key, item: decodeItem(pair[1])))
        }
        return .dictionary(pairs)
    }

    /// A parameter list: an array of `[key, bare]` pairs.
    static func decodeParams(_ json: AnyJSON) -> [ConformanceParam] {
        guard case .array(let a) = json else { return [] }
        var params: [ConformanceParam] = []
        for element in a {
            guard case .array(let pair) = element, pair.count == 2,
                  case .string(let key) = pair[0] else {
                continue
            }
            params.append(ConformanceParam(key: key, value: decodeBare(pair[1])))
        }
        return params
    }

    /// A bare item: number, string, boolean, inner list, or a `__type` object.
    static func decodeBare(_ json: AnyJSON) -> ConformanceValue {
        switch json {
        case .int(let i):
            return .number(Double(i))
        case .double(let d):
            return .number(d)
        case .string(let s):
            return .string(s)
        case .bool(let b):
            return .boolean(b)
        case .array(let a):
            // Inner list: array of items
            return .list(a.map { decodeItem($0) })
        case .object(let o):
            guard let type = o["__type"]?.stringValue,
                  let value = o["value"] else {
                return .string("<malformed __type>")
            }
            switch type {
            case "token":
                return .token(value.stringValue ?? "")
            case "binary":
                return .binary(value.stringValue ?? "")
            case "date":
                return .date(Int(value.doubleValue ?? 0))
            case "displaystring":
                return .displayString(value.stringValue ?? "")
            default:
                return .string("<unknown __type \(type)>")
            }
        default:
            return .string("<malformed bare>")
        }
    }
}

extension AnyJSON {
    var stringValue: String? {
        if case .string(let s) = self { return s }
        return nil
    }
    var doubleValue: Double? {
        switch self {
        case .int(let i): return Double(i)
        case .double(let d): return d
        default: return nil
        }
    }
}
