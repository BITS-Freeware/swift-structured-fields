import Foundation

/// An item: a bare value with optional parameters.
///
/// This is the unit of a List and the value of a Dictionary member. A
/// top-level Item is a bare value with parameters.
public struct Item: Equatable, Hashable, Sendable {
    /// The bare value.
    public let value: BareItem
    /// The parameters, in order.
    public let parameters: Parameters

    /// Creates an item with a bare value and no parameters.
    public init(value: BareItem) {
        self.value = value
        self.parameters = Parameters()
    }

    /// Creates an item with a bare value and parameters.
    public init(value: BareItem, parameters: Parameters) {
        self.value = value
        self.parameters = parameters
    }
}

/// An inner list: a list of items, appearing inside a List or as a
/// Dictionary member value.
public struct InnerList: Equatable, Hashable, Sendable {
    /// The items, in order.
    public let items: [Item]

    /// Creates an inner list from items.
    public init(items: [Item]) {
        self.items = items
    }

    /// The number of items.
    public var count: Int { items.count }

    /// Whether the inner list is empty.
    public var isEmpty: Bool { items.isEmpty }
}
