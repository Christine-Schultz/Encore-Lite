// NavigationStack for iOS 15: a NavigationView with one hidden link per level, all driven by one list of what is open.
import SwiftUI
import UIKit

public struct NavigationPath: Equatable {
    var elements: [AnyHashable] = []
    public init() {}
    public init<S: Sequence>(_ elements: S) where S.Element: Hashable { self.elements = elements.map { AnyHashable($0) } }
    public init<S: Sequence>(_ elements: S) where S.Element: Hashable, S.Element: Decodable, S.Element: Encodable { self.elements = elements.map { AnyHashable($0) } }
    public init(_ codable: CodableRepresentation) { elements = codable.elements }
    public var count: Int { elements.count }
    public var isEmpty: Bool { elements.isEmpty }
    public var codable: CodableRepresentation? { elements.allSatisfy { $0.base is any Encodable } ? CodableRepresentation(elements: elements) : nil }
    public mutating func append<V: Hashable>(_ value: V) { elements.append(AnyHashable(value)) }
    public mutating func append<V: Hashable & Decodable & Encodable>(_ value: V) { elements.append(AnyHashable(value)) }
    public mutating func removeLast(_ k: Int = 1) { elements.removeLast(min(max(k, 0), elements.count)) }
    public static func == (a: Self, b: Self) -> Bool { a.elements == b.elements }

    // A list of pairs from the last element to the first: the name of the type, the value as JSON.
    public struct CodableRepresentation: Codable, Equatable {
        let elements: [AnyHashable]
        init(elements: [AnyHashable]) { self.elements = elements }
        public init(from decoder: any Decoder) throws {
            var list = try decoder.unkeyedContainer(), found: [AnyHashable] = []
            while !list.isAtEnd {
                let name = try list.decode(String.self), text = try list.decode(String.self)
                guard let type = _typeByName(name) as? any Decodable.Type, let value = try JSONDecoder().decode(type, from: Data(text.utf8)) as? any Hashable
                else { throw DecodingError.dataCorruptedError(in: list, debugDescription: "\(name) is not a type of this app") }
                found.append(AnyHashable(value))
            }
            elements = found.reversed()
        }
        public func encode(to encoder: any Encoder) throws {
            var list = encoder.unkeyedContainer()
            for element in elements.reversed() {
                guard let value = element.base as? any Encodable, let name = _mangledTypeName(type(of: element.base)) else { continue }
                try list.encode(name)
                try list.encode(String(decoding: JSONEncoder().encode(value), as: UTF8.self))
            }
        }
        public static func == (a: Self, b: Self) -> Bool { a.elements == b.elements }
    }
}

// MARK: - What is open

final class EncoreNavigation: ObservableObject {
    enum Item: Equatable {
        case value(AnyHashable), local(ObjectIdentifier)
        var isLocal: Bool { if case .local = self { return true }; return false }
    }
    @Published private(set) var items: [Item] = []
    private var builders: [ObjectIdentifier: (Any) -> AnyView] = [:]
    var locals: [ObjectIdentifier: EncoreLocalDestination] = [:]
    var write: (([AnyHashable]) -> Void)?
    private var wanted: [Item] = []
    private var stepping = false
    /// What each level showed last. A level that closes keeps its view until it has moved away.
    private var last: [Int: AnyView] = [:]
    weak var anchor: UIView?

    private static var all: [Weak] = []
    private struct Weak { weak var navigation: EncoreNavigation? }
    init() { EncoreNavigation.all.removeAll { $0.navigation == nil }; EncoreNavigation.all.append(Weak(navigation: self)) }

    /// The stack that a link just tapped belongs to: in a window, with nothing presented over it.
    static var current: EncoreNavigation? {
        let open = all.compactMap(\.navigation).filter { $0.anchor?.window != nil }
        return open.last { navigation in
            var responder: UIResponder? = navigation.anchor
            while let current = responder {
                if let controller = current as? UIViewController, let presented = controller.presentedViewController, !presented.isBeingDismissed { return false }
                responder = current.next
            }
            return true
        } ?? open.last
    }

