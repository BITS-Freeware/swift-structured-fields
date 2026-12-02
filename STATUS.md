# Status

- **Current milestone:** M1 (data model)
- **Last done:** M0 — package skeleton, CI, vendored suite, conformance harness.
- **Next step:** M1, as `ROADMAP.md` describes it.
- **Blocked on:** nothing.

## M0 evidence

- `scripts/check.sh` passes locally (exit 0).
- Conformance harness: `conformance: 2162 cases, 1416 mustFail ok, 8 canFail, 738 tolerated failures, 0 in-list passing, 0 unexpected failures`.
- The 738 tolerated failures are the non-mustFail, non-canFail cases, listed in `Tests/Conformance/expected-to-fail.json`; the `StubDriver` rejects everything, so they fail until the parser (M2–M3) and serializer (M4) land.
- Vendored suite: 20 top-level `*.json` (1607 parse cases) + `serialisation-tests/` (555 cases), commit `d2631437ac370a3a231be9f1d71aa8bfbf91a007`, see `Tests/Conformance/structured-field-tests/SOURCE.md`.

## Needs the Maintainer

- Nothing yet.

## Log

- 2026-12-02: repository set up with README, AGENTS, ROADMAP and STATUS.
- 2026-12-02: M0 — package `StructuredFields`, `scripts/check.sh`, CI on ubuntu/macos, vendored structured-field-tests (commit d263143) with SOURCE.md, conformance harness + StubDriver, expected-to-fail.json (738 cases). check.sh green locally.
