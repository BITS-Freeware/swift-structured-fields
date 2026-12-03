# Status

- **Current milestone:** M5 (round trips and fuzzing)
- **Last done:** M4 — serialisation of every type + round-trip check.
- **Next step:** M5, as `ROADMAP.md` describes it.
- **Blocked on:** nothing.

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

(M2 evidence moved to `docs/LOG.md`.)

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