    func register<D: Hashable>(_ type: D.Type, _ build: @escaping (D) -> AnyView) {
        let new = builders[ObjectIdentifier(type)] == nil
        builders[ObjectIdentifier(type)] = { ($0 as? D).map(build) ?? AnyView(EmptyView()) }
        // A value may already be open whose destination was not known yet.
        if new, items.contains(where: { if case .value(let v) = $0 { return Swift.type(of: v.base) == type }; return false }) {
            DispatchQueue.main.async { self.objectWillChange.send() }
        }
    }
    func view(_ depth: Int) -> AnyView {
        guard depth < items.count else { return last[depth] ?? AnyView(EmptyView()) }
        let view: AnyView
        switch items[depth] {
        case .value(let value): view = builders[ObjectIdentifier(Swift.type(of: value.base))]?(value.base) ?? AnyView(EmptyView())
        case .local(let id): view = locals[id]?.build() ?? last[depth] ?? AnyView(EmptyView())
        }
        last[depth] = view
        return view
    }
    private var values: [AnyHashable] { items.compactMap { if case .value(let v) = $0 { return v }; return nil } }

    func append(_ value: AnyHashable) { set(items + [.value(value)]) ; report() }
    func open(_ local: EncoreLocalDestination) { if !items.contains(.local(ObjectIdentifier(local))) { set(items + [.local(ObjectIdentifier(local))]) } }
    func close(_ local: EncoreLocalDestination) { if let at = items.firstIndex(of: .local(ObjectIdentifier(local))) { cut(at) } }
    /// Closes everything from this level on: the back button, or dismiss().
    func cut(_ depth: Int) {
        guard depth < items.count else { return }
        let closed = items[depth...]
        wanted = Array(items.prefix(depth))
        items = wanted
        for case .local(let id) in closed { locals[id]?.closed() }
        if closed.contains(where: { !$0.isLocal }) { report() }
    }
    private func report() { write?(wanted.compactMap { if case .value(let v) = $0 { return v }; return nil }) }

    /// The app's own list changed.
    func follow(_ path: [AnyHashable]) {
        let known: [AnyHashable] = wanted.compactMap { if case .value(let v) = $0 { return v }; return nil }
        guard path != known else { return }
        var kept: [Item] = [], rest = path[...]
        for item in wanted {
            if case .value(let v) = item { guard rest.first == v else { break }; rest = rest.dropFirst() } else if rest.isEmpty { break }
            kept.append(item)
        }
        set(kept + rest.map { .value($0) })
    }
    /// iOS 15 opens one level at a time; more than one at once would leave it in between.
    private func set(_ new: [Item]) {
        wanted = new
        step()
    }
    private func step() {
        guard !stepping, items != wanted else { return }
        let common = zip(items, wanted).prefix { $0 == $1 }.count
        if items.count > common {
            let closed = items[common...]
            items = Array(items.prefix(common))
            for case .local(let id) in closed { locals[id]?.closed() }
        } else {
            items.append(wanted[common])
        }
        guard items != wanted else { return }
        stepping = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.65) { self.stepping = false; self.step() }
    }
}

private struct EncoreNavigationKey: EnvironmentKey { nonisolated(unsafe) static let defaultValue: EncoreNavigation? = nil }
extension EnvironmentValues {
    var encoreNavigation: EncoreNavigation? {
        get { self[EncoreNavigationKey.self] }
        set { self[EncoreNavigationKey.self] = newValue }
    }
}

private struct EncoreNavigationAnchor: UIViewRepresentable {
    let navigation: EncoreNavigation
    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.isUserInteractionEnabled = false
        view.isHidden = true
        navigation.anchor = view
        return view
    }
    func updateUIView(_ view: UIView, context: Context) {}
}

private struct EncoreNavigationLevel<Content: View>: View {
    @ObservedObject var navigation: EncoreNavigation
    let depth: Int
    let content: Content

    var body: some View {
        content.background(
            NavigationLink(isActive: Binding(get: { navigation.items.count > depth }, set: { if !$0 { navigation.cut(depth) } })) {
                EncoreNavigationNext(navigation: navigation, depth: depth)
            } label: { EmptyView() }
            .isDetailLink(false)
            .accessibilityHidden(true)
        )
    }
}
private struct EncoreNavigationNext: View {
    @ObservedObject var navigation: EncoreNavigation
    let depth: Int
    var body: AnyView { AnyView(EncoreNavigationLevel(navigation: navigation, depth: depth + 1, content: navigation.view(depth)).environment(\.encoreNavigation, navigation)) }
}

struct EncoreNavigationHost<Root: View>: View {
    let root: Root
    let path: [AnyHashable]?
    let write: (([AnyHashable]) -> Void)?
    @StateObject private var navigation: EncoreNavigation

