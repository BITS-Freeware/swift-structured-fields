import Foundation

/// Errors thrown by the Codable layer when a value cannot be mapped to or
/// from a structured field (RFC 9651).
public struct FieldCodingError: Error, Equatable, Sendable {
    public let message: String
    public init(_ message: String) { self.message = message }
}
