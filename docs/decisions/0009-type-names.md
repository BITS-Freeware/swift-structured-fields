# 0009: Public Types Start With StructuredField

## Context

0.1 has a public type named `Dictionary`. A file that imports this module can't use the standard library's `Dictionary` without writing `Swift.Dictionary`. `List` clashes with SwiftUI, and `Item`, `Parser`, and `Token` are names that an app is likely to have itself.

## Decision

- The types with such names start with `StructuredField`, as `StructuredFieldHeader` and `StructuredFieldEncoder` already do.
- `BareItem`, `InnerList`, `DisplayString`, `DecimalValue`, and `FieldCodingError` keep their names: they are terms of RFC 9651 or unlikely to clash.
- The old names stay as deprecated aliases until 1.0, except `Dictionary` and `List`: an alias would clash as the type did.

## Consequences

Code for 0.1 must write `StructuredFieldDictionary` and `StructuredFieldList`. The compiler names the replacement for the others.
