// iOS 16's Layout for iOS 15, on the system's own layout engine (LayoutEngine.c says how). Module SwiftUI (module-abi-name).
import EncoreSwiftUI15
import SwiftUI

// MARK: - The protocol and its values

@preconcurrency public protocol Layout: Sendable, Animatable {
    static var layoutProperties: LayoutProperties { get }
    associatedtype Cache = Void
    typealias Subviews = EncoreSwiftUI16::LayoutSubviews
    func makeCache(subviews: Subviews) -> Cache
    func updateCache(_ cache: inout Cache, subviews: Subviews)
    func spacing(subviews: Subviews, cache: inout Cache) -> ViewSpacing
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache) -> CGSize
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache)
    func explicitAlignment(of guide: HorizontalAlignment, in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache) -> CGFloat?
    func explicitAlignment(of guide: VerticalAlignment, in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache) -> CGFloat?
    static func _makeLayoutView(root: _GraphValue<Self>, inputs: _ViewInputs, body: (_Graph, _ViewInputs) -> _ViewListOutputs) -> _ViewOutputs
}

public struct LayoutProperties: Sendable {
    public init() {}
    public var stackOrientation: Axis?
}

@frozen public struct ProposedViewSize: Equatable, Sendable {
    public var width: CGFloat?
    public var height: CGFloat?
    public static let zero = ProposedViewSize(width: 0, height: 0)
    public static let unspecified = ProposedViewSize(width: nil, height: nil)
    public static let infinity = ProposedViewSize(width: .infinity, height: .infinity)
    @inlinable public init(width: CGFloat?, height: CGFloat?) { (self.width, self.height) = (width, height) }
    @inlinable public init(_ size: CGSize) { self.init(width: size.width, height: size.height) }
    @inlinable public func replacingUnspecifiedDimensions(by size: CGSize = CGSize(width: 10, height: 10)) -> CGSize {
        CGSize(width: width ?? size.width, height: height ?? size.height)
    }
    public static func == (a: ProposedViewSize, b: ProposedViewSize) -> Bool { a.width == b.width && a.height == b.height }
}

extension Layout {
    public static var layoutProperties: LayoutProperties { LayoutProperties() }
    public func updateCache(_ cache: inout Cache, subviews: Subviews) { cache = makeCache(subviews: subviews) }
    public func explicitAlignment(of guide: HorizontalAlignment, in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache) -> CGFloat? { nil }
    public func explicitAlignment(of guide: VerticalAlignment, in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache) -> CGFloat? { nil }
    public func spacing(subviews: Subviews, cache: inout Cache) -> ViewSpacing {
        subviews.reduce(into: ViewSpacing(minima: [:])) { $0.formUnion($1.spacing) }
    }
    // Not reached: _LayoutRoot makes its view from a body.
    public static func _makeLayoutView(root: _GraphValue<Self>, inputs: _ViewInputs, body: (_Graph, _ViewInputs) -> _ViewListOutputs) -> _ViewOutputs { fatalError() }
}
extension Layout where Cache == Void {
    public func makeCache(subviews: Subviews) -> Cache { () }
}

public protocol LayoutValueKey {
    associatedtype Value
    static var defaultValue: Value { get }
}
public struct _LayoutTrait<K: LayoutValueKey>: _ViewTraitKey {
    public static var defaultValue: K.Value { K.defaultValue }
}
extension View {
    @inlinable nonisolated public func layoutValue<K: LayoutValueKey>(key: K.Type, value: K.Value) -> some View { _trait(_LayoutTrait<K>.self, value) }
}

// MARK: - Spacing: SwiftUI's own values, a distance for each kind of neighbour and edge

struct EncoreSpacingCategory: Hashable { let id: ObjectIdentifier }
struct EncoreSpacingKey: Hashable {
    var category: EncoreSpacingCategory?
    var edge: Edge
}

public struct ViewSpacing: @unchecked Sendable {
    var minima: [EncoreSpacingKey: CGFloat]
    init(minima: [EncoreSpacingKey: CGFloat]) { self.minima = minima }
    public init() { minima = [:] }
    public static let zero = ViewSpacing(minima: Dictionary(uniqueKeysWithValues: Edge.allCases.map { (EncoreSpacingKey(category: nil, edge: $0), 0) }))

