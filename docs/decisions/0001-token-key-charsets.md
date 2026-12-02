# 0001 — Token and key character sets

## Context

RFC 9651 defines a Token and a key with different character sets, both built
on `tchar` from RFC 7230. The first draft of the data model used a single
loose "bchar" set for both, which was wrong: it accepted characters the RFC
rejects (e.g. a leading digit in a Token, an uppercase letter in a key) and
rejected characters the RFC allows (e.g. `:` and `/` in a Token).

## Decision

- **Token** (RFC 9651 3.3.4, 4.2.6): first character is ALPHA or `*`; every
  character is in `tchar`, `:` or `/`.
- **Key** (RFC 9651 3.3.4, 4.2.3.3): first character is lcalpha or `*`; every
  character is in lcalpha, DIGIT, `_`, `-`, `.` or `*`.
- `tchar` (RFC 7230 3.2.6): `! # $ % & ' * + - . ^ _ ` | ~` plus DIGIT and
  ALPHA.

`BareItem` exposes `isToken`, `isValidKey` and the per-byte helpers
(`isTchar`, `isTokenChar`, `isKeyChar`, `isTokenFirstChar`, `isKeyFirstChar`)
so the parser (M2) and serializer (M4) share the exact same rules.

## Consequences

- The parser and serializer validate against the same character sets, so a
  value that parses also serializes (and vice versa) for Tokens and keys.
- The M1 unit tests pin each boundary: a leading digit or `-` fails a Token;
  an uppercase first character fails a key; `:` and `/` are allowed in a
  Token but not a key.
