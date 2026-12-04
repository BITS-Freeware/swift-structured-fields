# Changelog

All notable changes to this project are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Fixed

- Parsing a Dictionary, a list of parameters or the parameters of an Inner List is now linear in the input size. It was quadratic: 16,000 keys took about 12 seconds.
- The Codable encoder no longer traps on `UInt`/`UInt64` values above `Int.max`; it throws a `FieldCodingError`. Integers outside plus or minus 999,999,999,999,999 now throw instead of emitting an invalid 19-digit value.
- `BareItem(integer:)` and `DecimalValue(rawMilliUnits:)` return `nil` for `Int.min` instead of trapping.
- The Codable encoder rounds `Double`, `Float` and `Decimal` values to three fractional digits (half to even) as RFC 9651 section 4.1.5 requires, instead of throwing for values such as `3.14159`. The shortest decimal form of the value is rounded, so `0.5015` encodes as `0.502` and `2.0005` as `2.0`, matching the httpwg serialisation tests. Non-finite and too-large values still throw.
- A value whose `encode(to:)` encodes nothing now throws instead of being written as `?0`.
- The Codable decoder reads `Token`, `DisplayString`, `Decimal`, `Date` and `Data` from Dictionary members and through `singleValueContainer().decode(_:)`. They used to fail there (for example "cannot decode Double from date"), so a struct with such a field did not round-trip through a Dictionary.
- Empty arrays encode as the empty Inner List `()`, a top-level `[[T]]` encodes as a List of Inner Lists, and shapes with no structured-field form (nested structs, `[String: T]`, arrays of arrays inside a struct) throw an error that says why instead of "no value was encoded".
- The encoder no longer calls `fatalError` for nested keyed containers, nested unkeyed containers in a list, or `superEncoder`; it throws. `nestedUnkeyedContainer(forKey:)` no longer drops its contents.
- A struct whose `value` property is an array encodes as a Dictionary (`value=(1 2)`), as the decoder reads it, instead of throwing because an Item's value must be a bare item.
- The Codable decoder labels each List or Inner List element with its own index in the coding path (it used the next element's index), and decoding past the end of an unkeyed container throws instead of trapping.
- Dates outside the 15-digit range throw when encoded.
- `StructuredFieldHeader(combining:)` now combines repeated Dictionary lines (RFC 9651 section 4.2).
- The typed `StructuredFieldHeader(_:as:)` and `StructuredFieldHeader(combining:as:)` follow RFC 9651 section 4.2 exactly: an empty value is an empty List or Dictionary (an error for an Item), and empty lines are joined like any other, so `["1", "", "42"]` as a List is an error. The untyped `init(combining:)` still skips empty lines.
- `StructuredFieldHeader` trims only spaces. Behavior change: a leading or trailing tab or non-breaking space is now rejected where it used to be stripped.
- README: Swift 5.10 or later, and what the Codable support covers.

### Added

- `StructuredFieldType` and `StructuredFieldHeader(_:as:)`, `StructuredFieldHeader(combining:as:)`, and `structuredField(_:as:)` on `URLRequest` and `HTTPURLResponse`, for fields whose shape is known.
- `Sendable` conformance for `StructuredFieldHeader`, `StructuredFieldEncoder.Node`, `ParseError` and `FieldCodingError`.
- Hostile-input regression tests, and the 5.10 floor is now built and tested in CI.

### Changed

- Source files split to stay under 400 lines (no API change).

## [0.1.1] - 2026-12-03

### Fixed

- The package builds on Linux again: the `URLRequest` and `HTTPURLResponse` helpers, which Foundation on Linux doesn't provide, are now available only on Apple platforms. Version 0.1.0 did not build on Linux.

## [0.1.0] - 2026-12-03

First release.

### Added

- Parsing of HTTP Structured Field Values (RFC 9651): Items, Lists and Dictionaries, with all bare item types — integer, decimal, string, token, byte sequence, boolean, date and display string.
- Canonical serialization of every parsed value back to its wire form.
- A `Codable` bridge (`StructuredFieldDecoder` / `StructuredFieldEncoder`) mapping typed models to Items, Lists and Dictionaries.
- Foundation helpers to read and write structured fields on `URLRequest` and `HTTPURLResponse`, including combining repeated List header lines.
- Conformance to the public HTTP WG `structured-field-tests` suite.

[0.1.1]: https://github.com/BITS-Freeware/swift-structured-fields/releases/tag/v0.1.1
[0.1.0]: https://github.com/BITS-Freeware/swift-structured-fields/releases/tag/v0.1.0