    public mutating func formUnion(_ other: ViewSpacing, edges: Edge.Set = .all) {
        for (key, value) in other.minima where edges.contains(Edge.Set(key.edge)) { minima[key] = max(minima[key] ?? -.infinity, value) }
    }
    public func union(_ other: ViewSpacing, edges: Edge.Set = .all) -> ViewSpacing {
        var result = self
        result.formUnion(other, edges: edges)
        return result
    }
    public func distance(to next: ViewSpacing, along axis: Axis) -> CGFloat {
        let (from, to): (Edge, Edge) = axis == .horizontal ? (.trailing, .leading) : (.bottom, .top)
        var found: CGFloat?
        for (key, value) in minima where key.edge == from {
            guard let other = next.minima[EncoreSpacingKey(category: key.category, edge: to)] else { continue }
            found = max(found ?? 0, value + other)
        }
        return found ?? 8
    }
}

// MARK: - The children, as the engine holds them

@_silgen_name("encore15_child_size") private func childSize(_ child: UnsafeMutableRawPointer, _ width: Double, _ height: Double, _ out: UnsafeMutablePointer<Double>)
@_silgen_name("encore15_child_priority") private func childPriority(_ child: UnsafeMutableRawPointer) -> Double
@_silgen_name("encore15_child_spacing") private func childSpacing(_ child: UnsafeMutableRawPointer) -> UnsafeRawPointer
@_silgen_name("encore15_child_delegate") private func childDelegate(_ rule: UInt32, _ attribute: UInt32, _ type: UnsafeRawPointer) -> UnsafeMutableRawPointer?
@_silgen_name("encore15_engine") private func engineOf(_ object: UnsafeMutableRawPointer) -> UnsafeMutableRawPointer
@_silgen_name("encore15_redirect") private func redirect(_ type: UnsafeMutableRawPointer)

private let layoutComputerType = unsafeBitCast(_typeByName("7SwiftUI14LayoutComputerV")!, to: UnsafeRawPointer.self)
private let engineReady: Bool = {
    guard let type = _typeByName("7SwiftUI14LayoutComputerV14EngineDelegateCy_AA01_cE0VyAA07_CircleC0VGG") else { return false }
    redirect(unsafeBitCast(type, to: UnsafeMutableRawPointer.self))
    return true
}()

// SwiftUI.ViewDimensions and SwiftUI.ViewGeometry of iOS 15, field for field. The delegate is retained like any object.
struct EncoreDimensions {
    var seed: Int
    var delegate: AnyObject
    var width, height, proposedWidth, proposedHeight: Double
}
struct EncoreGeometry {
    var x, y: Double
    var dimensions: EncoreDimensions
}

struct EncorePlacement {
    var position: CGPoint
    var anchor: UnitPoint
    var proposal: ProposedViewSize
}

/// The children of one container during one state of its engine.
final class EncoreProxies: @unchecked Sendable {
    let rule: UInt32
    let attributes: [UInt32]
    let views: [_VariadicView_Children.Element]
    let direction: LayoutDirection
    var placements: [EncorePlacement?] = []

    init(rule: UInt32, attributes: [UInt32], views: [_VariadicView_Children.Element], direction: LayoutDirection) {
        (self.rule, self.attributes, self.views, self.direction) = (rule, attributes, views, direction)
    }
    func delegate(_ index: Int) -> UnsafeMutableRawPointer? {
        guard index < attributes.count else { return nil }
        return childDelegate(rule, attributes[index], layoutComputerType)
    }
    func size(_ index: Int, _ proposal: ProposedViewSize) -> CGSize {
        guard let child = delegate(index) else { return proposal.replacingUnspecifiedDimensions() }
        var out = (0.0, 0.0)
        withUnsafeMutablePointer(to: &out) {
            $0.withMemoryRebound(to: Double.self, capacity: 2) { childSize(child, proposal.width.map(Double.init) ?? .nan, proposal.height.map(Double.init) ?? .nan, $0) }
        }
        return CGSize(width: out.0, height: out.1)
    }
    func dimensions(_ index: Int, _ proposal: ProposedViewSize) -> EncoreDimensions {
        let size = size(index, proposal)
        let object: AnyObject = delegate(index).map { Unmanaged<AnyObject>.fromOpaque($0).takeUnretainedValue() } ?? encoreNoLayout
        return EncoreDimensions(seed: 0, delegate: object, width: size.width, height: size.height,
                                proposedWidth: proposal.width.map(Double.init) ?? .nan, proposedHeight: proposal.height.map(Double.init) ?? .nan)
    }
}

