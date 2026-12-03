# Changelog

All notable changes to this project are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [0.1.0] - 2026-12-03

First release.

### Added

- Parsing of HTTP Structured Field Values (RFC 9651): Items, Lists and Dictionaries, with all bare item types — integer, decimal, string, token, byte sequence, boolean, date and display string.
- Canonical serialization of every parsed value back to its wire form.
- A `Codable` bridge (`StructuredFieldDecoder` / `StructuredFieldEncoder`) mapping typed models to Items, Lists and Dictionaries.
- Foundation helpers to read and write structured fields on `URLRequest` and `HTTPURLResponse`, including combining repeated List header lines.
- Conformance to the public HTTP WG `structured-field-tests` suite.

[0.1.0]: https://github.com/Zyniker13/Geist7/releases/tag/v0.1.0
