# Log

Older milestone evidence, moved here from `STATUS.md` to keep that file short.

## M7 evidence

- `scripts/check.sh` passes locally (exit 0).
- `StructuredFieldHeader` (item/list/dictionary) with auto-detecting parse,
  `init(combining:)` for repeated header lines, and `serialize()`.
- `URLRequest.structuredField(_:)` / `setStructuredField(_:_)` and
  `HTTPURLResponse.structuredField(_:)` read and write fields, combining
  repeated lines.
- 20 unit tests cover the helpers (read, write, round-trip, repeated-line
  combining, missing field, invalid value).
- Benchmark executable parses and serializes a 20-member Dictionary with
  Parameters 100,000 times; wired into `scripts/check.sh` (full) and
  `--quick` (1,000). Recorded in `docs/PERF.md`: 100,000 iters, 418-byte
  wire, 1828.716 ms total, 18.287 us/op.
- Commit f194996.

## M6 evidence

- `scripts/check.sh` passes locally (exit 0).
- `StructuredFieldDecoder` and `StructuredFieldEncoder` map `Codable`
  types to RFC 9651 values: `Int`/`Decimal`/`String`/`Bool`/`Data`/`Date`
  to bare items, wrapper types mark Tokens and Display Strings, a
  `Codable` struct to a Dictionary or to Parameters by `CodingKeys`,
  arrays to Lists or Inner Lists. Unsupported shapes fail with
  `FieldCodingError`.
- Unit tests cover each supported type and each error; typed models of
  Priority (RFC 9218), Cache-Status (RFC 9211) and Proxy-Status
  (RFC 9209) round-trip their RFC examples.
- Conformance harness unchanged: 2162 cases, 0 unexpected failures,
  734 round-tripped, 0 round-trip failures.
- Commit 7a74fc1.

## M5 evidence

- `scripts/check.sh` passes locally (exit 0).
- New `FuzzTests` target, run by `swift test` inside `check.sh`:
  - `testRoundTripOfSeededRandomStructures`: 1,000 seeded (SplitMix64,
    seed 0x5EED) random structures cycling item/list/dictionary, with all
    bare item types, nested inner lists and parameters on everything;
    checks `parse(serialize(value)) == value`. Passed.
  - `testRandomByteStringsNeverCrashAndFailWithThrownErrors`: 10,000 seeded
    (seed 0xBEEF) random byte strings fed to `parseItem`, `parseList` and
    `parseDictionary`; never crashes, every failure is a thrown
    `ParseError`. Passed.
- Conformance harness unchanged: 2162 cases, 0 unexpected failures,
  734 round-tripped, 0 round-trip failures.
- Commit 660cb80.

## M4 evidence

- `scripts/check.sh` passes locally (exit 0).
- Conformance harness: 2162 cases, 1416 mustFail ok, 8 canFail, 0 tolerated
  failures, 0 in-list passing, **0 unexpected failures**, **734 round-tripped,
  0 round-trip failures**.
- `expected-to-fail.json` emptied (was 12 serialisation cases).
- `Serializer.swift` (RFC 9651 §4.1) implements `serialize()` for every type:
  decimal (3 fractional digits, round-half-even, trailing zeros stripped),
  byte sequence (`:base64:`), date (`@` + seconds), display string (`%"…"`;
  octet `%x20-7E` except `"` and `%`, lowercase pct-escapes), boolean true in
  dictionaries/parameters as the bare key, members joined with a single `, `.
  Unserialisable values are rejected by the validating initializers (the 543
  `must_fail` serialisation cases).
- Round-trip check added to the harness: every accepted parse case is
  re-serialised and compared to `canonical ?? raw`.
- Decisions: `docs/decisions/0005-serialization-wire-forms.md`; 0004's stale
  canonical-whitespace note corrected.

## M3 evidence

- `scripts/check.sh` passes locally (exit 0).
- Conformance harness: 2162 cases, 1416 mustFail ok, 8 canFail, 12 tolerated
  failures, 0 in-list passing, **0 unexpected failures**.
- `expected-to-fail.json` pruned 256 → 12 (only the serialisation cases remain).
- Parser handles lists, dictionaries and inner lists: OWS around `,` (space or
  tab); a bare dictionary key with no `=` parses to `true`; inner lists
  space-separated with their own parameters after `)`; no OWS around `=`;
  field boundaries space-only; duplicate param keys last-wins.
- `InnerList` gained a `parameters: Parameters` field (decision 0004).
- Decisions: `docs/decisions/0004-list-dict-whitespace-and-inner-list-params.md`.

## M2 evidence

- `scripts/check.sh` passes locally (exit 0).
- 35 unit tests pass (tab-in-string assertion corrected: tab is not printable ASCII).
- Conformance harness: 2162 cases, 1416 mustFail ok, 8 canFail, 256 tolerated
  failures, 0 in-list passing, **0 unexpected failures**.
- All 854 `header_type: item` cases pass (0 item-type failures), meeting M2's
  "Done when". The 256 remaining tolerated cases are list/dictionary/serialisation
  (M3/M4).
- `expected-to-fail.json` pruned 738 → 256 (only the still-failing cases remain).
- Parser (`Parser.swift`) implements: integer/decimal (≤15 total digits, ≤3
  fractional), string (printable ASCII, only `\"`/`\\` escapes), token (first
  ALPHA/`*`), byte sequence (`:base64:`, lenient padding), boolean (`?1`/`?0`),
  date (±999,999,999,999,999), display string (`%"…"`, lowercase pct-escapes),
  and parameters/keys. Item-boundary OWS is spaces only (a tab there fails).
- Decisions: `docs/decisions/0003-item-ows-and-string-charset.md`.
