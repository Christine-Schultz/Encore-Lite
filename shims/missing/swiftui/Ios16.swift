// iOS 16 SwiftUI APIs needed by apps built for iOS 16 on iOS 15.6.
// Compiled only into EncoreSwiftUIMissing for iOS 15 (module ABI SwiftUI).
import Combine
import CoreLocation
import ObjectiveC
import SwiftUI
import UIKit

// Temporary device diagnostic for the AIDA64 GPS screen; remove after the cause is found.
nonisolated(unsafe) private var encoreGPUDiagInstalled = false
nonisolated(unsafe) private var encoreGPSetDelegateIMP: IMP?
nonisolated(unsafe) private var encoreGPRequestIMP: IMP?
nonisolated(unsafe) private var encoreGPStartIMP: IMP?
nonisolated(unsafe) private var encoreGPStopIMP: IMP?
nonisolated(unsafe) private var encoreGPAuthIMP: IMP?
nonisolated(unsafe) private var encoreGPUpdateIMP: IMP?
nonisolated(unsafe) private var encoreGPFailIMP: IMP?

private func encoreGPSLog(_ line: String) {
    let urls = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)
    guard let url = urls.first?.appendingPathComponent("encore-gps-diag.log") else { return }
    let text = "\(Date().timeIntervalSince1970) [\(Thread.isMainThread ? "main" : "bg")] \(line)\n"
    if let data = text.data(using: .utf8) {
        if FileManager.default.fileExists(atPath: url.path) {
            if let h = try? FileHandle(forWritingTo: url) {
                h.seekToEndOfFile(); h.write(data); try? h.close()
            }
        } else {
            try? data.write(to: url)
        }
    }
}

private let encoreGPSetDelegate: @convention(c) (AnyObject, Selector, AnyObject?) -> Void = { obj, sel, delegate in
    let manager = obj as? CLLocationManager
    let name = delegate.map { String(describing: type(of: $0)) } ?? "nil"
    encoreGPSLog("setDelegate delegate=\(name) auth=\(manager?.authorizationStatus.rawValue ?? -1) services=\(CLLocationManager.locationServicesEnabled())")
    if let imp = encoreGPSetDelegateIMP {
        unsafeBitCast(imp, to: (@convention(c) (AnyObject, Selector, AnyObject?) -> Void).self)(obj, sel, delegate)
    }
    encoreGPSLog("setDelegate done auth=\(manager?.authorizationStatus.rawValue ?? -1)")
}
private let encoreGPRequest: @convention(c) (AnyObject, Selector) -> Void = { obj, sel in
    let manager = obj as? CLLocationManager
    encoreGPSLog("requestWhenInUseAuthorization auth=\(manager?.authorizationStatus.rawValue ?? -1)")
    if let imp = encoreGPRequestIMP {
        unsafeBitCast(imp, to: (@convention(c) (AnyObject, Selector) -> Void).self)(obj, sel)
    }
}
private func encoreGPProviderState(_ object: AnyObject?) -> String {
    guard let object else { return "nil" }
    let words = Unmanaged.passUnretained(object).toOpaque().assumingMemoryBound(to: UInt.self)
    return "onEvent=\(words[1]) ctx=\(words[2]) manager=\(words[3]) flags=\(words[4])"
}
private let encoreGPStart: @convention(c) (AnyObject, Selector) -> Void = { obj, sel in
    let manager = obj as? CLLocationManager
    encoreGPSLog("startUpdatingLocation auth=\(manager?.authorizationStatus.rawValue ?? -1) delegate=\(manager?.delegate.map { String(describing: type(of: $0)) } ?? "nil") state=\(encoreGPProviderState(manager?.delegate))")
    if let imp = encoreGPStartIMP {
        unsafeBitCast(imp, to: (@convention(c) (AnyObject, Selector) -> Void).self)(obj, sel)
    }
}
private let encoreGPStop: @convention(c) (AnyObject, Selector) -> Void = { obj, sel in
    encoreGPSLog("stopUpdatingLocation")
    if let imp = encoreGPStopIMP {
        unsafeBitCast(imp, to: (@convention(c) (AnyObject, Selector) -> Void).self)(obj, sel)
    }
}
private let encoreGPAuth: @convention(c) (AnyObject, Selector, AnyObject) -> Void = { obj, sel, manager in
    encoreGPSLog("provider didChangeAuthorization managerAuth=\((manager as? CLLocationManager)?.authorizationStatus.rawValue ?? -1) state=\(encoreGPProviderState(obj))")
    if let imp = encoreGPAuthIMP {
        unsafeBitCast(imp, to: (@convention(c) (AnyObject, Selector, AnyObject) -> Void).self)(obj, sel, manager)
    }
    encoreGPSLog("provider didChangeAuthorization returned")
}
private let encoreGPUpdate: @convention(c) (AnyObject, Selector, AnyObject, NSArray) -> Void = { obj, sel, manager, locations in
    encoreGPSLog("provider didUpdateLocations count=\(locations.count) state=\(encoreGPProviderState(obj))")
    if let imp = encoreGPUpdateIMP {
        unsafeBitCast(imp, to: (@convention(c) (AnyObject, Selector, AnyObject, NSArray) -> Void).self)(obj, sel, manager, locations)
    }
}
private let encoreGPFail: @convention(c) (AnyObject, Selector, AnyObject, NSError) -> Void = { obj, sel, manager, error in
    encoreGPSLog("provider didFailWithError \(error.domain) \(error.code)")
    if let imp = encoreGPFailIMP {
        unsafeBitCast(imp, to: (@convention(c) (AnyObject, Selector, AnyObject, NSError) -> Void).self)(obj, sel, manager, error)
    }
}

