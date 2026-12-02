# Status

- **Current milestone:** M2 (parsing bare items and parameters)
- **Last done:** M1 — data model.
- **Next step:** M2, as `ROADMAP.md` describes it.
- **Blocked on:** nothing.

## M1 evidence

- `scripts/check.sh` passes locally (exit 0).
- 35 unit tests pass, covering each type and each range limit on both sides:
  - `DecimalValue`: exact milli-unit storage, 12-integer-digit / 3-fractional-digit
    boundary (valid at 999,999,999,999.999, invalid at 1,000,000,000,000.000),
    canonical description.
  - `BareItem`: integer boundary (±999,999,999,999,999 valid, ±1,000,000,000,000,000
    invalid), string printable-ASCII, token and key character sets per RFC 9651
    (token: first ALPHA/`*`, rest tchar/`:`/`/`; key: first lcalpha/`*`, rest
    lcalpha/DIGIT/`_`/`-`/`.`/`*`), byte sequence, boolean, date, display string.
  - `Parameters`, `Item`, `InnerList`, `List`, `Dictionary`: ordered, unique keys,
    last-value-wins on replace.
- Conformance harness unchanged: 2162 cases, 738 tolerated (parser not yet built).
- Decisions: `docs/decisions/0001-token-key-charsets.md`, `0002-exact-decimal.md`.

## Needs the Maintainer

- Nothing yet.

## Log

- 2026-12-02: repository set up with README, AGENTS, ROADMAP and STATUS.
- 2026-12-02: M0 — package `StructuredFields`, `scripts/check.sh`, CI on ubuntu/macos, vendored structured-field-tests (commit d263143) with SOURCE.md, conformance harness + StubDriver, expected-to-fail.json (738 cases). check.sh green locally; CI green (run 46940826297).
- 2026-12-02: M1 — data model (BareItem, DecimalValue, Parameters, Item, InnerList, List, Dictionary) with validating initializers; 35 unit tests; token/key charsets and exact decimal recorded in docs/decisions. check.sh green locally.
