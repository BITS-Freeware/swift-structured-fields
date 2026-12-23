// The names of 0.1. `Dictionary` and `List` have no alias here, because it
// would keep hiding the standard library's `Dictionary` and clashing with
// SwiftUI's `List`.

@available(*, deprecated, renamed: "StructuredFieldDictionaryEntry")
public typealias DictionaryEntry = StructuredFieldDictionaryEntry

@available(*, deprecated, renamed: "StructuredFieldItem")
public typealias Item = StructuredFieldItem

@available(*, deprecated, renamed: "StructuredFieldMember")
public typealias Member = StructuredFieldMember

@available(*, deprecated, renamed: "StructuredFieldParser")
public typealias Parser = StructuredFieldParser

@available(*, deprecated, renamed: "StructuredFieldParameter")
public typealias Parameter = StructuredFieldParameter

@available(*, deprecated, renamed: "StructuredFieldParameters")
public typealias Parameters = StructuredFieldParameters

@available(*, deprecated, renamed: "StructuredFieldToken")
public typealias Token = StructuredFieldToken

@available(*, deprecated, renamed: "StructuredFieldParseError")
public typealias ParseError = StructuredFieldParseError
