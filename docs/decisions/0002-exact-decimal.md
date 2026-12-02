# 0002 — Exact decimal representation

## Context

RFC 9651 defines a Decimal bare item with at most 12 integer digits and at
most 3 fractional digits. The roadmap requires that "a decimal is kept
exactly, not as a `Double`". A `Double` cannot represent all such values
exactly (e.g. `0.001`), and rounding during serialization must use
round-half-even, which a `Double` does not do reliably.

## Decision

`DecimalValue` stores the value as an integer count of milli-units
(`rawValue`), so the real value is `rawValue / 1000`. The bound
`abs(rawValue) <= 999_999_999_999_999` is exactly the statement "at most 12
integer digits and 3 fractional digits": the integer part is
`abs(rawValue) / 1000`, which then has at most 12 digits.

- `integerPart` = `abs(rawValue) / 1000`.
- `fractionalPart` = `abs(rawValue) % 1000`.
- `description` renders the integer part, a `.`, and exactly three
  fractional digits, with a leading `-` when negative.

## Consequences

- The value is exact: no floating-point error, and round-half-even rounding
  to three fractional digits (M4) is a pure integer operation.
- The canonical wire form always has three fractional digits (e.g. `1.500`),
  matching the RFC's serialization of a Decimal.
- `doubleValue` is provided only for convenience and tests; it is lossy and
  must not be used for exactness.
