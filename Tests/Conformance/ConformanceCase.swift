import Foundation

/// The three header shapes a conformance case can name.
public enum HeaderType: String, Decodable, Sendable {
    case item
    case list
    case dictionary
}

/// A single case from the vendored structured-field-tests suite.
///
/// Parse cases carry `raw` (the field lines) and `expected` (the value a
/// correct parser must produce). Serialisation cases carry `expected` (the
/// value a correct serializer must accept) and `canonical` (the field lines
/// it must produce). `mustFail` cases must always be rejected; `canFail`
/// cases may either be rejected or accepted.
public struct ConformanceCase: Sendable {
    public let file: String
    public let name: String
    public let headerType: HeaderType
    public let raw: [String]?
    public let expected: ConformanceValue
    public let mustFail: Bool
    public let canFail: Bool
    public let canonical: [String]?

    public init(
        file: String,
        name: String,
        headerType: HeaderType,
        raw: [String]?,
        expected: ConformanceValue,
        mustFail: Bool,
        canFail: Bool,
        canonical: [String]?
    ) {
        self.file = file
        self.name = name
        self.headerType = headerType
        self.raw = raw
        self.expected = expected
        self.mustFail = mustFail
        self.canFail = canFail
        self.canonical = canonical
    }

    /// True for cases that carry field lines to parse.
    public var isParse: Bool { raw != nil }

    /// The (file, name) key used by the expected-to-fail list.
    public var key: String { file + "::" + name }
}
