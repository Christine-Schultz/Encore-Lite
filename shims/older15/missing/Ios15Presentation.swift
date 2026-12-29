// iOS 16+ SwiftUI view modifiers that iOS 15.6 lacks. Their opaque return types appear in inlined
// view body types; a missing opaque type descriptor collapses the whole view type to ().
import SwiftUI

@available(iOS 26.0, *)
extension View {
    public func searchToolbarBehavior(_ behavior: SearchToolbarBehavior) -> some View { self }
}
