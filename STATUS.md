# Status

- **Current milestone:** maintenance after 0.1.1 (all milestones are done).
- **Last done:** review against RFC 9651 and an independent implementation (2026-12-23).
- **Next step:** release 0.2.0.
- **Blocked on:** nothing.

## Needs the Maintainer

- Release 0.2.0 (tag `v0.2.0` on a green commit; the Unreleased section of the changelog is the text).
- Decide whether to rename the public types that shadow the standard library
  (`Dictionary`, `List`, `Item`, `Parser`, and `Token`); this is a breaking change.
- Decide on Swift 6 language mode (not enabled).

## Log

Older entries are in `docs/LOG.md`.

- 2026-12-04: Audit fixes (linear-time parsing, encoder range/rounding/shape
  errors, no `fatalError`, typed headers, space-only trimming, file splits,
  hostile-input tests, 5.10 CI job). See CHANGELOG Unreleased and
  docs/decisions/0007.
- 2026-12-23: second review: digits of Decimals, base64 padding, checked serialization, values at the top level and inside others in `Codable`, and CI with a pinned action (131 tests).
