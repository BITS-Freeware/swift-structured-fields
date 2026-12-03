# Log

Older milestone evidence, moved here from `STATUS.md` to keep that file short.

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
