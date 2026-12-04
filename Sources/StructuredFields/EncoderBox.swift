import Foundation

extension StructuredFieldEncoder {
    /// A reference-type holder for the box currently being built. The
    /// encoder is a value type, so containers (also value types) share this
    /// reference to read and write the in-progress node.
    final class Storage {
        var current: Box?
        init() {}
    }

    /// One keyed entry: a finished node, or a nested container's box that is
    /// resolved when the parent node is made.
    struct KeyedEntry {
        let key: String
        let node: Node?
        let child: Box?
    }

    /// A reference-type box that accumulates the node being built.
    final class Box {
        enum Kind { case keyed, unkeyed, single }

        let kind: Kind?
        var node: Node?
        var keyedEntries: [KeyedEntry] = []
        var hasValue = false
        var members: [Member] = []
        var bare: BareItem?
        /// An error recorded by a container method that cannot throw.
        var error: FieldCodingError?

        init(kind: Kind? = nil) { self.kind = kind }
        init(node: Node) {
            self.kind = nil
            self.node = node
        }

        /// Produce the node once all values have been encoded, or `nil` if
        /// nothing was encoded. Throws when the encoded shape cannot be
        /// represented as a structured field.
        func makeNode(path: String) throws -> Node? {
            if let error { throw error }
            if let node { return node }
            if let bare { return .bare(bare) }
            switch kind {
            case .keyed: return try makeKeyedNode(path: path)
            case .unkeyed: return try makeUnkeyedNode(path: path)
            case .single, nil: return nil
            }
        }

        private func resolved(path: String) throws -> [(key: String, node: Node)] {
            try keyedEntries.map { entry in
                if let node = entry.node { return (entry.key, node) }
                guard let child = entry.child, let node = try child.makeNode(path: path) else {
                    throw FieldCodingError("no value was encoded for \(entry.key) at \(path)")
                }
                return (entry.key, node)
            }
        }

        private func makeKeyedNode(path: String) throws -> Node {
            let entries = try resolved(path: path)
            // An array-valued `value` cannot be an Item's bare value, so the
            // struct is a Dictionary with a `value` member (`value=(1 2)`).
            let valueIsArray = entries.contains { entry in
                guard entry.key == "value" else { return false }
                if case .innerList = entry.node { return true }
                return false
            }
            if hasValue && !valueIsArray {
                // An Item: `value` is the bare value, the rest are parameters.
                var bareValue: BareItem?
                var params: [(key: String, value: BareItem)] = []
                for entry in entries {
                    guard case .bare(let b) = entry.node else {
                        throw FieldCodingError("\(entry.key) must be a single value (an Item's value and parameters are bare items) at \(path)")
                    }
                    if entry.key == "value" { bareValue = b } else { params.append((entry.key, b)) }
                }
                guard let bareValue, let parameters = Parameters(entries: params) else {
                    throw FieldCodingError("invalid or duplicate parameter key at \(path)")
                }
                return .item(Item(value: bareValue, parameters: parameters))
            }
            var dictEntries: [(key: String, value: Member)] = []
            for entry in entries {
                switch entry.node {
                case .bare(let b):
                    dictEntries.append((entry.key, .item(Item(value: b))))
                case .item(let i):
                    dictEntries.append((entry.key, .item(i)))
                case .innerList(let il):
                    dictEntries.append((entry.key, .innerList(il)))
                case .list, .dictionary:
                    throw FieldCodingError("\(entry.key) cannot be a nested struct, dictionary or array of arrays: a Dictionary member must be an Item or an Inner List (RFC 9651 §3.2) at \(path)")
                }
            }
            guard let dict = Dictionary(entries: dictEntries) else {
                throw FieldCodingError("invalid or duplicate dictionary key at \(path)")
            }
            return .dictionary(dict)
        }

        private func makeUnkeyedNode(path: String) throws -> Node {
            var items: [Item] = []
            for m in members {
                if case .item(let i) = m { items.append(i) }
            }
            if items.count == members.count {
                return .innerList(InnerList(items: items))
            }
            // Members include inner lists: only a top-level List can hold them.
            return .list(List(members: members))
        }
    }
}