@_silgen_name("swift_allocObject") private func allocateObject(_ type: UnsafeRawPointer, _ size: Int, _ alignment: Int) -> UnsafeMutableRawPointer
// The delegate of a view without a layout of its own.
nonisolated(unsafe) private let encoreNoLayout: AnyObject = {
    let type: Any.Type = _typeByName("7SwiftUI14LayoutComputerV15DefaultDelegateC")!
    return Unmanaged<AnyObject>.fromOpaque(allocateObject(unsafeBitCast(type, to: UnsafeRawPointer.self), 16, 15)).takeRetainedValue()
}()

public struct LayoutSubviews: Equatable, RandomAccessCollection, @unchecked Sendable {
    let proxies: EncoreProxies
    var indices_: [Int]
    public var layoutDirection: LayoutDirection
    init(proxies: EncoreProxies, indices: [Int], layoutDirection: LayoutDirection) {
        (self.proxies, indices_, self.layoutDirection) = (proxies, indices, layoutDirection)
    }
    public var startIndex: Int { 0 }
    public var endIndex: Int { indices_.count }
    public subscript(index: Int) -> LayoutSubview { LayoutSubview(proxies: proxies, index: indices_[index]) }
    public subscript(bounds: Range<Int>) -> LayoutSubviews {
        LayoutSubviews(proxies: proxies, indices: Array(indices_[bounds]), layoutDirection: layoutDirection)
    }
    public subscript<S: Sequence>(indices: S) -> LayoutSubviews where S.Element == Int {
        LayoutSubviews(proxies: proxies, indices: indices.map { indices_[$0] }, layoutDirection: layoutDirection)
    }
    public static func == (a: LayoutSubviews, b: LayoutSubviews) -> Bool {
        a.proxies === b.proxies && a.indices_ == b.indices_ && a.layoutDirection == b.layoutDirection
    }
}

public struct LayoutSubview: Equatable, @unchecked Sendable {
    let proxies: EncoreProxies
    let index: Int
    init(proxies: EncoreProxies, index: Int) { (self.proxies, self.index) = (proxies, index) }

    public func _trait<K: _ViewTraitKey>(key: K.Type) -> K.Value { index < proxies.views.count ? proxies.views[index][key] : K.defaultValue }
    public subscript<K: LayoutValueKey>(key: K.Type) -> K.Value { _trait(key: _LayoutTrait<K>.self) }
    public var priority: Double { proxies.delegate(index).map(childPriority) ?? 0 }
    public func sizeThatFits(_ proposal: ProposedViewSize) -> CGSize { proxies.size(index, proposal) }
    public func dimensions(in proposal: ProposedViewSize) -> ViewDimensions { unsafeBitCast(proxies.dimensions(index, proposal), to: ViewDimensions.self) }
    public var spacing: ViewSpacing {
        guard let child = proxies.delegate(index) else { return .zero }
        return ViewSpacing(minima: unsafeBitCast(childSpacing(child), to: [EncoreSpacingKey: CGFloat].self))
    }
    public func place(at position: CGPoint, anchor: UnitPoint = .topLeading, proposal: ProposedViewSize) {
        if index < proxies.placements.count { proxies.placements[index] = EncorePlacement(position: position, anchor: anchor, proposal: proposal) }
    }
    public static func == (a: LayoutSubview, b: LayoutSubview) -> Bool { a.proxies === b.proxies && a.index == b.index }
}

// MARK: - From the engine to a layout

