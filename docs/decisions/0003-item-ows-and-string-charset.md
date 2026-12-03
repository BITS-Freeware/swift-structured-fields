# 0003 — Item OWS, string charset and wire formats

## Context

M2 parses bare items and parameters. Several wire-format details are easy to
get wrong and the conformance suite pins them exactly:

- **Item-boundary OWS.** RFC 9651 4.2.3 allows optional whitespace around an
  item, but the suite's `item.json` shows a TAB at the boundary must fail
  (`" \t 1"` and `"1 \t "` are `must_fail`) while spaces are fine. So the
  whitespace tolerated at an item boundary is **space (0x20) only**, not the
  full OWS (space + tab).
- **String charset.** A `string` is printable ASCII (0x20–0x7E). A TAB
  (0x09) is *not* printable ASCII, so it is invalid inside a string. The
  M1 unit test wrongly asserted a tab-in-string was valid; it is corrected.
- **Boolean wire format.** The wire form is `?1` (true) and `?0` (false),
  not `?true`/`?false`.
- **Byte sequence.** The wire form is `:` base64 `:` (colon-delimited both
  ends), standard base64 alphabet. Padding `=` is allowed only as a trailing
  run; padding at the start or middle fails. Missing the closing colon fails.
- **Display string.** The wire form is `%` `"` content `"`. Content is
  printable ASCII (minus `"` and `\`) or a percent escape `%XX` with
  **lowercase** hex only. Decoded bytes must be valid UTF-8.
- **Date range.** `@` optional `-` digits, magnitude ≤ 999,999,999,999,999
  (≤ 15 digits).
- **Decimal range.** ≤ 15 total digits (integer + fractional) and ≤ 3
  fractional digits.

## Decision

- `Cursor.skipSpaces()` consumes only 0x20; a tab is left unconsumed so a
  following guard fails. Item boundaries use it, not `skipOWS`.
- `BareItem.isPrintableASCII` accepts only 0x20–0x7E (no tab).
- `parseBoolean` accepts `?1`/`?0` only.
- `parseByteSequence` requires a closing `:` and trailing-run-only padding.
- `parseDisplayString` requires the `%"…"` form; `hexValue` accepts lowercase
  hex only.
- `parseDate` enforces ≤ 15 digits and magnitude ≤ 999,999,999,999,999.
- The decimal branch enforces ≤ 15 total digits and ≤ 3 fractional digits.

## Consequences

- All 854 `header_type: item` conformance cases pass, including their
  `must_fail` cases, meeting M2's "Done when".
- The string/tab rule is shared by the parser and the data model, so a value
  that parses also validates (and vice versa).
- The M1 unit test for tab-in-string is corrected to assert it is invalid.
