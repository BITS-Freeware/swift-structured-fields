# Status

- **Current milestone:** maintenance after 0.2.0 (all milestones are done).
- **Last done:** review against RFC 9651 and an independent implementation (2026-12-23).
- **Next step:** none open.
- **Blocked on:** nothing.

## Needs the Maintainer

- Decide on Swift 6 language mode (not enabled).

## Log

Older entries are in `docs/LOG.md`.

- 2026-12-04: Audit fixes (linear-time parsing, encoder range/rounding/shape
  errors, no `fatalError`, typed headers, space-only trimming, file splits,
  hostile-input tests, 5.10 CI job). See CHANGELOG Unreleased and
  docs/decisions/0007.
- 2026-12-23: second review: digits of Decimals, base64 padding, checked serialization, values at the top level and inside others in `Codable`, and CI with a pinned action (131 tests).
- 2026-12-23: public types renamed so that none hides the standard library's
  (decision 0009).
- 2026-12-23: version 0.2.0.
- 2026-12-24: releases come from a workflow once CI passes on `main`.
- 2026-12-25: the README lists the web pages to keep current with each release.
- 2026-12-29: the working guide says which cryptography may be added.
