# Status

- **Current milestone:** M8 (Documentation and 0.1.0)
- **Last done:** M7 — Foundation helpers and performance.
- **Next step:** M8, as `ROADMAP.md` describes it.
- **Blocked on:** nothing.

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

(M6 evidence moved to `docs/LOG.md`.)

## Needs the Maintainer

- Nothing yet.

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