    init(root: Root, path: [AnyHashable]?, write: (([AnyHashable]) -> Void)?) {
        (self.root, self.path, self.write) = (root, path, write)
        _navigation = StateObject(wrappedValue: EncoreNavigation())
    }
    var body: some View {
        let _ = (navigation.write = write)
        NavigationView {
            EncoreNavigationLevel(navigation: navigation, depth: 0, content: root.environment(\.encoreNavigation, navigation))
        }
        .navigationViewStyle(.stack)
        .background(EncoreNavigationAnchor(navigation: navigation))
        .onAppear { if let path { navigation.follow(path) } }
        .onChange(of: path) { if let path = $0 { navigation.follow(path) } }
    }
}

@MainActor @preconcurrency public struct NavigationStack<Data, Root: View>: View {
    let root: Root
    let path: (() -> [AnyHashable])?
    let write: (([AnyHashable]) -> Void)?

    nonisolated public init(@ViewBuilder root: () -> Root) where Data == EncoreSwiftUI16::NavigationPath { (self.root, path, write) = (root(), nil, nil) }
    nonisolated public init(path: Binding<EncoreSwiftUI16::NavigationPath>, @ViewBuilder root: () -> Root) where Data == EncoreSwiftUI16::NavigationPath {
        self.root = root()
        self.path = { path.wrappedValue.elements }
        write = { path.wrappedValue.elements = $0 }
    }
    nonisolated public init(path: Binding<Data>, @ViewBuilder root: () -> Root) where Data: MutableCollection, Data: RandomAccessCollection, Data: RangeReplaceableCollection, Data.Element: Hashable {
        self.root = root()
        self.path = { path.wrappedValue.map { AnyHashable($0) } }
        write = { path.wrappedValue = Data($0.compactMap { $0.base as? Data.Element }) }
    }
    public var body: some View { EncoreNavigationHost(root: root, path: path?(), write: write) }
}

// MARK: - Destinations and links

final class EncoreLocalDestination: ObservableObject {
    var build: () -> AnyView = { AnyView(EmptyView()) }
    var closed: () -> Void = {}
}
/// Tells the stack how to show a type of value. A view of its own: iOS 15 does not run a modifier's body that only returns the content.
private struct EncoreDestination<D: Hashable>: View {
    let build: (D) -> AnyView
    private let navigation = Environment(\.encoreNavigation)
    init(build: @escaping (D) -> AnyView) { self.build = build }
    var body: some View {
        let _ = navigation.wrappedValue?.register(D.self, build)
        Color.clear.frame(width: 0, height: 0).accessibilityHidden(true)
    }
}
private struct EncorePresentedDestination: ViewModifier {
    let isPresented: Bool
    let close: () -> Void
    let build: () -> AnyView
    private let navigation = Environment(\.encoreNavigation)
    @StateObject private var local: EncoreLocalDestination

    init(isPresented: Bool, close: @escaping () -> Void, build: @escaping () -> AnyView) {
        (self.isPresented, self.close, self.build) = (isPresented, close, build)
        _local = StateObject(wrappedValue: EncoreLocalDestination())
    }
    private func follow(_ open: Bool) {
        guard let navigation = navigation.wrappedValue else { return }
        navigation.locals[ObjectIdentifier(local)] = local
        open ? navigation.open(local) : navigation.close(local)
    }
    func body(content: Content) -> some View {
        let _ = (local.build = build, local.closed = close)
        content.background(Group {
            if navigation.wrappedValue == nil {
                NavigationLink(isActive: Binding(get: { isPresented }, set: { if !$0 { close() } })) { build() } label: { EmptyView() }.isDetailLink(false).accessibilityHidden(true)
            }
        })
        .onAppear { if isPresented { follow(true) } }
        .onChange(of: isPresented) { follow($0) }
    }
}
extension View {
    nonisolated public func navigationDestination<D: Hashable, C: View>(for data: D.Type, @ViewBuilder destination: @escaping (D) -> C) -> some View {
        background(EncoreDestination<D> { AnyView(destination($0)) })
    }
    nonisolated public func navigationDestination<V: View>(isPresented: Binding<Bool>, @ViewBuilder destination: () -> V) -> some View {
        let view = destination()
        return modifier(EncorePresentedDestination(isPresented: isPresented.wrappedValue, close: { isPresented.wrappedValue = false }, build: { AnyView(view) }))
    }
    nonisolated public func navigationDestination<D: Hashable, C: View>(item: Binding<D?>, @ViewBuilder destination: @escaping (D) -> C) -> some View {
        modifier(EncorePresentedDestination(isPresented: item.wrappedValue != nil, close: { item.wrappedValue = nil },
                                            build: { item.wrappedValue.map { AnyView(destination($0)) } ?? AnyView(EmptyView()) }))
    }
    nonisolated public func navigationSplitViewColumnWidth(_ width: CGFloat) -> some View { self }
    nonisolated public func navigationSplitViewColumnWidth(min: CGFloat? = nil, ideal: CGFloat, max: CGFloat? = nil) -> some View { self }
}

