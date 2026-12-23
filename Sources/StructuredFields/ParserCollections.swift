import Foundation

extension StructuredFieldParser {

    /// Parse a List from a single field line (or several joined with `", "`).
    /// Leading and trailing whitespace is spaces only; a tab at the boundary
    /// is rejected. OWS (spaces and tabs) is allowed around commas.
    public func parseList(_ input: String) throws -> StructuredFieldList {
        var c = Cursor(input)
        c.skipSpaces()
        guard c.current != nil else { return StructuredFieldList() }
        var members: [StructuredFieldMember] = []
        repeat {
            members.append(try parseMember(&c))
            c.skipOWS()
            if c.current == 0x2C { // ,
                c.advance()
                c.skipOWS()
            } else {
                break
            }
        } while true
        c.skipSpaces()
        guard c.current == nil else { throw StructuredFieldParseError("trailing data in list") }
        return StructuredFieldList(members: members)
    }

    /// Parse a Dictionary from a single field line (or several joined with `", "`).
    /// Leading and trailing whitespace is spaces only; a tab at the boundary
    /// is rejected. OWS (spaces and tabs) is allowed around commas.
    public func parseDictionary(_ input: String) throws -> StructuredFieldDictionary {
        var c = Cursor(input)
        c.skipSpaces()
        guard c.current != nil else { return StructuredFieldDictionary() }
        var acc = OrderedAccumulator<StructuredFieldMember>()
        repeat {
            let key = try parseKey(&c)
            if c.current == 0x3D { // =
                c.advance()
                acc.set(try parseMember(&c), forKey: key)
            } else {
                // Missing value: the key is followed by `,` or end.
                // The value is the boolean `true`, possibly with params.
                let parameters = try parseParameters(&c)
                acc.set(.item(StructuredFieldItem(value: .boolean(true), parameters: parameters)), forKey: key)
            }
            c.skipOWS()
            if c.current == 0x2C { // ,
                c.advance()
                c.skipOWS()
            } else {
                break
            }
        } while true
        c.skipSpaces()
        guard c.current == nil else { throw StructuredFieldParseError("trailing data in dictionary") }
        return acc.dictionary
    }

    /// Parse a single member: an inner list `(...)` or a bare item with
    /// optional parameters. No OWS is allowed before the member (the caller
    /// is responsible for skipping any allowed OWS).
    func parseMember(_ c: inout Cursor) throws -> StructuredFieldMember {
        if c.current == 0x28 { // (
            return .innerList(try parseInnerListContents(&c))
        }
        return .item(try parseItem(&c))
    }

    /// Parse the contents of an inner list, up to and including the closing
    /// `)`. Items are separated by one or more spaces (0x20); a tab or a
    /// missing separator is a failure. Parameters after the closing `)`
    /// belong to the inner list itself.
    func parseInnerListContents(_ c: inout Cursor) throws -> InnerList {
        guard c.current == 0x28 else { throw StructuredFieldParseError("expected '('") } // (
        c.advance()
        var items: [StructuredFieldItem] = []
        c.skipSpaces()
        if c.current == 0x29 { // )
            c.advance()
        } else {
            repeat {
                items.append(try parseItem(&c))
                // After an item, the next byte must be a space (separator), a
                // closing paren, or end-of-input. A tab or any other byte is
                // a failure.
                guard c.current == 0x20 || c.current == 0x29 || c.current == nil else {
                    throw StructuredFieldParseError("inner list items must be separated by a space")
                }
                if c.current == 0x20 {
                    c.advance()
                    c.skipSpaces()
                    // After skipping spaces, if we hit ')' we're done.
                    if c.current == 0x29 {
                        break
                    }
                } else {
                    break
                }
            } while true
            guard c.current == 0x29 else { throw StructuredFieldParseError("expected ')' in inner list") } // )
            c.advance()
        }
        // Parse parameters attached to the inner list itself.
        let params = try parseParameters(&c)
        return InnerList(items: items, parameters: params)
    }
}
