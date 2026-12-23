# 0008 — Checked Serialization Next to the One That Cannot Fail

## Context

RFC 9651 section 4.1 makes serialization fail for values with no wire form.
`serialize()` does not throw, and the public cases of `BareItem` and
`replacingValue(_:forKey:)` accept such values. With text from a user in
`.string`, a line break ended the header line and could start another one.

## Decision

- `serializeChecked()` on every type throws a `SerializationError` where the RFC
  says that serialization fails.
- `serialize()` keeps its signature, so that no caller breaks, and leaves out
  control characters. What it writes for a wrong value is still wrong, but stays
  inside its header.

## Consequences

- Making `serialize()` itself throw is the simpler API. It breaks every caller, so
  it waits for a release that breaks them anyway.