extension NavigationLink where Destination == Never {
    // A link of the system whose switch is ours: it looks and behaves like one, also in a list, and never opens itself.
    // Never and EmptyView take no space, so the two kinds of link are the same in memory.
    nonisolated private static func link(_ value: AnyHashable?, _ label: () -> Label) -> NavigationLink<Label, Never> {
        let link = NavigationLink<Label, EmptyView>(isActive: Binding(get: { false }, set: { on in
            guard on, let value else { return }
            DispatchQueue.main.async { EncoreNavigation.current?.append(value) }
        }), destination: { EmptyView() }, label: label)
        return unsafeBitCast(link, to: NavigationLink<Label, Never>.self)
    }
    nonisolated public init<P: Hashable>(value: P?, @ViewBuilder label: () -> Label) { self = Self.link(value.map { AnyHashable($0) }, label) }
    nonisolated public init<P: Hashable & Decodable & Encodable>(value: P?, @ViewBuilder label: () -> Label) { self = Self.link(value.map { AnyHashable($0) }, label) }
    nonisolated public init<P: Hashable>(_ titleKey: LocalizedStringKey, value: P?) where Label == Text { self = Self.link(value.map { AnyHashable($0) }) { Text(titleKey) } }
    nonisolated public init<P: Hashable & Decodable & Encodable>(_ titleKey: LocalizedStringKey, value: P?) where Label == Text {
        self = Self.link(value.map { AnyHashable($0) }) { Text(titleKey) }
    }
    @_disfavoredOverload nonisolated public init<S: StringProtocol, P: Hashable>(_ title: S, value: P?) where Label == Text {
        self = Self.link(value.map { AnyHashable($0) }) { Text(title) }
    }
    @_disfavoredOverload nonisolated public init<S: StringProtocol, P: Hashable & Decodable & Encodable>(_ title: S, value: P?) where Label == Text {
        self = Self.link(value.map { AnyHashable($0) }) { Text(title) }
    }
}

// MARK: - Split views

public struct NavigationSplitViewVisibility: Equatable, Codable, Sendable {
    let kind: UInt8
    public static var automatic: Self { Self(kind: 0) }
    public static var all: Self { Self(kind: 1) }
    public static var doubleColumn: Self { Self(kind: 2) }
    public static var detailOnly: Self { Self(kind: 3) }
}
@MainActor @preconcurrency public struct NavigationSplitView<Sidebar: View, Content: View, Detail: View>: View {
    let sidebar: Sidebar, content: Content, detail: Detail
    nonisolated public init(@ViewBuilder sidebar: () -> Sidebar, @ViewBuilder content: () -> Content, @ViewBuilder detail: () -> Detail) {
        (self.sidebar, self.content, self.detail) = (sidebar(), content(), detail())
    }
    nonisolated public init(columnVisibility: Binding<EncoreSwiftUI16::NavigationSplitViewVisibility>, @ViewBuilder sidebar: () -> Sidebar, @ViewBuilder content: () -> Content, @ViewBuilder detail: () -> Detail) {
        (self.sidebar, self.content, self.detail) = (sidebar(), content(), detail())
    }
    nonisolated public init(@ViewBuilder sidebar: () -> Sidebar, @ViewBuilder detail: () -> Detail) where Content == EmptyView {
        (self.sidebar, content, self.detail) = (sidebar(), EmptyView(), detail())
    }
    nonisolated public init(columnVisibility: Binding<EncoreSwiftUI16::NavigationSplitViewVisibility>, @ViewBuilder sidebar: () -> Sidebar, @ViewBuilder detail: () -> Detail) where Content == EmptyView {
        (self.sidebar, content, self.detail) = (sidebar(), EmptyView(), detail())
    }
    @ViewBuilder public var body: some View {
        if Content.self == EmptyView.self {
            NavigationView { sidebar; detail }.navigationViewStyle(.columns)
        } else {
            NavigationView { sidebar; content; detail }.navigationViewStyle(.columns)
        }
    }
}
