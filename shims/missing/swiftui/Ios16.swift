// iOS 16 SwiftUI APIs needed by apps built for iOS 16 on iOS 15.6.
// Compiled only into EncoreSwiftUIMissing for iOS 15 (module ABI SwiftUI). Navigation, layout, text and sheets: shims/older15/swiftui.
import SwiftUI
import UIKit

// MARK: - Toolbar

@available(iOS 16.0, *)
public struct ToolbarPlacement {
    let kind: UInt8
    public static var automatic: Self { Self(kind: 0) }
    public static var navigationBar: Self { Self(kind: 1) }
    public static var tabBar: Self { Self(kind: 2) }
    public static var bottomBar: Self { Self(kind: 3) }
}

@available(iOS 16.0, *)
public struct UIHostingControllerSizingOptions: OptionSet, Sendable {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }
    public static let preferredContentSize = Self(rawValue: 1 << 0)
    public static let intrinsicContentSize = Self(rawValue: 1 << 1)
}

private var encoreSizingOptionsKey: UInt8 = 0

@available(iOS 16.0, *)
extension UIHostingController {
    @MainActor public var sizingOptions: UIHostingControllerSizingOptions {
        get {
            let raw = objc_getAssociatedObject(self, &encoreSizingOptionsKey) as? UInt
            return UIHostingControllerSizingOptions(rawValue: Int(raw ?? 0))
        }
        set {
            objc_setAssociatedObject(self, &encoreSizingOptionsKey, UInt(newValue.rawValue),
                                     .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        }
    }
}

@available(iOS 16.0, *)
public struct EncoreSharedBackgroundToolbarContent<Base: ToolbarContent>: ToolbarContent {
    let base: Base
    public var body: Base { return base }
}

@available(iOS 16.0, *)
extension ToolbarContent {
    nonisolated public func sharedBackgroundVisibility(_ visibility: Visibility) -> some ToolbarContent {
        EncoreSharedBackgroundToolbarContent(base: self)
    }
}

@available(iOS 16.0, *)
extension ToolbarContentBuilder {
    public static func buildEither<TrueContent: ToolbarContent, FalseContent: ToolbarContent>(first: TrueContent) -> _ConditionalContent<TrueContent, FalseContent> {
        _ConditionalContent(_storage: .trueContent(first))
    }
    public static func buildEither<TrueContent: ToolbarContent, FalseContent: ToolbarContent>(second: FalseContent) -> _ConditionalContent<TrueContent, FalseContent> {
        _ConditionalContent(_storage: .falseContent(second))
    }
}

// MARK: - View modifiers and environment

// `@State`, which the SDK declares as a macro that the command line tools cannot expand (as Kept in storeui/Tasks.swift).
@propertyWrapper struct EncoreKept<Value>: DynamicProperty {
    private var state: State<Value>
    init(wrappedValue: Value) { state = State(initialValue: wrappedValue) }
    var wrappedValue: Value { get { state.wrappedValue } nonmutating set { state.wrappedValue = newValue } }
    var projectedValue: Binding<Value> { state.projectedValue }
}
extension EncoreKept where Value: ExpressibleByNilLiteral { init() { self.init(wrappedValue: nil) } }

// Presenting a full-screen cover while a sheet is still dismissing fails or crashes on iOS 15.6. Keep the request
// pending until the sheet has left the hierarchy, then present through the system's isPresented overload.
@available(iOS 14.0, *)
private struct EncoreDeferredFullScreenCover<Item: Identifiable, Cover: View>: ViewModifier {
    @Binding var item: Item?
    let onDismiss: (() -> Void)?
    let cover: (Item) -> Cover
    @EncoreKept private var shown: Item?
    @EncoreKept private var isPresented = false
    @EncoreKept private var generation = 0

    init(item: Binding<Item?>, onDismiss: (() -> Void)?, cover: @escaping (Item) -> Cover) {
        _item = item; self.onDismiss = onDismiss; self.cover = cover
    }

    @MainActor public func body(content: Content) -> some View {
        content
            .onChange(of: item?.id) { _ in
                if item == nil && isPresented { isPresented = false }
                schedule()
            }
            .onAppear { if item != nil { schedule() } }
            .fullScreenCover(isPresented: $isPresented, onDismiss: {
                let dismissed = shown
                shown = nil
                if let dismissed = dismissed, item?.id == dismissed.id { item = nil }
                onDismiss?()
            }) {
                if let shown = shown { cover(shown) }
            }
    }

    @MainActor private func schedule() {
        guard item != nil else { return }
        generation &+= 1
        let token = generation
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { attempt(token) }
    }

    @MainActor private func attempt(_ token: Int) {
        guard token == generation, let pending = item else { return }
        if EncorePresentation.busy {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { attempt(token) }
            return
        }
        shown = pending
        isPresented = true
    }
}

@MainActor private enum EncorePresentation {
    static var busy: Bool {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        guard var controller = (scenes.flatMap(\.windows).first(where: \.isKeyWindow)
            ?? scenes.flatMap(\.windows).first)?.rootViewController else { return false }
        while let presented = controller.presentedViewController {
            if presented.isBeingPresented || presented.isBeingDismissed { return true }
            controller = presented
        }
        return false
    }
}

@available(iOS 14.0, *)
extension View {
    public func fullScreenCover<Item, Content>(item: Binding<Item?>, onDismiss: (() -> Void)? = nil,
                                               @ViewBuilder content: @escaping (Item) -> Content) -> some View
        where Item: Identifiable, Content: View {
        modifier(EncoreDeferredFullScreenCover(item: item, onDismiss: onDismiss, cover: content))
    }
}

@available(iOS 16.0, *)
extension View {
    nonisolated public func toolbar(_ visibility: Visibility, for bars: ToolbarPlacement...) -> some View { self }
    nonisolated public func toolbarBackground<S: ShapeStyle>(_ style: S, for bars: ToolbarPlacement...) -> some View { self }
    nonisolated public func toolbarBackground(_ visibility: Visibility, for bars: ToolbarPlacement...) -> some View { self }
    nonisolated public func toolbarColorScheme(_ colorScheme: ColorScheme?, for bars: ToolbarPlacement...) -> some View { self }
    nonisolated public func persistentSystemOverlays(_ visibility: Visibility) -> some View { self }
}

private struct EncoreTintKey: EnvironmentKey {
    static var defaultValue: AnyShapeStyle? { nil }
}

@available(iOS 16.0, *)
extension EnvironmentValues {
    public var tint: AnyShapeStyle? {
        get { self[EncoreTintKey.self] }
        set { self[EncoreTintKey.self] = newValue }
    }
}

@available(iOS 16.0, *)
extension UIViewRepresentable {
    @MainActor @preconcurrency public func sizeThatFits(_ proposal: ProposedViewSize, uiView: UIViewType, context: Context) -> CGSize? { nil }
}

@available(iOS 16.0, *)
extension UIViewControllerRepresentable {
    @MainActor @preconcurrency public func sizeThatFits(_ proposal: ProposedViewSize, uiViewController: UIViewControllerType, context: Context) -> CGSize? { nil }
}
