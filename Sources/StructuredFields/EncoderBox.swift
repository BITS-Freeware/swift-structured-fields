import Foundation

extension StructuredFieldEncoder {
    /// Holds the box being built. The encoder and its containers are value
    /// types, and share this reference.
    final class Storage {
        var current: Box?
    }

    /// The content of one container while it is written.
    final class Box {
        enum Kind { case keyed, unkeyed, single }

        /// A finished node, or the encoder of a nested container, whose node
        /// is made last.
        enum Element {
            case node(Node)
            case encoder(StructuredFieldEncoder)

            func resolved() throws -> Node {
                switch self {
                case .node(let node): return node
                case .encoder(let encoder): return try encoder.finish()
                }
            }
        }

        let kind: Kind
        /// The value of a container for a single value.
        var node: Node?
        var entries: [(key: String, value: Element)] = []
        var members: [Element] = []
        /// An error recorded by a container method that cannot throw.
        var error: FieldCodingError?

        init(kind: Kind) { self.kind = kind }

        /// Produce the node once all values have been encoded, or `nil` if
        /// nothing was encoded. Throws when the encoded shape cannot be
        /// represented as a structured field.
        func makeNode(path: String) throws -> Node? {
            if let error { throw error }
            switch kind {
            case .single: return node
            case .keyed: return try makeKeyedNode(path: path)
            case .unkeyed: return try makeUnkeyedNode(path: path)
            }
        }

        private func makeKeyedNode(path: String) throws -> Node {
            let entries = try self.entries.map { (key: $0.key, node: try $0.value.resolved()) }
            if let entry = entries.first(where: { !BareItem.isValidKey($0.key) }) {
                throw FieldCodingError("invalid key \(entry.key) at \(path): a key has lowercase letters, digits, and _-.* only")
            }
            guard Set(entries.map(\.key)).count == entries.count else {
                throw FieldCodingError("a key is encoded twice at \(path)")
            }
            // An array-valued `value` cannot be an Item's bare value, so the
            // struct is a Dictionary with a `value` member (`value=(1 2)`).
            if let value = entries.first(where: { $0.key == "value" }), !value.node.isInnerList {
                return .item(try makeItem(entries, path: path))
            }
            let members = try entries.map { entry -> StructuredFieldDictionaryEntry in
                switch entry.node {
                case .bare(let bare): return StructuredFieldDictionaryEntry(key: entry.key, value: .item(StructuredFieldItem(value: bare)))
                case .item(let item): return StructuredFieldDictionaryEntry(key: entry.key, value: .item(item))
                case .innerList(let list): return StructuredFieldDictionaryEntry(key: entry.key, value: .innerList(list))
                case .list, .dictionary:
                    throw FieldCodingError("\(entry.key) cannot be a nested struct, dictionary, or array of arrays: a Dictionary member must be an Item or an Inner List (RFC 9651 section 3.2) at \(path)")
                }
            }
            return .dictionary(StructuredFieldDictionary(uncheckedEntries: members))
        }

        /// An Item: `value` is the bare value, and the rest are parameters.
        private func makeItem(_ entries: [(key: String, node: Node)], path: String) throws -> StructuredFieldItem {
            var value = BareItem.boolean(true)
            var parameters: [StructuredFieldParameter] = []
            for entry in entries {
                guard case .bare(let bare) = entry.node else {
                    throw FieldCodingError("\(entry.key) must be a single value (an Item's value and parameters are bare items) at \(path)")
                }
                if entry.key == "value" { value = bare } else { parameters.append(StructuredFieldParameter(key: entry.key, value: bare)) }
            }
            return StructuredFieldItem(value: value, parameters: StructuredFieldParameters(uncheckedEntries: parameters))
        }

        private func makeUnkeyedNode(path: String) throws -> Node {
            var hasInnerLists = false
            let members = try self.members.map { member -> StructuredFieldMember in
                switch try member.resolved() {
                case .bare(let bare): return .item(StructuredFieldItem(value: bare))
                case .item(let item): return .item(item)
                case .innerList(let list):
                    hasInnerLists = true
                    return .innerList(list)
                case .list, .dictionary:
                    throw FieldCodingError("a List or Dictionary cannot be an element of a list at \(path)")
                }
            }
            // Only a List at the top level can hold Inner Lists.
            if hasInnerLists { return .list(StructuredFieldList(members: members)) }
            return .innerList(InnerList(items: members.compactMap { member in
                if case .item(let item) = member { return item } else { return nil }
            }))
        }
    }
}

extension StructuredFieldEncoder.Node {
    var isInnerList: Bool {
        if case .innerList = self { return true }
        return false
    }
}
