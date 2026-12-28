// iOS 16 SwiftUI APIs needed by apps built for iOS 16 on iOS 15.6.
// Compiled only into EncoreSwiftUIMissing for iOS 15 (module ABI SwiftUI).
import SwiftUI
import UIKit

// MARK: - Navigation

@available(iOS 16.0, *)
public struct NavigationPath: Equatable {
    struct Element {
        let value: Any
        let hashable: AnyHashable
    }
    var elements: [Element] = []

    public init() {}
    public init<S: Sequence>(_ elements: S) where S.Element: Hashable {
        for element in elements { append(element) }
    }
    public var count: Int { elements.count }
    public var isEmpty: Bool { elements.isEmpty }
    public mutating func append<V: Hashable>(_ value: V) {
        elements.append(Element(value: value, hashable: AnyHashable(value)))
    }
    public mutating func removeLast(_ k: Int = 1) {
        guard k > 0 else { return }
        elements.removeLast(min(k, elements.count))
    }
    public static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.elements.map(\.hashable) == rhs.elements.map(\.hashable)
    }
}

final class EncoreNavigationRegistry {
    private var builders: [ObjectIdentifier: (Any) -> AnyView] = [:]

    func register<D: Hashable, C: View>(_ type: D.Type, destination: @escaping (D) -> C) {
        builders[ObjectIdentifier(type)] = { value in AnyView(destination(value as! D)) }
    }

    func destination(for value: Any) -> AnyView? {
        builders[ObjectIdentifier(type(of: value))]?(value)
    }
}

nonisolated(unsafe) private var encoreNavigationBuildStack: [EncoreNavigationRegistry] = []

private struct EncoreNavigationStackHost<Root: View>: View {
    let root: Root
    let registry: EncoreNavigationRegistry
    let pathCount: () -> Int
    let pathElement: (Int) -> Any?
    let pathPop: (Int) -> Void
    let depth: Int

    private var activeBinding: Binding<Bool> {
        Binding(get: { pathCount() > depth }, set: { active in
            if !active { pathPop(depth) }
        })
    }

    private var linkView: some View {
        NavigationLink(destination: AnyView(EncoreNavigationStackHost(root: root, registry: registry, pathCount: pathCount,
                                                                      pathElement: pathElement, pathPop: pathPop, depth: depth + 1)),
                       isActive: activeBinding) {
            EmptyView()
        }
    }

    var body: some View {
        Group {
            if depth == 0 {
                root.background(linkView)
            } else if let element = pathElement(depth - 1), let destination = registry.destination(for: element) {
                destination.background(linkView)
            } else {
                EmptyView().background(linkView)
            }
        }
    }
}

@available(iOS 16.0, *)
@MainActor @preconcurrency public struct NavigationStack<Data, Root>: View where Root: View {
    let root: Root
    let pathCount: () -> Int
    let pathElement: (Int) -> Any?
    let pathPop: (Int) -> Void
    let registry: EncoreNavigationRegistry

    private init(root: () -> Root, pathCount: @escaping () -> Int, pathElement: @escaping (Int) -> Any?, pathPop: @escaping (Int) -> Void) {
        let registry = EncoreNavigationRegistry()
        self.registry = registry
        encoreNavigationBuildStack.append(registry)
        defer { encoreNavigationBuildStack.removeLast() }
        self.root = root()
        self.pathCount = pathCount
        self.pathElement = pathElement
        self.pathPop = pathPop
    }

    @MainActor public init(@ViewBuilder root: () -> Root) where Data == NavigationPath {
        self.init(root: root, pathCount: { 0 }, pathElement: { _ in nil }, pathPop: { _ in })
    }

    @MainActor public init(path: Binding<NavigationPath>, @ViewBuilder root: () -> Root) where Data == NavigationPath {
        self.init(root: root,
                  pathCount: { path.wrappedValue.count },
                  pathElement: { index in
                      let values = path.wrappedValue.elements
                      guard index >= 0 && index < values.count else { return nil }
                      return values[index].value
                  },
                  pathPop: { remaining in
                      var copy = path.wrappedValue
                      while copy.count > remaining { copy.removeLast() }
                      path.wrappedValue = copy
                  })
    }

