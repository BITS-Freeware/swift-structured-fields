import Foundation

/// Parse and serialize HTTP Structured Field Values (RFC 9651).
///
/// Start with `StructuredFieldParser` for a header of a known type, or with
/// `StructuredFieldHeader` for one that is read from a request or response.
public enum StructuredFields {
    /// The version of the RFC this library targets.
    public static let rfc = 9651
}
