# 0005: Encoder range handling, typed headers, no depth limit

## Context

An audit found that the Codable encoder trapped or emitted invalid output for
out-of-range integers, rejected ordinary `Double` values, and called
`fatalError` for container APIs it does not support. It also found that
`StructuredFieldHeader` guessed the field type and refused to combine
repeated Dictionary lines.

## Decision

- Integers outside plus or minus 999,999,999,999,999 throw `FieldCodingError`.
- `Double`, `Float` and `Decimal` are rounded to three fractional digits, half
  to even (RFC 9651 section 4.1.5); non-finite or too-large values throw.
- Unsupported container APIs record an error and `finish()` throws it.
- Shapes with no structured-field form (nested structs, dictionaries,
  arrays of arrays inside a struct) throw an error that names the reason.
- `StructuredFieldHeader` gains a typed initializer. The untyped one still
  guesses (Item, List, Dictionary) and only trims spaces. Repeated lines are
  joined with `, ` and parsed as a List, then as a Dictionary.
- The parser has no recursion (Inner Lists cannot nest), so it needs no
  nesting-depth limit. Parsing is linear in the input length.

## Consequences

- Encoding a `Double` can lose precision beyond three digits, as the RFC
  requires.
- A value with a surrounding tab or non-breaking space that used to parse via
  `StructuredFieldHeader(_:)` is now rejected (noted in the changelog).
- Renaming the public types that shadow the standard library is a breaking
  change left to the maintainer.
