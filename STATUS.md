# Status

- **Current milestone:** M6 (Codable)
- **Last done:** M5 — round trips and fuzzing.
- **Next step:** M6, as `ROADMAP.md` describes it.
- **Blocked on:** nothing.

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

(M3 and M4 evidence moved to `docs/LOG.md`.)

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