class EncoreLayoutRunner {
    func size(_ proposal: ProposedViewSize) -> CGSize { fatalError() }
    func place(_ bounds: CGRect, _ proposal: ProposedViewSize) { fatalError() }
    func alignment(_ key: UInt, _ bounds: CGRect, _ proposal: ProposedViewSize) -> CGFloat? { fatalError() }
    func spacing() -> ViewSpacing { fatalError() }
    // What was asked last: a container's parent asks for a few sizes, several times each.
    var sizes: [(ProposedViewSize, CGSize)] = []
    var placed: [(EncoreSizeKey, [EncoreGeometry])] = []
    var proxies: EncoreProxies!
}
struct EncoreSizeKey: Equatable { let width, height: Double, proposal: ProposedViewSize }

final class EncoreTypedRunner<L: Layout>: EncoreLayoutRunner {
    let layout: L
    let subviews: LayoutSubviews
    var cache: L.Cache

    init(_ layout: L, _ proxies: EncoreProxies, previous: EncoreLayoutRunner?) {
        self.layout = layout
        subviews = LayoutSubviews(proxies: proxies, indices: Array(0..<proxies.attributes.count), layoutDirection: proxies.direction)
        if let previous = previous as? EncoreTypedRunner<L> {
            var kept = previous.cache
            layout.updateCache(&kept, subviews: subviews)
            cache = kept
        } else {
            cache = layout.makeCache(subviews: subviews)
        }
        super.init()
        self.proxies = proxies
    }
    override func size(_ proposal: ProposedViewSize) -> CGSize { layout.sizeThatFits(proposal: proposal, subviews: subviews, cache: &cache) }
    override func place(_ bounds: CGRect, _ proposal: ProposedViewSize) { layout.placeSubviews(in: bounds, proposal: proposal, subviews: subviews, cache: &cache) }
    override func spacing() -> ViewSpacing { layout.spacing(subviews: subviews, cache: &cache) }
    override func alignment(_ key: UInt, _ bounds: CGRect, _ proposal: ProposedViewSize) -> CGFloat? {
        // A guide is one word; its lowest bit says for which direction it is.
        key & 1 == 0 ? layout.explicitAlignment(of: unsafeBitCast(key, to: HorizontalAlignment.self), in: bounds, proposal: proposal, subviews: subviews, cache: &cache)
                     : layout.explicitAlignment(of: unsafeBitCast(key, to: VerticalAlignment.self), in: bounds, proposal: proposal, subviews: subviews, cache: &cache)
    }
}

/// One container on the screen. Its number is what the engine's layout holds.
final class EncoreLayoutBox {
    let number: Int
    var revision = 0
    var make: ((EncoreProxies, EncoreLayoutRunner?) -> EncoreLayoutRunner)?
    var views: [_VariadicView_Children.Element] = []
    var direction = LayoutDirection.leftToRight
    var runners: [UnsafeMutableRawPointer: EncoreLayoutRunner] = [:]

    init() { number = EncoreLayoutBox.all.add() ; EncoreLayoutBox.all.set(number, self) }
    deinit { EncoreLayoutBox.all.set(number, nil) }

    func radius<L: Layout>(for layout: L, _ children: [_VariadicView_Children.Element], _ direction: LayoutDirection) -> CGFloat {
        encoreLayoutLock.lock()
        defer { encoreLayoutLock.unlock() }
        views = children
        self.direction = direction
        make = { EncoreTypedRunner(layout, $0, previous: $1) }
        revision = (revision + 1) & 0xfffff
        return CGFloat(Double(number) * 1048576 + Double(revision))
    }

    final class Table: @unchecked Sendable {
        private var boxes: [Int: Weak] = [:], last = 0
        private let lock = NSLock()
        struct Weak { weak var box: EncoreLayoutBox? }
        func add() -> Int { lock.lock(); defer { lock.unlock() }; last += 1; return last }
        func set(_ number: Int, _ box: EncoreLayoutBox?) { lock.lock(); boxes[number] = box.map(Weak.init(box:)); lock.unlock() }
        func get(_ number: Int) -> EncoreLayoutBox? { lock.lock(); defer { lock.unlock() }; return boxes[number]?.box }
    }
    static let all = Table()
}
private let encoreLayoutLock = NSRecursiveLock()

