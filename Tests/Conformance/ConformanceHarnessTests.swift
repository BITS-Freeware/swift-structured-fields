import XCTest
import StructuredFields

/// Runs every case in the vendored structured-field-tests suite through the
/// active driver and checks the outcome against the case's expectations.
///
/// A case *passes* when the driver's outcome matches the RFC:
/// - `mustFail` cases must be rejected (the driver throws);
/// - `canFail` cases may be rejected or accepted;
/// - other parse cases must parse to the case's `expected`;
/// - other serialisation cases must serialise to the case's `canonical`.
///
/// Cases listed in `expected-to-fail.json` are tolerated: they are allowed to
/// fail while the library is still being built. The test fails only when a
/// case *not* in that list fails. Each milestone removes the cases it makes
/// pass from the list; M4 empties it.
final class ConformanceHarnessTests: XCTestCase {
    /// The driver under test. `RealDriver` parses item, list and dictionary
    /// cases (M2/M3) and serialises them (M4); the round-trip check re-serialises
    /// every accepted parse case and compares it to its `canonical`/`raw`.
    private static var driver: ConformanceDriver { RealDriver() }

    func testConformance() throws {
        let cases = try ConformanceSuite.loadAll()
        let expectedToFail = try ConformanceSuite.loadExpectedToFail()
        let driver = Self.driver

        var unexpectedFailures: [String] = []
        var toleratedFailures = 0
        var passedInList = 0
        var mustFailOK = 0
        var canFail = 0
        var roundTripped = 0
        var roundTripFailures: [String] = []

        for c in cases {
            let passed = Self.check(c, driver: driver)
            if c.mustFail && passed { mustFailOK += 1 }
            if c.canFail { canFail += 1 }
            if passed {
                if expectedToFail.contains(c.key) { passedInList += 1 }
            } else {
                if expectedToFail.contains(c.key) {
                    toleratedFailures += 1
                } else {
                    unexpectedFailures.append(c.key)
                }
            }
        }

        // Round-trip check (M4): every parse case the driver accepts must
        // serialise back to its `canonical` (or `raw` when there is none).
        for c in cases where c.isParse && !c.mustFail {
            do {
                let lines = try driver.roundTrip(c)
                let target = c.canonical ?? c.raw ?? []
                if lines == target {
                    roundTripped += 1
                } else {
                    roundTripFailures.append("\(c.key) -> \(lines) != \(target)")
                }
            } catch {
                if !c.canFail {
                    roundTripFailures.append("\(c.key) (threw)")
                }
            }
        }

        // Report for the STATUS.md log.
        print("conformance: \(cases.count) cases, \(mustFailOK) mustFail ok, \(canFail) canFail, \(toleratedFailures) tolerated failures, \(passedInList) in-list passing, \(unexpectedFailures.count) unexpected failures, \(roundTripped) round-tripped, \(roundTripFailures.count) round-trip failures")
        if let url = URL(string: "file:///tmp/sf_unexpected.txt") {
            try? unexpectedFailures.joined(separator: "\n").write(to: url, atomically: true, encoding: .utf8)
        }
        if let url = URL(string: "file:///tmp/sf_roundtrip.txt") {
            try? roundTripFailures.joined(separator: "\n").write(to: url, atomically: true, encoding: .utf8)
        }

        // Every key in the list must correspond to a real case.
        let caseKeys = Set(cases.map(\.key))
        let stale = expectedToFail.filter { !caseKeys.contains($0) }
        XCTAssert(
            stale.isEmpty,
            "expected-to-fail.json lists \(stale.count) unknown case(s): \(stale.prefix(5).joined(separator: ", "))"
        )

        // No case outside the list may fail.
        XCTAssert(
            unexpectedFailures.isEmpty,
            "\(unexpectedFailures.count) case(s) failed that are not in expected-to-fail.json: \(unexpectedFailures.prefix(10).joined(separator: ", "))"
        )

        // Every accepted parse case must round-trip to its canonical form.
        XCTAssert(
            roundTripFailures.isEmpty,
            "\(roundTripFailures.count) parse case(s) did not round-trip: \(roundTripFailures.prefix(10).joined(separator: "; "))"
        )
    }

    /// Whether the driver's outcome for `c` matches the RFC expectation.
    private static func check(_ c: ConformanceCase, driver: ConformanceDriver) -> Bool {
        if c.isParse {
            do {
                let value = try driver.parse(c)
                if c.mustFail { return false }        // should have been rejected
                if c.canFail { return true }          // either outcome is fine
                return value == c.expected
            } catch {
                if c.mustFail { return true }         // correctly rejected
                if c.canFail { return true }          // rejection is acceptable
                return false                          // unexpected rejection
            }
        } else {
            do {
                let lines = try driver.serialize(c)
                if c.mustFail { return false }        // should have been rejected
                if c.canFail { return true }
                let target = c.canonical ?? c.raw ?? []
                return lines == target
            } catch {
                if c.mustFail { return true }
                if c.canFail { return true }
                return false
            }
        }
    }
}
