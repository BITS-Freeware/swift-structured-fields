# Source

This directory vendors the [HTTP WG structured field tests](https://github.com/httpwg/structured-field-tests), the public conformance suite for RFC 9651 (Structured Field Values for HTTP).

- Upstream: `https://github.com/httpwg/structured-field-tests`
- Commit: `d2631437ac370a3a231be9f1d71aa8bfbf91a007`
- Vendored: 2026-12-02
- License: BSD 3-clause, IETF Trust and the identified authors. See `LICENSE.md` in this directory.

## What is vendored

- Every top-level `*.json` file: parse cases. Each is a JSON array of cases with `name`, `raw` (the field lines), `header_type` (`item`, `list` or `dictionary`), and `expected`, or `must_fail: true`. `can_fail: true` cases may either fail or give `expected`; `canonical` gives the serialized form when it differs from `raw`.
- The `serialisation-tests/` folder: serialisation cases. Each has `name`, `header_type`, `expected` (the value to serialize), `canonical` (the field lines to produce), or `must_fail: true`.

Typed values in `expected` use the suite's `__type` objects: `token`, `binary` (base32), `date` (seconds since the Unix epoch) and `displaystring`.

## Updating from upstream

To update, re-clone the upstream repository at a new commit, copy the top-level `*.json` files and the `serialisation-tests/` folder here, and update the commit hash and date above. Say so in the commit message. Never edit the vendored case data by hand.
