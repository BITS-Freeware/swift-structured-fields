# 0005 — Serialisation wire forms (M4)

## Context

M4 adds serialisation (RFC 9651 §4.1) for every type. The conformance suite's
`serialisation-tests/` pin the exact wire form, and the round-trip check
(parse every accepted case and re-serialise to its `canonical`/`raw`) pins
the rest. Several wire forms are easy to get subtly wrong.

## Decision

- **Canonical member separator.** Lists and dictionaries join members with a
  single `, ` (comma + space). This is the canonical form the suite expects;
  the parser accepts OWS around `,` but the serializer always emits exactly
  one space.
- **Date.** Serialises as `@` followed by the integer seconds since the
  epoch (e.g. `@1659578233`, `@-1659578233`). The `@` prefix is mandatory.
- **Display string.** Serialises as `%"…"` (percent-sign, double-quote,
  content, double-quote). Inside, a `display-string-octet` is any byte in
  `%x20-7E` **except `"` (`%x22`) and `%` (`%x25`)**; every other byte is
  written as a lowercase `pct-encoded` (`%xx`). In particular `#`, `$`, `&`,
  `!`, `*` and the alphanumerics are written literally — not percent-encoded.
  This is narrower than the generic "unreserved" set from RFC 3986.
- **Boolean true in a dictionary.** A dictionary entry whose value is the
  boolean `true` is written as the bare key; its parameters (if any) follow
  the key directly (`a;a=1`), with no `=` and no `?1`. A boolean `false` is
  written `?0` as usual.
- **Decimal.** Integer part, `.`, and the fractional part with trailing zeros
  stripped (at least one fractional digit kept), e.g. `123.456`, `10.0`.
- **Byte sequence.** `:base64:` with standard padding.
- **Unserialisable values.** A value the model cannot represent (an integer
  out of range, a key with an invalid character, …) is rejected by the
  validating initializers, so serialisation throws — the correct outcome for
  the suite's `must_fail` serialisation cases.

## Consequences

- `Serializer.swift` implements `serialize()` on `BareItem`, `DecimalValue`,
  `Parameters`, `Item`, `Member`, `InnerList`, `List` and `Dictionary`.
- The round-trip check in the conformance harness compares the re-serialised
  form to `canonical ?? raw`; it passes for all 734 accepted parse cases.
- The display-string rule is the one place the serializer's character set
  differs from the parser's: the parser accepts any `display-string-octet`
  (including already-percent-encoded ones), while the serializer always emits
  the canonical lowercase form.
