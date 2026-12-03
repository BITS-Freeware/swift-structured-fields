# 0006: Codable mapping for typed fields

## Context

M6 adds `StructuredFieldDecoder` and `StructuredFieldEncoder` so that a
`Codable` type can be mapped to and from a structured field value (RFC 9651).
The mapping must be unambiguous and must let the three real fields
(Priority, Cache-Status, Proxy-Status) round-trip their RFC examples.

## Decision

The mapping is determined by the Swift type being encoded or decoded:

**Bare items (leaf values):**

| Swift type | Bare item |
|---|---|
| `Int` | integer |
| `Decimal` | decimal (via `DecimalValue`, milli-unit precision) |
| `String` | string (quoted on the wire) |
| `Bool` | boolean |
| `Data` | byte sequence |
| `Date` | date (seconds since epoch) |
| `Token` | token |
| `DisplayString` | display string |

`Token` and `DisplayString` are wrapper types (a struct wrapping a `String`)
that mark the bare item type. A plain `String` is always a quoted String,
never a Token or Display String.

**Containers:**

- An array `[T]` maps to a **List** at the top level, or to an **Inner List**
  when nested inside a member.
- A struct maps to a **Dictionary** at the top level, or to an **Item** when
  it has a property named `value`.

**Item convention:**

A struct that has a property named `value` maps to an **Item**: the `value`
property is the item's bare value, and every other property is a parameter
(keyed by its `CodingKey`). A struct without a `value` property maps to a
**Dictionary**: every property is a dictionary entry.

This convention is what lets the three real fields round-trip:

- `Priority { u: Int?, i: Bool? }` — no `value` → Dictionary.
- `CacheStatus { value: Token, hit: Bool?, detail: Token?, ttl: Int?, ... }`
  — has `value` → Item.
- `ProxyStatus { value: Token, error: Token?, nextHop: Token?, ... }`
  — has `value` → Item.

**Errors:**

Unsupported shapes (a type that is neither a bare item, an array, nor a
struct; a struct used where a bare item is expected; an out-of-range value;
an invalid key) fail with a thrown `CodableError` carrying a clear message.

## Consequences

- The `value` property name is a reserved convention: a Dictionary struct
  must not have a property named `value` (it would be misread as an Item).
- `Decimal` round-trips through `DecimalValue` with milli-unit precision;
  values with more than three fractional digits are rounded.
- The encoder and decoder are symmetric: encoding a type and decoding it
  back yields the same value (for supported types).
