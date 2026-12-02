# Roadmap

Goal: `swift-structured-fields` 0.1.0, a dependency-free Swift library (5.10+, macOS 13+, iOS 16+, Linux) that parses and serializes HTTP Structured Field Values exactly as RFC 9651 defines them: Lists, Dictionaries and Items, with Inner Lists and Parameters, and the bare item types Integer, Decimal, String, Token, Byte Sequence, Boolean, Date and Display String.

Fixed choices: Swift Package Manager only; one library product, `StructuredFields`; no dependencies outside the Swift standard library and Foundation; MIT license; `scripts/check.sh` runs exactly what CI runs (`ubuntu-latest` and `macos-latest`, free on public repositories). The parser follows the algorithms in RFC 9651 section 4.2 step by step, and the serializer follows section 4.1; each function names the section it implements. Input is the field's bytes (ASCII); several field lines are combined with `, ` as section 4.2 says.

Oracles:
- The HTTP WG structured field tests (github.com/httpwg/structured-field-tests: every top-level `*.json` file, and the `serialisation-tests/` folder), vendored under `Tests/Conformance/structured-field-tests/` with a `SOURCE.md` naming the upstream commit and license. Each case has `name`, `raw` (field lines), `header_type` (`item`, `list` or `dictionary`), and `expected`, or `must_fail: true`; `can_fail: true` cases may either fail or give `expected`; `canonical` gives the serialized form when it differs from `raw`. Typed values in `expected` use the suite's `__type` objects (`token`, `binary` in base32, `date`, `displaystring`).
- Every example in RFC 9651 section 3, written into tests with the section number in each test name.

## M0: Skeleton and CI
Package `StructuredFields`, `scripts/check.sh` (swift build, swift test), `.github/workflows/ci.yml` on `ubuntu-latest` and `macos-latest`, and the vendored suite with its `SOURCE.md`. A test harness that loads each suite file and runs its cases, with the cases expected to fail for now listed in one file by name (not skipped silently). Each later milestone shrinks that list.
Done when: `scripts/check.sh` passes locally and on CI.

## M1: Data model
`BareItem` (integer, decimal, string, token, byte sequence, boolean, date, display string), `Parameters` (ordered, keys unique, last value wins on parse), `Item`, `InnerList`, `List` and `Dictionary` (ordered, keys unique). Validating initializers enforce every range in section 3: integers within plus or minus 999,999,999,999,999; decimals with at most 12 integer digits and 3 fractional digits; strings of printable ASCII only; tokens and keys with their allowed characters. A decimal is kept exactly, not as a `Double`.
Done when: unit tests cover each type and each range limit, on both sides of the limit.

## M2: Parsing bare items and parameters
Section 4.2.3 onward: Integer or Decimal, String, Token, Byte Sequence (base64, with the lenient padding rules the suite allows), Boolean, Date and Display String (percent-encoded UTF-8, invalid UTF-8 rejected), and Parameters and keys.
Done when: every parsing case in the suite whose `header_type` is `item` passes, including its `must_fail` cases.

## M3: Parsing Lists, Dictionaries and Items
Sections 4.2.1, 4.2.2 and 4.2: Lists with Inner Lists, Dictionaries (a member with no value is Boolean true), top-level Items, leading and trailing spaces, empty fields (an empty List or Dictionary, but a failure for an Item), and combining several field lines.
Done when: every parsing case in the suite passes, including every `must_fail` case, and the expected-to-fail list holds only serialization cases.

## M4: Serialization
Section 4.1 for every type: Decimals rounded to three fractional digits with round-half-even, Byte Sequences in base64 with padding, Dates and Display Strings in their wire forms, Booleans true in Dictionaries and Parameters written as the key alone, and errors for values that cannot be serialized (for example an integer out of range).
Done when: every case in `serialisation-tests/` passes, every parsing case round-trips to its `canonical` form (or to `raw` when there is none), and the expected-to-fail list is empty.

## M5: Round trips and fuzzing
Generate 1,000 seeded random structures of every shape (all bare item types, nested Inner Lists, Parameters on everything) and check `parse(serialize(value)) == value`. Feed 10,000 seeded random byte strings to the parser and check that it never crashes and every failure is a thrown error.
Done when: both checks run in `scripts/check.sh` and pass.

## M6: Codable
`StructuredFieldDecoder` and `StructuredFieldEncoder` for typed fields: a `Codable` struct maps to a Dictionary or to Parameters by `CodingKeys`, arrays to Lists or Inner Lists, `Int`, `Decimal`, `String`, `Bool`, `Data` and `Date` to their bare items, and a wrapper type marks Tokens and Display Strings. Unsupported shapes fail with a clear error.
Done when: unit tests cover each supported type and each error, and typed models of three real fields (`Priority` from RFC 9218, `Cache-Status` from RFC 9211, and `Proxy-Status` from RFC 9209) round-trip their RFC examples.

## M7: Foundation helpers and performance
Read and write fields on `URLRequest` and `HTTPURLResponse` (combining repeated lines), and a benchmark (parse and serialize a 20-member Dictionary with Parameters 100,000 times; record the times in `docs/PERF.md`) with a quick mode in `scripts/check.sh`.
Done when: tests cover the helpers and the benchmark runs in `scripts/check.sh`.

## M8: Documentation and 0.1.0
README API guide with examples verified against the real API, `CHANGELOG.md`, and tag `v0.1.0`.
Done when: the tag is pushed with CI green. Then list "Move to BITS-Freeware" under Needs the Maintainer.
