# Status

- **Current milestone:** M8 (Documentation and 0.1.0) — done.
- **Last done:** M8 — README API guide, CHANGELOG, tag v0.1.0.
- **Next step:** none — all milestones complete.
- **Blocked on:** nothing.

## M8 evidence

- `scripts/check.sh` passes locally (exit 0): build, all tests, conformance
  (2162 cases, 0 unexpected failures, 734 round-tripped, 0 round-trip
  failures), benchmark.
- `README.md` rewritten as an API guide (install, parse, serialize, build
  values, URLRequest/HTTPURLResponse, Codable). Every example is mirrored in
  `Tests/StructuredFieldsTests/ReadmeExamplesTests.swift` (6 tests, all pass),
  so the documented API and outputs are verified against the real API.
- `CHANGELOG.md` added (0.1.0).
- Tag `v0.1.0` created and pushed (points at 48f7890).
- Commit f898327.
- 2026-12-03: Linux CI failure on the tag commit (48f7890) — `URLRequest` /
  `HTTPURLResponse` are Apple-only Foundation types absent on Linux. Fixed at
  ec5949b by gating the helpers (and their tests) behind
  `#if canImport(ObjectiveC)`; the parsing/serialize/Codable/
  `StructuredFieldHeader` APIs build on every platform. CI green on ec5949b
  (run 47165788376, ubuntu + macos success).

## Needs the Maintainer

- Decide whether to rename the public types that shadow the standard library
  (`Dictionary`, `List`, `Item`, `Parser`, `Token`); this is a breaking change.
- Decide on Swift 6 language mode (not enabled).

## Notes

- 2026-12-02: M1 commit 3c73d88 CI run 46949784373 succeeded (2026-12-02T19:16Z);
  the earlier "pending" was a transient queue delay.

## Log

- 2026-12-02: repository set up with README, AGENTS, ROADMAP and STATUS.
- 2026-12-02: M0 — package `StructuredFields`, `scripts/check.sh`, CI on ubuntu/macos, vendored structured-field-tests (commit d263143) with SOURCE.md, conformance harness + StubDriver, expected-to-fail.json (738 cases). check.sh green locally; CI green (run 46940826297).
- 2026-12-02: M1 — data model (BareItem, DecimalValue, Parameters, Item, InnerList, List, Dictionary) with validating initializers; 35 unit tests; token/key charsets and exact decimal recorded in docs/decisions. check.sh green locally.
- 2026-12-02: M2 — Parser.swift + RealDriver parse every item-type case; 0 unexpected conformance failures; expected-to-fail.json pruned 738 → 256. check.sh green locally.
- 2026-12-02: M3 — Parser.swift + RealDriver parse every list, dictionary and inner-list case; 0 unexpected conformance failures; expected-to-fail.json pruned 256 → 12 (serialisation only). check.sh green locally.
- 2026-12-03: M4 — Serializer.swift (RFC 9651 §4.1) for every type + round-trip check in the harness; all 555 serialisation cases pass, all 734 accepted parse cases round-trip to canonical/raw, expected-to-fail.json emptied. check.sh green locally (commit 8180231).
- 2026-12-03: M5 — FuzzTests target: 1,000 seeded random structures round-trip (parse(serialize(v)) == v) and 10,000 seeded random byte strings never crash the parser (failures are thrown ParseError); both run in check.sh. check.sh green locally (commit 660cb80).
- 2026-12-03: M6 — Codable mapping: StructuredFieldDecoder + StructuredFieldEncoder map Codable types to RFC 9651 values (bare items, Tokens, Display Strings, Dictionary/Parameters by CodingKeys, Lists/Inner Lists); FieldCodingError for unsupported shapes. Unit tests per type and per error; Priority/Cache-Status/Proxy-Status round-trip their RFC examples. check.sh green locally (commit 7a74fc1).
- 2026-12-03: M7 — Foundation helpers (StructuredFieldHeader + URLRequest/HTTPURLResponse read/write, combining repeated lines) with 20 unit tests; Benchmark executable (20-member Dictionary with Parameters, 100,000 iters) wired into check.sh with a --quick mode; timings in docs/PERF.md. check.sh green locally (commit f194996).
- 2026-12-03: M8 — README API guide (every example verified by ReadmeExamplesTests, 6 tests) + CHANGELOG.md (0.1.0); tag v0.1.0 pushed. check.sh green locally (commit f898327).
- 2026-12-03: M8 fix — Linux CI failure (URLRequest/HTTPURLResponse are Apple-only) fixed by gating the Foundation helpers + their tests behind `#if canImport(ObjectiveC)`; README notes platform availability. check.sh green locally; CI green on ec5949b (run 47165788376).
- 2026-12-03: moved to BITS-Freeware/swift-structured-fields.
- 2026-12-03: CHANGELOG 0.1.1 (Linux build fix); tag v0.1.1 on the merge commit once CI is green, since v0.1.0 points at a commit whose Linux build failed.
- 2026-12-04: Audit fixes (linear-time parsing, encoder range/rounding/shape
  errors, no `fatalError`, typed headers, space-only trimming, file splits,
  hostile-input tests, 5.10 CI job). See CHANGELOG Unreleased and
  docs/decisions/0005.
