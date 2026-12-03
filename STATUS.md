# Status

- **Current milestone:** M3 (parsing lists, dictionaries and items)
- **Last done:** M2 — parsing bare items and parameters.
- **Next step:** M3, as `ROADMAP.md` describes it.
- **Blocked on:** nothing.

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

## Needs the Maintainer

- Nothing yet.

## Notes

- 2026-12-02: M1 commit 3c73d88 CI run 46949784373 succeeded (2026-12-02T19:16Z);
  the earlier "pending" was a transient queue delay.

## Log

- 2026-12-02: repository set up with README, AGENTS, ROADMAP and STATUS.
- 2026-12-02: M0 — package `StructuredFields`, `scripts/check.sh`, CI on ubuntu/macos, vendored structured-field-tests (commit d263143) with SOURCE.md, conformance harness + StubDriver, expected-to-fail.json (738 cases). check.sh green locally; CI green (run 46940826297).
- 2026-12-02: M1 — data model (BareItem, DecimalValue, Parameters, Item, InnerList, List, Dictionary) with validating initializers; 35 unit tests; token/key charsets and exact decimal recorded in docs/decisions. check.sh green locally.
- 2026-12-02: M2 — Parser.swift + RealDriver parse every item-type case (integer/decimal, string, token, byte sequence, boolean, date, display string, parameters/keys); 0 unexpected conformance failures; expected-to-fail.json pruned 738 → 256. check.sh green locally.