private func encoreGPSizzle(_ cls: AnyClass, _ name: String, _ replacement: IMP) -> IMP? {
    let sel = NSSelectorFromString(name)
    guard let method = class_getInstanceMethod(cls, sel) else {
        encoreGPSLog("missing method \(name)")
        return nil
    }
    return method_setImplementation(method, replacement)
}

private func encoreInstallGPSDiag() {
    guard !encoreGPUDiagInstalled else { return }
    encoreGPUDiagInstalled = true
    encoreGPSLog("install")
    let managerClass: AnyClass = CLLocationManager.self
    encoreGPSetDelegateIMP = encoreGPSizzle(managerClass, "setDelegate:", unsafeBitCast(encoreGPSetDelegate, to: IMP.self))
    encoreGPRequestIMP = encoreGPSizzle(managerClass, "requestWhenInUseAuthorization", unsafeBitCast(encoreGPRequest, to: IMP.self))
    encoreGPStartIMP = encoreGPSizzle(managerClass, "startUpdatingLocation", unsafeBitCast(encoreGPStart, to: IMP.self))
    encoreGPStopIMP = encoreGPSizzle(managerClass, "stopUpdatingLocation", unsafeBitCast(encoreGPStop, to: IMP.self))
    if let provider = NSClassFromString("_TtC6AIDA6423CoreLocationGPSProvider") {
        encoreGPAuthIMP = encoreGPSizzle(provider, "locationManagerDidChangeAuthorization:", unsafeBitCast(encoreGPAuth, to: IMP.self))
        encoreGPUpdateIMP = encoreGPSizzle(provider, "locationManager:didUpdateLocations:", unsafeBitCast(encoreGPUpdate, to: IMP.self))
        encoreGPFailIMP = encoreGPSizzle(provider, "locationManager:didFailWithError:", unsafeBitCast(encoreGPFail, to: IMP.self))
    } else {
        encoreGPSLog("provider class not found")
    }
}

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

final class EncoreNavigationRegistry: ObservableObject {
    let objectWillChange = ObservableObjectPublisher()
    private var builders: [ObjectIdentifier: (Any) -> AnyView] = [:]

