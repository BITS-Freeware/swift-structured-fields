# 0004 — List/dictionary whitespace and inner-list parameters

## Context

M3 adds parsing for lists, dictionaries and inner lists. The conformance suite
pins down the exact whitespace rules and two structural facts the data model
had to absorb:

1. Inner lists can carry their own parameters after the closing `)`
   (e.g. `(ghi;jk=4 l);q="9"` in `examples.json::Example-ParamListHeader`).
2. A dictionary entry may omit its value entirely (`a=1, b, c=3`), in which
   case the bare key `b` means the boolean value `true`.

## Decision

- **Whitespace.** OWS (space or tab) is allowed around `,` in lists and
  dictionaries. Field start and trailing boundary accept spaces only (a tab
  there fails). No OWS is allowed around `=`. No OWS is allowed before `;`;
  only spaces (not tabs) are allowed after `;`. Inner-list items are separated
  by one or more spaces (a tab fails).
- **Missing value.** A dictionary key with no `=` parses to the boolean value
  `true`; the bare key may still carry parameters (`c=3; foo=bar`).
- **Inner-list parameters.** `InnerList` gains a `parameters: Parameters`
  field (default empty). The parser reads parameters after the closing `)`;
  `RealDriver` emits them in the conformance value.
- **Duplicate parameter keys.** The last value wins, keeping the first
  position (`a;b=1;c=2;b=3` → `b=3`). The parser de-duplicates before calling
  `Parameters(entries:)`, which still rejects repeated keys.
- **`expected` decoder.** `ConformanceJSON.decodeBare` gained an `.array`
  case so inner lists in the suite's `expected` trees decode to `.list`
  instead of falling through to a malformed-bare placeholder.

## Consequences

- `InnerList` is no longer a plain wrapper around `[Item]`; code that
  constructs inner lists must pass `parameters:` (or rely on the default).
- The parser's public entry points (`parseItem`, `parseList`,
  `parseDictionary`) use `skipSpaces()` at the boundaries and `skipOWS()`
  around `,`, mirroring the suite's tab rules.
- Serialisation (M4) must emit inner-list parameters after `)` and must
  normalise whitespace to the canonical form: members are separated by a
  single `, ` (comma + space), with no other OWS.
