// ToolbarContent conformance for _ConditionalContent (iOS 16). The type lives in SwiftUI on iOS 15 only
// with its View conformance; this stand-in has the same frozen layout and is compiled separately so its
// conformance descriptor can be given _ConditionalContent's name (see scripts/build_missing.py).
import SwiftUI

private final class EncoreToolbarItems {
    struct Item {
        let id: String
        let placement: ToolbarItemPlacement
        let view: AnyView
    }
    let items: [Item]
    init(_ items: [Item]) { self.items = items }
}

public struct EncoreToolbarItemsContent: ToolbarContent {
    let storage: AnyObject

    init<Content: ToolbarContent>(erasing content: Content) {
        var found: [EncoreToolbarItems.Item] = []
        Self.collect(content, into: &found, depth: 0)
        storage = EncoreToolbarItems(found)
    }

    private static func collect(_ value: Any, into items: inout [EncoreToolbarItems.Item], depth: Int) {
        guard depth < 8 else { return }
        let children = Array(Mirror(reflecting: value).children)
        if String(describing: type(of: value)).hasPrefix("ToolbarItem") {
            let placement = children.lazy.compactMap { $0.value as? ToolbarItemPlacement }.first ?? .automatic
            if let view = children.lazy.compactMap({ $0.value as? any View }).first {
                items.append(EncoreToolbarItems.Item(id: children.lazy.compactMap { $0.value as? String }.first ?? "encore.\(items.count)",
                                                     placement: placement, view: AnyView(view)))
                return
            }
        }
        for child in children { collect(child.value, into: &items, depth: depth + 1) }
    }

    @ToolbarContentBuilder public var body: some CustomizableToolbarContent {
        let items = (storage as! EncoreToolbarItems).items
        ToolbarItem(id: items.first?.id ?? "encore", placement: items.first?.placement ?? .automatic) {
            HStack(spacing: 0) {
                ForEach(items.indices, id: \.self) { index in items[index].view }
            }
        }
    }
}

@frozen public struct EncoreToolbarConditional<TrueContent, FalseContent> {
    @frozen public enum Storage {
        case trueContent(TrueContent)
        case falseContent(FalseContent)
    }
    public let storage: Storage
    public init(_storage: Storage) { self.storage = _storage }
}

extension EncoreToolbarConditional: ToolbarContent where TrueContent: ToolbarContent, FalseContent: ToolbarContent {
    public typealias Body = EncoreToolbarItemsContent
    public var body: Body {
        switch storage {
        case .trueContent(let content): return EncoreToolbarItemsContent(erasing: content)
        case .falseContent(let content): return EncoreToolbarItemsContent(erasing: content)
        }
    }
}
