// iOS 16+ SwiftUI view modifiers that iOS 15.6 lacks. Their opaque return types appear in inlined
// view body types; a missing opaque type descriptor collapses the whole view type to ().
import SwiftUI

@available(iOS 16.0, *)
extension View {
    public func presentationDetents(_ detents: Set<PresentationDetent>) -> some View { self }
    public func presentationDragIndicator(_ visibility: Visibility) -> some View { self }
    public func toolbarRole(_ role: ToolbarRole) -> some View { self }
    public func scrollIndicators(_ visibility: ScrollIndicatorVisibility, axes: Axis.Set = [.vertical, .horizontal]) -> some View { self }
    public func scrollDismissesKeyboard(_ mode: ScrollDismissesKeyboardMode) -> some View { self }
    public func underline(_ isActive: Bool = true, pattern: Text.LineStyle.Pattern = .solid, color: Color? = nil) -> some View { self }
}

@available(iOS 26.0, *)
extension View {
    public func searchToolbarBehavior(_ behavior: SearchToolbarBehavior) -> some View { self }
    public func glassEffect(_ glass: Glass = .regular, in shape: some Shape = DefaultGlassEffectShape()) -> some View { self }
}
