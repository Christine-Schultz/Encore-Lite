// SwiftUI 18's inlined onGeometryChange builds a frozen _GeometryActionModifier that iOS 15.6 lacks; a
// missing generic type collapses the whole view type name to (). Match the frozen layout and ViewModifier
// conformance, and drive the action from a GeometryReader preference.
import SwiftUI

private struct EncoreGeometryActionKey<Value: Equatable>: PreferenceKey {
    static var defaultValue: Value? { nil }
    static func reduce(value: inout Value?, nextValue: () -> Value?) {
        if let next = nextValue() { value = next }
    }
}

@available(iOS 15.0, *)
@frozen public struct _GeometryActionModifier<Value>: ViewModifier where Value: Equatable, Value: Sendable {
    public var value: @Sendable (GeometryProxy) -> Value
    public var action: (Value) -> Void

    public init(value: @escaping @Sendable (GeometryProxy) -> Value, action: @escaping (Value) -> Void) {
        self.value = value
        self.action = action
    }

    public func body(content: Content) -> some View {
        content.background(
            GeometryReader { proxy in
                Color.clear.preference(key: EncoreGeometryActionKey<Value>.self, value: value(proxy))
            }
        ).onPreferenceChange(EncoreGeometryActionKey<Value>.self) { value in
            if let value { action(value) }
        }
    }
}