// _LayoutEngine<_CircleLayout> of iOS 15: the number, two attributes (the rule, the environment), the children (the rule again, a
// list of attributes) and the sizes it remembers. Those are never used, so the first one marks an engine we have seen: the
// engine is written anew whenever the container or one of its children changes.
private let seenOffset = 32, seenTag = 80, seen: UInt64 = 0x456e_636f_7265_3135

private func runner(_ object: UnsafeMutableRawPointer) -> EncoreLayoutRunner? {
    let engine = engineOf(object)
    let number = Int(engine.load(as: Double.self)) >> 20
    guard let box = EncoreLayoutBox.all.get(number) else { return nil }
    let fresh = engine.load(fromByteOffset: seenOffset, as: UInt64.self) != seen || engine.load(fromByteOffset: seenTag, as: UInt8.self) != 0
    if !fresh, let runner = box.runners[object] { return runner }
    guard let make = box.make else { return nil }
    let attributes = engine.load(fromByteOffset: 24, as: [UInt32].self)
    let proxies = EncoreProxies(rule: engine.load(fromByteOffset: 16, as: UInt32.self), attributes: attributes, views: box.views, direction: box.direction)
    let runner = make(proxies, box.runners[object])
    box.runners[object] = runner
    if box.runners.count > 4 { box.runners = [object: runner] }
    engine.storeBytes(of: seen, toByteOffset: seenOffset, as: UInt64.self)
    engine.storeBytes(of: 0, toByteOffset: seenTag, as: UInt8.self)
    return runner
}

private func proposal(_ width: Double, _ height: Double) -> ProposedViewSize {
    ProposedViewSize(width: width.isNaN ? nil : CGFloat(width), height: height.isNaN ? nil : CGFloat(height))
}

private func size(_ runner: EncoreLayoutRunner, _ proposal: ProposedViewSize) -> CGSize {
    if let known = runner.sizes.first(where: { $0.0 == proposal }) { return known.1 }
    let size = runner.size(proposal)
    if runner.sizes.count >= 8 { runner.sizes.removeFirst() }
    runner.sizes.append((proposal, size))
    return size
}

@_silgen_name("encore15_our_size") public func encoreOurSize(_ object: UnsafeMutableRawPointer, _ width: Double, _ height: Double, _ out: UnsafeMutablePointer<Double>) {
    encoreLayoutLock.lock()
    defer { encoreLayoutLock.unlock() }
    let asked = proposal(width, height)
    let result = runner(object).map { size($0, asked) } ?? asked.replacingUnspecifiedDimensions()
    (out[0], out[1]) = (Double(result.width), Double(result.height))
}

@_silgen_name("encore15_our_geometries") public func encoreOurGeometries(_ object: UnsafeMutableRawPointer, _ size: UnsafePointer<Double>, _ x: Double, _ y: Double) -> [EncoreGeometryStorage] {
    encoreLayoutLock.lock()
    defer { encoreLayoutLock.unlock() }
    guard let runner = runner(object) else { return [] }
    let key = EncoreSizeKey(width: size[0], height: size[1], proposal: proposal(size[2], size[3]))
    var result: [EncoreGeometry]
    if let known = runner.placed.first(where: { $0.0 == key }) {
        result = known.1
    } else {
        let proxies = runner.proxies!, bounds = CGRect(x: 0, y: 0, width: key.width, height: key.height)
        proxies.placements = Array(repeating: nil, count: proxies.attributes.count)
        runner.place(bounds, key.proposal)
        result = proxies.placements.enumerated().map { index, placement in
            let placement = placement ?? EncorePlacement(position: CGPoint(x: bounds.midX, y: bounds.midY), anchor: .center, proposal: .unspecified)
            let dimensions = proxies.dimensions(index, placement.proposal)
            var x = placement.position.x - placement.anchor.x * dimensions.width
            if proxies.direction == .rightToLeft { x = key.width - x - dimensions.width }
            return EncoreGeometry(x: x, y: placement.position.y - placement.anchor.y * dimensions.height, dimensions: dimensions)
        }
        if runner.placed.count >= 3 { runner.placed.removeFirst() }
        runner.placed.append((key, result))
    }
    if x != 0 || y != 0 { for i in result.indices { result[i].x += x; result[i].y += y } }
    return result.map(EncoreGeometryStorage.init(value:))
}
public struct EncoreGeometryStorage { let value: EncoreGeometry }

