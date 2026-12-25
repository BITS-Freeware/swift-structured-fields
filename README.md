# swift-structured-fields

Structured Field Values for HTTP (RFC 9651, which replaces RFC 8941) for Swift: parse and serialize Items, Lists, and Dictionaries, with every bare item type, including Dates and Display Strings, and `Codable` mapping for typed headers. No dependencies. Works on macOS, iOS, and Linux.

## Requirements

- Swift 5.10 or later
- macOS, iOS, or Linux (Foundation only)
- The `URLRequest` / `HTTPURLResponse` helpers require Apple Foundation; the
  parsing, serializing, `Codable`, and `StructuredFieldHeader` APIs build on
  every platform.

## Installation

Add the package to your `Package.swift`:

```swift
dependencies: [
    .package(url: "https://github.com/BITS-Freeware/swift-structured-fields.git", from: "0.2.0")
],
targets: [
    .target(name: "MyTarget", dependencies: [.product(name: "StructuredFields", package: "swift-structured-fields")])
]
```

## Overview

A structured field value is one of three shapes:

- an **Item** — a bare value with optional parameters, e.g. `ExampleCache;hit;ttl=376`
- a **List** — comma-separated items and inner lists, e.g. `a, (b c), d`
- a **Dictionary** — `key=value` pairs, e.g. `u=5, i`

The library gives you a `StructuredFieldParser` to read raw header text into these shapes, a `serialize()` method to write them back out, a `Codable` bridge for typed models, and Foundation helpers for `URLRequest` and `HTTPURLResponse`.

## Parsing

```swift
import StructuredFields

let parser = StructuredFieldParser()

let item = try parser.parseItem("ExampleCache;hit;ttl=376")
let list = try parser.parseList("a, (b c), d")
let dict = try parser.parseDictionary("u=5, i")
```

Each parse throws a `StructuredFieldParseError` with a `message` if the input is not a valid value of that shape.

## Serializing

Every shape serializes back to its canonical wire form:

```swift
item.serialize()   // "ExampleCache;hit;ttl=376"
list.serialize()   // "a, (b c), d"
dict.serialize()   // "u=5, i"
```

`serialize()` cannot fail. A value that the parser or a failable initializer such as `BareItem(string:)` made always has a wire form; an enum case such as `.string("é")` takes any text. For a value built from cases with text from elsewhere, call `serializeChecked()`, which throws a `StructuredFieldSerializationError` where RFC 9651 says that serialization fails.

## Building values programmatically

The shapes are plain value types you can construct directly:

```swift
let value = StructuredFieldItem(
    value: .token("ExampleCache"),
    parameters: StructuredFieldParameters(entries: [
        ("hit", .boolean(true)),
        ("ttl", .integer(376))
    ])!
)
value.serialize()   // "ExampleCache;hit;ttl=376"
```

Bare item types are the `BareItem` enum: `.integer`, `.decimal`, `.string`, `.token`, `.byteSequence`, `.boolean`, `.date`, `.displayString`. Lists and dictionaries are built from `StructuredFieldMember`, `InnerList`, and `StructuredFieldDictionaryEntry`:

```swift
let list = StructuredFieldList(members: [
    .item(StructuredFieldItem(value: .token("a"))),
    .innerList(InnerList(items: [
        StructuredFieldItem(value: .token("b")),
        StructuredFieldItem(value: .token("c"))
    ])),
    .item(StructuredFieldItem(value: .token("d")))
])
list.serialize()   // "a, (b c), d"
```

## Working with URLRequest and HTTPURLResponse

`StructuredFieldHeader` wraps a parsed field value and auto-detects its shape:

```swift
let header = try StructuredFieldHeader("u=5, i")   // a Dictionary
header.serialize()                                  // "u=5, i"
```

Read and write fields on requests and responses:

```swift
var request = URLRequest(url: URL(string: "https://example.com")!)
request.setStructuredField("Priority", .dictionary(dict))
let read = try request.structuredField("Priority")
```

```swift
if let response = try? await session.dataTask(with: request).response as? HTTPURLResponse {
    let value = try response.structuredField("Cache-Status")
}
```

A List field may span multiple header lines; `StructuredFieldHeader(combining:)` joins them:

```swift
let combined = try StructuredFieldHeader(combining: ["a, b", "c"])
combined.serialize()   // "a, b, c"
```

## Typed fields with Codable

Map a `Codable` model to a structured field. A struct with a `value` property becomes an Item; a struct without one, or whose `value` is an array, becomes a Dictionary; an array becomes a List.

```swift
struct CacheStatus: Codable, Equatable {
    var value: StructuredFieldToken
    var hit: Bool?
    var ttl: Int?
}

// Decode a raw header into the model.
let item = try parser.parseItem("ExampleCache;hit;ttl=376")
let status = try StructuredFieldDecoder(item: item).decode(CacheStatus.self)

// Encode the model back to its wire form.
let wire = try StructuredFieldEncoder().encode(status).serialize()
// "ExampleCache;hit;ttl=376"
```

The same bridge works for Lists and Dictionaries:

```swift
let dict = try parser.parseDictionary("u=5, i")
let priority = try StructuredFieldDecoder(dictionary: dict).decode(Priority.self)

let list = try parser.parseList("ThisProxy;error=read_timeout, OtherProxy")
let statuses = try StructuredFieldDecoder(list: list).decode([ProxyStatus].self)
```

This is a typed-header convenience, not general `Codable` support. A struct maps to an Item or a Dictionary and an array to a List or Inner List; a nested struct, a dictionary-typed property, or an array of arrays inside a struct has no structured-field form and throws a `FieldCodingError` that says so. An empty array encodes as the empty Inner List `()`. Integers outside plus or minus 999,999,999,999,999 throw; a `Double` or `Float` is rounded to three fractional digits (RFC 9651 section 4.1.5) and throws only if it is not finite or is too large.

Supported bare types are `Int`, `Decimal`, `String`, `Bool`, `Data`, `Date`, `StructuredFieldToken`, and `DisplayString`. Unsupported shapes throw a `FieldCodingError`.

## Header shapes and repeated lines

`StructuredFieldHeader(_:)` guesses the shape (Item, then List, then Dictionary), so the one-key Dictionary `a` parses as the Item `a`. When the specification of the header tells you the shape, say so:

```swift
let dict = try StructuredFieldHeader("a", as: .dictionary)
let combined = try StructuredFieldHeader(combining: ["a=1", "b=2"], as: .dictionary)
```

Repeated header lines are joined with `, ` and parsed as the field's type (RFC 9651 section 4.2), so Lists and Dictionaries can repeat; an Item cannot. Only spaces are ignored at the start and end of a value; a tab or a non-breaking space is rejected.

## Testing

```sh
swift test
```

The test suite includes the public HTTP WG `structured-field-tests` conformance data, held to its expected results.

## Web Pages

- [swift-structured-fields on bristleconeit.com](https://bristleconeit.com/freeware/swift-structured-fields/): what it does, how to install it, and the release notes

## License

MIT. See `LICENSE`.
