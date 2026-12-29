// ToolbarContent conformances for _ConditionalContent and Optional (iOS 16). The type lives in SwiftUI on iOS 15 only
// with its View conformance; this stand-in has the same frozen layout and is compiled separately so its
// conformance descriptor can be given _ConditionalContent's name (see scripts/build_missing.py).
import SwiftUI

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
        case .trueContent(let content): return EncoreToolbarItemsContent(content)
        case .falseContent(let content): return EncoreToolbarItemsContent(content)
        }
    }
}

// `if` without `else` in a toolbar: Optional, with the same layout.
@frozen public enum EncoreToolbarOptional<Wrapped> {
    case none
    case some(Wrapped)
}
extension EncoreToolbarOptional: ToolbarContent where Wrapped: ToolbarContent {
    public typealias Body = EncoreToolbarItemsContent
    public var body: Body {
        if case .some(let content) = self { return EncoreToolbarItemsContent(content) }
        return EncoreToolbarItemsContent(storage: EncoreToolbarNothing())
    }
}
extension EncoreToolbarOptional: CustomizableToolbarContent where Wrapped: CustomizableToolbarContent {}