    @MainActor public init(path: Binding<Data>, @ViewBuilder root: () -> Root) where Data: MutableCollection, Data: RandomAccessCollection, Data: RangeReplaceableCollection, Data.Element: Hashable {
        self.init(root: root,
                  pathCount: { path.wrappedValue.count },
                  pathElement: { index in
                      let values = path.wrappedValue
                      guard index >= 0 && index < values.count else { return nil }
                      let position = values.index(values.startIndex, offsetBy: index)
                      return values[position]
                  },
                  pathPop: { remaining in
                      var values = path.wrappedValue
                      guard values.count > remaining else { return }
                      for _ in remaining..<values.count { values.removeLast() }
                      path.wrappedValue = values
                  })
    }

    public var body: some View {
        NavigationView {
            EncoreNavigationStackHost(root: root, registry: registry, pathCount: pathCount, pathElement: pathElement,
                                      pathPop: pathPop, depth: 0)
        }
        .navigationViewStyle(StackNavigationViewStyle())
    }
}

@available(iOS 16.0, *)
@MainActor @preconcurrency public struct NavigationSplitView<Sidebar, Content, Detail>: View where Sidebar: View, Content: View, Detail: View {
    let sidebar: Sidebar
    let detail: Detail

    public init(@ViewBuilder sidebar: () -> Sidebar, @ViewBuilder detail: () -> Detail) where Content == EmptyView {
        self.sidebar = sidebar()
        self.detail = detail()
    }

    public var body: some View {
        NavigationView { sidebar }
    }
}

// MARK: - LabeledContent

@available(iOS 16.0, *)
public struct LabeledContent<Label, Content> {
    let label: Label
    let content: Content

    init(label: Label, content: Content) {
        self.label = label
        self.content = content
    }
}

@available(iOS 16.0, *)
extension LabeledContent: View where Label: View, Content: View {
    @MainActor @preconcurrency public var body: some View {
        HStack(alignment: .firstTextBaseline) {
            label
            Spacer(minLength: 8)
            content
        }
    }

    nonisolated public init(@ViewBuilder content: () -> Content, @ViewBuilder label: () -> Label) {
        self.init(label: label(), content: content())
    }
}

@available(iOS 16.0, *)
extension LabeledContent where Label == Text, Content: View {
    public init(_ titleKey: LocalizedStringKey, @ViewBuilder content: () -> Content) {
        self.init(label: Text(titleKey), content: content())
    }
    @_disfavoredOverload public init<S: StringProtocol>(_ title: S, @ViewBuilder content: () -> Content) {
        self.init(label: Text(title), content: content())
    }
}

@available(iOS 16.0, *)
extension LabeledContent where Label == Text, Content == Text {
    public init<S: StringProtocol>(_ titleKey: LocalizedStringKey, value: S) {
        self.init(label: Text(titleKey), content: Text(value))
    }
    @_disfavoredOverload public init<S1: StringProtocol, S2: StringProtocol>(_ title: S1, value: S2) {
        self.init(label: Text(title), content: Text(value))
    }
}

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

// Presenting a full-screen cover while a sheet is still dismissing fails or crashes on iOS 15.6. Keep the request
// pending until the sheet has left the hierarchy, then present through the system's isPresented overload.
@available(iOS 14.0, *)
private struct EncoreDeferredFullScreenCover<Item: Identifiable, Cover: View>: ViewModifier {
    @Binding var item: Item?
    let onDismiss: (() -> Void)?
    let cover: (Item) -> Cover
    @State private var shown: Item?
    @State private var isPresented = false
    @State private var generation = 0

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
    nonisolated public func kerning(_ kerning: CGFloat) -> some View { self }
    nonisolated public func scrollContentBackground(_ visibility: Visibility) -> some View { self }
    nonisolated public func persistentSystemOverlays(_ visibility: Visibility) -> some View { self }

    nonisolated public func navigationDestination<D: Hashable, C: View>(for data: D.Type,
                                                                         @ViewBuilder destination: @escaping (D) -> C) -> some View {
        encoreNavigationBuildStack.last?.register(data, destination: destination)
        return self
    }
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
