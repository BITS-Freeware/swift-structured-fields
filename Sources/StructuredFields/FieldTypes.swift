import Foundation

/// A Token bare item (RFC 9651 §3.3.4). A wrapper around `String` that marks
/// the value as a Token, so the encoder emits it unquoted and the decoder
/// reads it as a Token. A plain `String` is always a quoted String, never a
/// Token.
public struct StructuredFieldToken: Equatable, Hashable, Sendable, Codable, CustomStringConvertible {
    /// The token text. Must be non-empty and start with ALPHA or `*`.
    public let rawValue: String

    /// Creates a Token from its text, or `nil` if the text is not a valid
    /// token.
    public init?(rawValue: String) {
        guard BareItem(token: rawValue) != nil else { return nil }
        self.rawValue = rawValue
    }

    /// Creates a Token from its text without validation. Use only when the
    /// text is already known to be valid (for example, decoded from a field).
    public init(unchecked rawValue: String) {
        self.rawValue = rawValue
    }

    public var description: String { rawValue }
}

/// A Display String bare item (RFC 9651 §3.3.8). A wrapper around `String`
/// that marks the value as a Display String, so the encoder emits it
/// percent-encoded in `%"…"%` and the decoder reads it as a Display String.
/// A plain `String` is always a quoted String, never a Display String.
public struct DisplayString: Equatable, Hashable, Sendable, Codable, CustomStringConvertible {
    /// The display string text (the decoded, unescaped form).
    public let rawValue: String

    /// Creates a Display String from its text.
    public init(rawValue: String) {
        self.rawValue = rawValue
    }

    public var description: String { rawValue }
}