@_silgen_name("encore15_our_alignment") public func encoreOurAlignment(_ object: UnsafeMutableRawPointer, _ key: UInt, _ size: UnsafePointer<Double>, _ out: UnsafeMutablePointer<Double>) -> Bool {
    encoreLayoutLock.lock()
    defer { encoreLayoutLock.unlock() }
    guard let runner = runner(object), let value = runner.alignment(key, CGRect(x: 0, y: 0, width: size[0], height: size[1]), proposal(size[2], size[3])) else { return false }
    out.pointee = Double(value)
    return true
}
@_silgen_name("encore15_our_spacing") public func encoreOurSpacing(_ object: UnsafeMutableRawPointer) -> [Int: Int] {
    encoreLayoutLock.lock()
    defer { encoreLayoutLock.unlock() }
    // One reference to a dictionary, as SwiftUI.Spacing is; a type of ours would be returned through memory.
    return unsafeBitCast((runner(object)?.spacing() ?? .zero).minima, to: [Int: Int].self)
}

@_silgen_name("encore15_our_priority") public func encoreOurPriority(_ object: UnsafeMutableRawPointer) -> Double {
    encoreLayoutLock.lock()
    defer { encoreLayoutLock.unlock() }
    guard let proxies = runner(object)?.proxies, proxies.attributes.count == 1, let child = proxies.delegate(0) else { return 0 }
    return childPriority(child)
}

// MARK: - From a layout to a view

final class EncoreLayoutKeeper: ObservableObject { let box = EncoreLayoutBox() }

/// A child under a name that no other has: views out of two rows of a grid can have the same identity.
struct EncoreLayoutChild: Identifiable {
    struct ID: Hashable { let child: AnyHashable, row: ObjectIdentifier?, copy: Int }
    let id: ID
    let view: _VariadicView_Children.Element

    static func all(_ children: _VariadicView_Children) -> [EncoreLayoutChild] {
        var seen: [ID: Int] = [:]
        return children.map {
            let first = ID(child: AnyHashable($0.id), row: $0[EncoreGridRowKey.self].map { ObjectIdentifier($0.token) }, copy: 0)
            let copy = seen[first, default: 0]
            seen[first] = copy + 1
            return EncoreLayoutChild(id: ID(child: first.child, row: first.row, copy: copy), view: $0)
        }
    }
}

struct EncoreLayoutHost<L: Layout>: View, @preconcurrency Animatable {
    var layout: L
    let children: _VariadicView_Children
    @StateObject private var keeper: EncoreLayoutKeeper
    private var direction = Environment(\.layoutDirection)

    init(layout: L, children: _VariadicView_Children) {
        self.layout = layout
        self.children = children
        _keeper = StateObject(wrappedValue: EncoreLayoutKeeper())
    }
    var animatableData: L.AnimatableData {
        get { layout.animatableData }
        set { layout.animatableData = newValue }
    }
    @ViewBuilder var body: some View {
        if engineReady {
            let views = EncoreLayoutChild.all(children)
            _VariadicView.Tree(_CircleLayout(radius: keeper.box.radius(for: layout, views.map(\.view), direction.wrappedValue))) { ForEach(views) { $0.view } }
        } else {
            VStack { children }
        }
    }
}

@frozen nonisolated public struct _LayoutRoot<L: Layout>: _VariadicView_UnaryViewRoot {
    @usableFromInline var layout: L
    @inlinable nonisolated public init(_ layout: L) { self.layout = layout }
    public func body(children: _VariadicView.Children) -> some View { EncoreLayoutHost(layout: layout, children: children) }
}
extension Layout {
    @_disfavoredOverload public func callAsFunction<V: View>(@ViewBuilder _ content: () -> V) -> some View {
        _VariadicView.Tree(EncoreSwiftUI16::_LayoutRoot(self)) { content() }
    }
}
