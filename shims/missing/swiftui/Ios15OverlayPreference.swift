// SwiftUI 16 added the frozen _OverlayPreferenceModifier that inlined overlayPreferenceValue builds on iOS 16+.
// iOS 15.6 has no such type; an app whose body type names it resolves to a null descriptor. A stand-in with the
// same frozen layout and ViewModifier conformance keeps the metadata and conformance checks alive; its body is
// the identity modifier.
import SwiftUI

@available(iOS 15.0, *)
@frozen public struct _OverlayPreferenceModifier<Key, Overlay>: ViewModifier where Key: PreferenceKey, Overlay: View {
    public var transform: (Key.Value) -> Overlay
    public var alignment: Alignment

    public init(alignment: Alignment, @ViewBuilder transform: @escaping (Key.Value) -> Overlay) {
        self.transform = transform
        self.alignment = alignment
    }

    public func body(content: Content) -> some View {
        content
    }
}