    func register<D: Hashable, C: View>(_ type: D.Type, destination: @escaping (D) -> C) {
        let key = ObjectIdentifier(type)
        let existed = builders[key] != nil
        if !existed { encoreGPSLog("nav register \(type)") }
        builders[key] = { value in AnyView(destination(value as! D)) }
        // A pushed stack can already be looking for its destination during the first layout pass.
        if !existed {
            DispatchQueue.main.async { [weak self] in self?.objectWillChange.send() }
        }
    }

    func destination(for value: Any) -> AnyView? {
        builders[ObjectIdentifier(type(of: value))]?(value)
    }
}

private struct EncoreNavigationRegistryKey: EnvironmentKey {
    static var defaultValue: EncoreNavigationRegistry? { nil }
}

extension EnvironmentValues {
    var encoreNavigationRegistry: EncoreNavigationRegistry? {
        get { self[EncoreNavigationRegistryKey.self] }
        set { self[EncoreNavigationRegistryKey.self] = newValue }
    }
}

private struct EncoreNavigationDestinationModifier<D: Hashable, C: View>: ViewModifier {
    let dataType: D.Type
    let destination: (D) -> C
    @Environment(\.encoreNavigationRegistry) private var registry

    func body(content: Content) -> some View {
        registry?.register(dataType, destination: destination)
        return content
    }
}

private struct EncoreNavigationStackHost<Root: View>: View {
    let root: Root
    @ObservedObject var registry: EncoreNavigationRegistry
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
        let count = pathCount()
        let element = depth > 0 ? pathElement(depth - 1) : nil
        let found = element.flatMap { registry.destination(for: $0) }
        let _ = (depth > 0 || count > 0) ? encoreGPSLog("nav host depth=\(depth) count=\(count) element=\(element.map { String(describing: type(of: $0)) } ?? "nil") dest=\(found != nil) registry=\(ObjectIdentifier(registry))") : ()
        Group {
            if depth == 0 {
                root.background(linkView)
            } else if let element = element, let destination = found ?? registry.destination(for: element) {
                destination.background(linkView)
            } else {
                EmptyView().background(linkView)
            }
        }
        .environment(\.encoreNavigationRegistry, registry)
    }
}

@available(iOS 16.0, *)
@MainActor @preconcurrency public struct NavigationStack<Data, Root>: View where Root: View {
    let root: Root
    let pathCount: () -> Int
    let pathElement: (Int) -> Any?
    let pathPop: (Int) -> Void
    @StateObject private var registry = EncoreNavigationRegistry()

    private init(root: Root, pathCount: @escaping () -> Int, pathElement: @escaping (Int) -> Any?, pathPop: @escaping (Int) -> Void) {
        self.root = root
        self.pathCount = pathCount
        self.pathElement = pathElement
        self.pathPop = pathPop
    }

    @MainActor public init(@ViewBuilder root: () -> Root) where Data == NavigationPath {
        self.init(root: root(), pathCount: { 0 }, pathElement: { _ in nil }, pathPop: { _ in })
    }

    @MainActor public init(path: Binding<NavigationPath>, @ViewBuilder root: () -> Root) where Data == NavigationPath {
        self.init(root: root(),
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
        self.init(root: root(),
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
        let _ = encoreInstallGPSDiag()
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
    nonisolated public func toolbarBackground<S: ShapeStyle>(_ style: S, for bars: ToolbarPlacement...) -> some View { self }
    nonisolated public func toolbarBackground(_ visibility: Visibility, for bars: ToolbarPlacement...) -> some View { self }
    nonisolated public func toolbarColorScheme(_ colorScheme: ColorScheme?, for bars: ToolbarPlacement...) -> some View { self }
    nonisolated public func scrollContentBackground(_ visibility: Visibility) -> some View { self }
    nonisolated public func persistentSystemOverlays(_ visibility: Visibility) -> some View { self }

    nonisolated public func navigationDestination<D: Hashable, C: View>(for data: D.Type,
                                                                         @ViewBuilder destination: @escaping (D) -> C) -> some View {
        modifier(EncoreNavigationDestinationModifier(dataType: data, destination: destination))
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
