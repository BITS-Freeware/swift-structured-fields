import Foundation

/// The interface the conformance harness uses to drive the library.
///
/// A driver turns a suite case into a result the harness can check:
/// - `parse` takes a parse case (one with `raw` field lines) and returns the
///   value the library parsed it to, as a `ConformanceValue` for comparison
///   against the case's `expected`.
/// - `serialize` takes a serialisation case (one with an `expected` value)
///   and returns the field lines the library produced, for comparison
///   against the case's `canonical` (or `raw`).
///
/// Throwing means the library rejected the input, which is the correct
/// outcome for `mustFail` cases.
public protocol ConformanceDriver: Sendable {
    func parse(_ c: ConformanceCase) throws -> ConformanceValue
    func serialize(_ c: ConformanceCase) throws -> [String]
}

public enum ConformanceDriverError: Error, Equatable {
    case notImplemented
}

/// A driver that rejects everything. Used until the library implements
/// parsing (M2) and serialisation (M4); every case fails against it, so the
/// expected-to-fail list must cover every case.
public struct StubDriver: ConformanceDriver {
    public init() {}
    public func parse(_ c: ConformanceCase) throws -> ConformanceValue {
        throw ConformanceDriverError.notImplemented
    }
    public func serialize(_ c: ConformanceCase) throws -> [String] {
        throw ConformanceDriverError.notImplemented
    }
}
