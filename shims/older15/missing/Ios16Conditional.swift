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
        return EncoreToolbarItemsContent(ToolbarItemGroup { EmptyView() })       // iOS 15 wants a list, if an empty one
    }
}
extension EncoreToolbarOptional: CustomizableToolbarContent where Wrapped: CustomizableToolbarContent {}
extension EncoreToolbarConditional: CustomizableToolbarContent where TrueContent: CustomizableToolbarContent, FalseContent: CustomizableToolbarContent {}

// Menu commands behind an `if` (iOS 16): a phone shows them nowhere, only a keyboard's shortcuts know them. They are left out.
@frozen public struct EncoreCommandsConditional<TrueContent, FalseContent> {
    public let storage: EncoreToolbarConditional<TrueContent, FalseContent>.Storage
}
extension EncoreCommandsConditional: Commands where TrueContent: Commands, FalseContent: Commands {
    public var body: some Commands { EmptyCommands() }
}
@frozen public enum EncoreCommandsOptional<Wrapped> {
    case none
    case some(Wrapped)
}
extension EncoreCommandsOptional: Commands where Wrapped: Commands {
    public var body: some Commands { EmptyCommands() }
}
