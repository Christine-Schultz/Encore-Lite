// The layouts iOS 16 has: stacks as values, AnyLayout, ViewThatFits and Grid.
import SwiftUI

// MARK: - A layout of any kind

@frozen public struct _AnyAnimatableData: VectorArithmetic, @unchecked Sendable {
    var vtable: _AnyAnimatableDataVTable.Type
    var value: Any
    init<V: VectorArithmetic>(_ value: V) { (vtable, self.value) = (EncoreVector<V>.self, value) }
    init() { (vtable, value) = (_AnyAnimatableDataVTable.self, ()) }
    private var isZero: Bool { vtable == _AnyAnimatableDataVTable.self }
    public static var zero: _AnyAnimatableData { _AnyAnimatableData() }
    public static func == (a: Self, b: Self) -> Bool { a.vtable == b.vtable && a.vtable.equal(a.value, b.value) }
    public static func += (a: inout Self, b: Self) { a = combined(a, b, 1) }
    public static func -= (a: inout Self, b: Self) { a = combined(a, b, -1) }
    public static func + (a: Self, b: Self) -> Self { combined(a, b, 1) }
    public static func - (a: Self, b: Self) -> Self { combined(a, b, -1) }
    public mutating func scale(by rhs: Double) { value = vtable.scaled(value, rhs) }
    public var magnitudeSquared: Double { vtable.magnitude(value) }
    private static func combined(_ a: Self, _ b: Self, _ sign: Double) -> Self {
        guard !b.isZero, a.isZero || a.vtable == b.vtable else { return a }
        var result = b
        if sign < 0 { result.scale(by: -1) }
        if !a.isZero { result.value = b.vtable.sum(a.value, result.value) }
        return result
    }
}
@usableFromInline class _AnyAnimatableDataVTable {
    class func equal(_ a: Any, _ b: Any) -> Bool { true }
    class func sum(_ a: Any, _ b: Any) -> Any { a }
    class func scaled(_ a: Any, _ by: Double) -> Any { a }
    class func magnitude(_ a: Any) -> Double { 0 }
}
final class EncoreVector<V: VectorArithmetic>: _AnyAnimatableDataVTable {
    override class func equal(_ a: Any, _ b: Any) -> Bool { a as! V == b as! V }
    override class func sum(_ a: Any, _ b: Any) -> Any { (a as! V) + (b as! V) }
    override class func scaled(_ a: Any, _ by: Double) -> Any { var a = a as! V; a.scale(by: by); return a }
    override class func magnitude(_ a: Any) -> Double { (a as! V).magnitudeSquared }
}

@usableFromInline class AnyLayoutBox: @unchecked Sendable {
    init() {}
    func makeCache(_ subviews: LayoutSubviews) -> Any { fatalError() }
    func updateCache(_ cache: inout Any, _ subviews: LayoutSubviews) { fatalError() }
    func spacing(_ subviews: LayoutSubviews, _ cache: inout Any) -> ViewSpacing { fatalError() }
    func size(_ proposal: ProposedViewSize, _ subviews: LayoutSubviews, _ cache: inout Any) -> CGSize { fatalError() }
    func place(_ bounds: CGRect, _ proposal: ProposedViewSize, _ subviews: LayoutSubviews, _ cache: inout Any) { fatalError() }
    func alignment(_ guide: HorizontalAlignment, _ bounds: CGRect, _ proposal: ProposedViewSize, _ subviews: LayoutSubviews, _ cache: inout Any) -> CGFloat? { fatalError() }
    func alignment(_ guide: VerticalAlignment, _ bounds: CGRect, _ proposal: ProposedViewSize, _ subviews: LayoutSubviews, _ cache: inout Any) -> CGFloat? { fatalError() }
    var data: _AnyAnimatableData { fatalError() }
    func with(_ data: _AnyAnimatableData) -> AnyLayoutBox { fatalError() }
}
final class EncoreLayoutBoxOf<L: Layout>: AnyLayoutBox, @unchecked Sendable {
    var layout: L
    init(_ layout: L) { self.layout = layout }
    // The cache belongs to a layout of one type; when AnyLayout changes to another type, it starts again.
    private func with<R>(_ cache: inout Any, _ subviews: LayoutSubviews, _ body: (inout L.Cache) -> R) -> R {
        var own = cache as? L.Cache ?? layout.makeCache(subviews: subviews)
        defer { cache = own }
        return body(&own)
    }
    override func makeCache(_ subviews: LayoutSubviews) -> Any { layout.makeCache(subviews: subviews) }
    override func updateCache(_ cache: inout Any, _ subviews: LayoutSubviews) { with(&cache, subviews) { layout.updateCache(&$0, subviews: subviews) } }
    override func spacing(_ subviews: LayoutSubviews, _ cache: inout Any) -> ViewSpacing { with(&cache, subviews) { layout.spacing(subviews: subviews, cache: &$0) } }
    override func size(_ proposal: ProposedViewSize, _ subviews: LayoutSubviews, _ cache: inout Any) -> CGSize {
        with(&cache, subviews) { layout.sizeThatFits(proposal: proposal, subviews: subviews, cache: &$0) }
    }
    override func place(_ bounds: CGRect, _ proposal: ProposedViewSize, _ subviews: LayoutSubviews, _ cache: inout Any) {
        with(&cache, subviews) { layout.placeSubviews(in: bounds, proposal: proposal, subviews: subviews, cache: &$0) }
    }
    override func alignment(_ guide: HorizontalAlignment, _ bounds: CGRect, _ proposal: ProposedViewSize, _ subviews: LayoutSubviews, _ cache: inout Any) -> CGFloat? {
        with(&cache, subviews) { layout.explicitAlignment(of: guide, in: bounds, proposal: proposal, subviews: subviews, cache: &$0) }
    }
    override func alignment(_ guide: VerticalAlignment, _ bounds: CGRect, _ proposal: ProposedViewSize, _ subviews: LayoutSubviews, _ cache: inout Any) -> CGFloat? {
        with(&cache, subviews) { layout.explicitAlignment(of: guide, in: bounds, proposal: proposal, subviews: subviews, cache: &$0) }
    }
    override var data: _AnyAnimatableData { _AnyAnimatableData(layout.animatableData) }
    override func with(_ data: _AnyAnimatableData) -> AnyLayoutBox {
        guard let value = data.value as? L.AnimatableData else { return self }
        let copy = EncoreLayoutBoxOf(layout)
        copy.layout.animatableData = value
        return copy
    }
}

@frozen public struct AnyLayout: Layout, @unchecked Sendable {
    var storage: AnyLayoutBox
    public init<L: Layout>(_ layout: L) { storage = EncoreLayoutBoxOf(layout) }
    public struct Cache: @unchecked Sendable { var value: Any }
    public typealias AnimatableData = _AnyAnimatableData
    public func makeCache(subviews: Subviews) -> Cache { Cache(value: storage.makeCache(subviews)) }
    public func updateCache(_ cache: inout Cache, subviews: Subviews) { storage.updateCache(&cache.value, subviews) }
    public func spacing(subviews: Subviews, cache: inout Cache) -> ViewSpacing { storage.spacing(subviews, &cache.value) }
    public func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache) -> CGSize { storage.size(proposal, subviews, &cache.value) }
    public func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache) { storage.place(bounds, proposal, subviews, &cache.value) }
    public func explicitAlignment(of guide: HorizontalAlignment, in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache) -> CGFloat? {
        storage.alignment(guide, bounds, proposal, subviews, &cache.value)
    }
    public func explicitAlignment(of guide: VerticalAlignment, in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache) -> CGFloat? {
        storage.alignment(guide, bounds, proposal, subviews, &cache.value)
    }
    public var animatableData: AnimatableData {
        get { storage.data }
        set { storage = storage.with(newValue) }
    }
}

// MARK: - Stacks

public struct _StackLayoutCache: @unchecked Sendable {
    var gaps: [CGFloat] = []
    var priorities: [Double] = []
    var sized: (ProposedViewSize, [CGSize])?
}
public enum _HStackLayout { public typealias Cache = _StackLayoutCache }
public enum _VStackLayout { public typealias Cache = _StackLayoutCache }

/// A line of views along one axis: the least flexible view gets its share first, within the highest priority first.
struct EncoreStack {
    let axis: Axis
    let spacing: CGFloat?
    let guide: (ViewDimensions) -> CGFloat

    private func along(_ size: CGSize) -> CGFloat { axis == .horizontal ? size.width : size.height }
    private func across(_ size: CGSize) -> CGFloat { axis == .horizontal ? size.height : size.width }
    private func proposal(_ along: CGFloat?, _ across: CGFloat?) -> ProposedViewSize {
        axis == .horizontal ? ProposedViewSize(width: along, height: across) : ProposedViewSize(width: across, height: along)
    }

    func cache(_ subviews: LayoutSubviews) -> _StackLayoutCache {
        var cache = _StackLayoutCache()
        cache.priorities = subviews.map(\.priority)
        cache.gaps = subviews.indices.dropLast().map { spacing ?? subviews[$0].spacing.distance(to: subviews[$0 + 1].spacing, along: axis) }
        return cache
    }
    /// The length proposed to each view.
    private func shares(_ proposed: ProposedViewSize, _ subviews: LayoutSubviews, _ cache: _StackLayoutCache) -> [CGFloat?] {
        let (length, breadth) = axis == .horizontal ? (proposed.width, proposed.height) : (proposed.height, proposed.width)
        guard let length else { return Array(repeating: nil, count: subviews.count) }
        var shares = [CGFloat?](repeating: nil, count: subviews.count)
        var left = max(length - cache.gaps.reduce(0, +), 0)
        let least = subviews.map { along($0.sizeThatFits(proposal(0, breadth))) }
        let most = subviews.count == 1 ? least : subviews.map { along($0.sizeThatFits(proposal(.infinity, breadth))) }
        for priority in Set(cache.priorities).sorted(by: >) {
            let group = subviews.indices.filter { cache.priorities[$0] == priority }.sorted {
                let (a, b) = (most[$0] - least[$0], most[$1] - least[$1])
                return a == b ? $0 < $1 : a < b
            }
            let reserved = subviews.indices.filter { cache.priorities[$0] < priority }.reduce(0) { $0 + least[$1] }
            var available = max(left - reserved, 0)
            for (order, index) in group.enumerated() {
                let share = available / CGFloat(group.count - order)
                shares[index] = share
                let taken = along(subviews[index].sizeThatFits(proposal(share, breadth)))
                available = max(available - taken, 0)
                left = max(left - taken, 0)
            }
        }
        return shares
    }
    private func proposals(_ proposed: ProposedViewSize, _ subviews: LayoutSubviews, _ cache: _StackLayoutCache) -> [ProposedViewSize] {
        let breadth = axis == .horizontal ? proposed.height : proposed.width
        return shares(proposed, subviews, cache).map { proposal($0, breadth) }
    }
    func size(_ proposed: ProposedViewSize, _ subviews: LayoutSubviews, _ cache: _StackLayoutCache) -> CGSize {
        guard !subviews.isEmpty else { return .zero }
        var length = cache.gaps.reduce(0, +), before = -CGFloat.infinity, after = -CGFloat.infinity
        for (subview, proposal) in zip(subviews, proposals(proposed, subviews, cache)) {
            let dimensions = subview.dimensions(in: proposal), size = CGSize(width: dimensions.width, height: dimensions.height), at = guide(dimensions)
            length += along(size)
            before = max(before, at)
            after = max(after, across(size) - at)
        }
        return axis == .horizontal ? CGSize(width: length, height: before + after) : CGSize(width: before + after, height: length)
    }
    func place(_ bounds: CGRect, _ proposed: ProposedViewSize, _ subviews: LayoutSubviews, _ cache: _StackLayoutCache) {
        let proposals = proposals(proposed, subviews, cache)
        let line = subviews.indices.map { guide(subviews[$0].dimensions(in: proposals[$0])) }.max() ?? 0
        var at: CGFloat = 0
        for index in subviews.indices {
            let dimensions = subviews[index].dimensions(in: proposals[index]), cross = line - guide(dimensions)
            let point = axis == .horizontal ? CGPoint(x: bounds.minX + at, y: bounds.minY + cross) : CGPoint(x: bounds.minX + cross, y: bounds.minY + at)
            subviews[index].place(at: point, anchor: .topLeading, proposal: proposals[index])
            at += (axis == .horizontal ? dimensions.width : dimensions.height) + (index < cache.gaps.count ? cache.gaps[index] : 0)
        }
    }
}

@frozen public struct HStackLayout: Layout {
    public var alignment: VerticalAlignment
    public var spacing: CGFloat?
    @inlinable public init(alignment: VerticalAlignment = .center, spacing: CGFloat? = nil) { (self.alignment, self.spacing) = (alignment, spacing) }
    public typealias AnimatableData = EmptyAnimatableData
    public typealias Cache = _StackLayoutCache
    public static var layoutProperties: LayoutProperties { var p = LayoutProperties(); p.stackOrientation = .horizontal; return p }
    private var stack: EncoreStack { EncoreStack(axis: .horizontal, spacing: spacing) { [alignment] in $0[alignment] } }
    public func makeCache(subviews: Subviews) -> Cache { stack.cache(subviews) }
    public func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache) -> CGSize { stack.size(proposal, subviews, cache) }
    public func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache) { stack.place(bounds, proposal, subviews, cache) }
}
@frozen public struct VStackLayout: Layout {
    public var alignment: HorizontalAlignment
    public var spacing: CGFloat?
    @inlinable public init(alignment: HorizontalAlignment = .center, spacing: CGFloat? = nil) { (self.alignment, self.spacing) = (alignment, spacing) }
    public typealias AnimatableData = EmptyAnimatableData
    public typealias Cache = _StackLayoutCache
    public static var layoutProperties: LayoutProperties { var p = LayoutProperties(); p.stackOrientation = .vertical; return p }
    private var stack: EncoreStack { EncoreStack(axis: .vertical, spacing: spacing) { [alignment] in $0[alignment] } }
    public func makeCache(subviews: Subviews) -> Cache { stack.cache(subviews) }
    public func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache) -> CGSize { stack.size(proposal, subviews, cache) }
    public func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache) { stack.place(bounds, proposal, subviews, cache) }
}
@frozen public struct ZStackLayout: Layout {
    public var alignment: Alignment
    @inlinable public init(alignment: Alignment = .center) { self.alignment = alignment }
    public typealias AnimatableData = EmptyAnimatableData
    public typealias Cache = Void
    private func frame(_ proposal: ProposedViewSize, _ subviews: Subviews) -> CGRect {
        subviews.reduce(CGRect.null) {
            let d = $1.dimensions(in: proposal)
            return $0.union(CGRect(x: -d[alignment.horizontal], y: -d[alignment.vertical], width: d.width, height: d.height))
        }
    }
    public func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) -> CGSize { subviews.isEmpty ? .zero : frame(proposal, subviews).size }
    public func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) {
        guard !subviews.isEmpty else { return }
        let frame = frame(proposal, subviews)
        for subview in subviews {
            let d = subview.dimensions(in: proposal)
            subview.place(at: CGPoint(x: bounds.minX - frame.minX - d[alignment.horizontal], y: bounds.minY - frame.minY - d[alignment.vertical]), proposal: proposal)
        }
    }
}

// MARK: - The first view that fits

struct EncoreFittingLayout: Layout {
    let axes: Axis.Set
    private func choice(_ proposal: ProposedViewSize, _ subviews: LayoutSubviews) -> LayoutSubview? {
        subviews.first {
            let size = $0.sizeThatFits(ProposedViewSize(width: axes.contains(.horizontal) ? nil : proposal.width, height: axes.contains(.vertical) ? nil : proposal.height))
            return (!axes.contains(.horizontal) || size.width <= (proposal.width ?? .infinity) + 0.01)
                && (!axes.contains(.vertical) || size.height <= (proposal.height ?? .infinity) + 0.01)
        } ?? subviews.last
    }
    func sizeThatFits(proposal: ProposedViewSize, subviews: LayoutSubviews, cache: inout Void) -> CGSize { choice(proposal, subviews)?.sizeThatFits(proposal) ?? .zero }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: LayoutSubviews, cache: inout Void) {
        let chosen = choice(proposal, subviews)
        // The others exist, far outside of the screen.
        for subview in subviews { subview.place(at: subview == chosen ? bounds.origin : CGPoint(x: -100_000, y: -100_000), proposal: subview == chosen ? proposal : .zero) }
    }
    func spacing(subviews: LayoutSubviews, cache: inout Void) -> ViewSpacing { subviews.first?.spacing ?? .zero }
}
@frozen nonisolated public struct _SizeFittingRoot: _VariadicView_UnaryViewRoot {
    @usableFromInline var axes: Axis.Set
    @inlinable nonisolated init(axes: Axis.Set) { self.axes = axes }
    public func body(children: _VariadicView.Children) -> some View { EncoreLayoutHost(layout: EncoreFittingLayout(axes: axes), children: children) }
}
@frozen nonisolated public struct ViewThatFits<Content: View>: View {
    @usableFromInline var _tree: _VariadicView.Tree<EncoreSwiftUI16::_SizeFittingRoot, Content>
    @inlinable nonisolated public init(in axes: Axis.Set = [.horizontal, .vertical], @ViewBuilder content: () -> Content) {
        _tree = .init(EncoreSwiftUI16::_SizeFittingRoot(axes: axes)) { content() }
    }
    public var body: some View { _tree }
}

// MARK: - Grid

struct EncoreGridRow { let token: AnyObject, alignment: VerticalAlignment? }
struct EncoreGridRowKey: _ViewTraitKey { nonisolated(unsafe) static let defaultValue: EncoreGridRow? = nil }
struct EncoreGridColumnsKey: _ViewTraitKey { static let defaultValue = 1 }
struct EncoreGridAnchorKey: _ViewTraitKey { nonisolated(unsafe) static let defaultValue: UnitPoint? = nil }
struct EncoreGridAlignmentKey: _ViewTraitKey { nonisolated(unsafe) static let defaultValue: HorizontalAlignment? = nil }
struct EncoreGridAxesKey: _ViewTraitKey { static let defaultValue: Axis.Set = [] }

@frozen nonisolated public struct _GridCellSizeModifier: ViewModifier {
    @usableFromInline var count: Int
    @usableFromInline var axis: Axis
    @inlinable nonisolated init(count: Int, axis: Axis) { (self.count, self.axis) = (count, axis) }
    public func body(content: Content) -> some View { content._trait(EncoreGridColumnsKey.self, axis == .horizontal ? count : 1) }
}
@frozen nonisolated public struct _GridAnchorModifier: ViewModifier {
    public var anchor: UnitPoint
    @inlinable nonisolated public init(anchor: UnitPoint) { self.anchor = anchor }
    public func body(content: Content) -> some View { content._trait(EncoreGridAnchorKey.self, anchor) }
}
@frozen nonisolated public struct _GridAlignmentModifier: ViewModifier {
    public var alignment: HorizontalAlignment
    @inlinable nonisolated public init(alignment: HorizontalAlignment) { self.alignment = alignment }
    public func body(content: Content) -> some View { content._trait(EncoreGridAlignmentKey.self, alignment) }
}
@frozen nonisolated public struct _GridUnsizedAxesModifier: ViewModifier {
    public var axes: Axis.Set
    @inlinable nonisolated public init(axes: Axis.Set) { self.axes = axes }
    public func body(content: Content) -> some View { content._trait(EncoreGridAxesKey.self, axes) }
}

final class EncoreGridToken: ObservableObject {}
struct EncoreGridRowRoot: _VariadicView_MultiViewRoot {
    let row: EncoreGridRow
    func body(children: _VariadicView.Children) -> some View {
        // A child put into another list keeps what it is, not what it says about itself: say it again.
        ForEach(children) { child in
            child._trait(EncoreGridRowKey.self, row)
                ._trait(EncoreGridColumnsKey.self, child[EncoreGridColumnsKey.self])
                ._trait(EncoreGridAnchorKey.self, child[EncoreGridAnchorKey.self])
                ._trait(EncoreGridAlignmentKey.self, child[EncoreGridAlignmentKey.self])
                ._trait(EncoreGridAxesKey.self, child[EncoreGridAxesKey.self])
        }
    }
}
struct EncoreGridRowBody<Content: View>: View {
    let alignment: VerticalAlignment?
    let content: Content
    @StateObject private var token: EncoreGridToken
    init(alignment: VerticalAlignment?, content: Content) {
        (self.alignment, self.content) = (alignment, content)
        _token = StateObject(wrappedValue: EncoreGridToken())
    }
    var body: some View { _VariadicView.Tree(EncoreGridRowRoot(row: EncoreGridRow(token: token, alignment: alignment))) { content } }
}
@frozen nonisolated public struct GridRow<Content: View>: View {
    @usableFromInline var alignment: VerticalAlignment?
    @usableFromInline var content: Content
    @inlinable nonisolated public init(alignment: VerticalAlignment? = nil, @ViewBuilder content: () -> Content) { (self.alignment, self.content) = (alignment, content()) }
    public var body: some View { EncoreGridRowBody(alignment: alignment, content: content) }
}

@frozen nonisolated public struct GridLayout: _VariadicView_UnaryViewRoot {
    public var alignment: Alignment
    public var horizontalSpacing: CGFloat?
    public var verticalSpacing: CGFloat?
    @inlinable nonisolated public init(alignment: Alignment = .center, horizontalSpacing: CGFloat? = nil, verticalSpacing: CGFloat? = nil) {
        (self.alignment, self.horizontalSpacing, self.verticalSpacing) = (alignment, horizontalSpacing, verticalSpacing)
    }
    public func body(children: _VariadicView.Children) -> some View { EncoreLayoutHost(layout: self, children: children) }
}
extension GridLayout: Layout {
    public typealias AnimatableData = EmptyAnimatableData
    struct Cell {
        let view: LayoutSubview, column: Int, columns: Int, anchor: UnitPoint?, unsized: Axis.Set
    }
    struct Row {
        var cells: [Cell] = []
        var token: AnyObject?
        var alignment: VerticalAlignment?
    }
    public struct Cache: @unchecked Sendable {
        var rows: [Row] = []
        var columns = 0
        var guides: [Int: HorizontalAlignment] = [:]
    }
    nonisolated public func makeCache(subviews: Subviews) -> Cache {
        var cache = Cache()
        for subview in subviews {
            let row = subview._trait(key: EncoreGridRowKey.self)
            if row == nil || cache.rows.last?.token !== row?.token { cache.rows.append(Row(cells: [], token: row?.token, alignment: row?.alignment)) }
            let column = cache.rows[cache.rows.count - 1].cells.reduce(0) { $0 + $1.columns }
            let columns = row == nil ? 0 : max(subview._trait(key: EncoreGridColumnsKey.self), 1)      // 0: a view outside a row has all of them
            cache.rows[cache.rows.count - 1].cells.append(Cell(view: subview, column: column, columns: columns, anchor: subview._trait(key: EncoreGridAnchorKey.self),
                                                               unsized: subview._trait(key: EncoreGridAxesKey.self)))
            cache.columns = max(cache.columns, column + max(columns, 1))
            if let guide = subview._trait(key: EncoreGridAlignmentKey.self), cache.guides[column] == nil { cache.guides[column] = guide }
        }
        return cache
    }
    nonisolated public func updateCache(_ cache: inout Cache, subviews: Subviews) { cache = makeCache(subviews: subviews) }

    /// Lengths for columns or rows out of what is there: the least flexible one takes its share first.
    private func share(_ total: CGFloat, _ least: [CGFloat], _ most: [CGFloat], _ taken: (Int, CGFloat) -> CGFloat) -> [CGFloat] {
        var result = least, left = total
        let order = least.indices.sorted { (most[$0] - least[$0], $0) < (most[$1] - least[$1], $1) }
        for (n, i) in order.enumerated() {
            result[i] = max(taken(i, max(left, 0) / CGFloat(order.count - n)), 0)
            left -= result[i]
        }
        return result
    }
    private struct Frame { var widths: [CGFloat], heights: [CGFloat] }
    private var gapX: CGFloat { horizontalSpacing ?? 8 }
    private var gapY: CGFloat { verticalSpacing ?? 8 }
    private func width(_ cell: Cell, _ frame: [CGFloat]) -> CGFloat {
        let range = cell.columns == 0 ? 0..<frame.count : cell.column..<min(cell.column + cell.columns, frame.count)
        return range.reduce(0) { $0 + frame[$1] } + gapX * CGFloat(max(range.count - 1, 0))
    }
    private func frame(_ proposal: ProposedViewSize, _ cache: Cache) -> Frame {
        let cells = cache.rows.flatMap(\.cells)
        func widest(_ column: Int, _ length: CGFloat?) -> CGFloat {
            cells.filter { $0.columns == 1 && $0.column == column && !$0.unsized.contains(.horizontal) }
                .map { $0.view.sizeThatFits(ProposedViewSize(width: length, height: nil)).width }.max() ?? 0
        }
        let columns = 0..<cache.columns
        var widths = columns.map { widest($0, nil) }
        if let width = proposal.width {
            let total = max(width - gapX * CGFloat(max(cache.columns - 1, 0)), 0)
            widths = share(total, columns.map { widest($0, 0) }, columns.map { widest($0, .infinity) }, widest)
        }
        // A cell across several columns that needs more: they grow together, as long as there is room.
        for cell in cells where cell.columns != 1 && !cell.unsized.contains(.horizontal) && !widths.isEmpty {
            let has = self.width(cell, widths), needs = cell.view.sizeThatFits(ProposedViewSize(width: proposal.width.map { max(has, $0) }, height: nil)).width
            let span = cell.columns == 0 ? 0..<widths.count : cell.column..<min(cell.column + cell.columns, widths.count)
            let room = proposal.width.map { $0 - widths.reduce(0, +) - gapX * CGFloat(widths.count - 1) } ?? .infinity
            if needs > has, !span.isEmpty { for column in span { widths[column] += min(needs - has, max(room, 0)) / CGFloat(span.count) } }
        }
        func tallest(_ row: Int, _ length: CGFloat?) -> CGFloat {
            let cells = cache.rows[row].cells.filter { !$0.unsized.contains(.vertical) }
            guard let guide = cache.rows[row].alignment ?? Optional(alignment.vertical), guide == .firstTextBaseline || guide == .lastTextBaseline else {
                return cells.map { $0.view.sizeThatFits(ProposedViewSize(width: self.width($0, widths), height: length)).height }.max() ?? 0
            }
            var above: CGFloat = 0, below: CGFloat = 0
            for cell in cells {
                let d = cell.view.dimensions(in: ProposedViewSize(width: self.width(cell, widths), height: length))
                above = max(above, d[guide])
                below = max(below, d.height - d[guide])
            }
            return above + below
        }
        let rows = cache.rows.indices
        var heights = rows.map { tallest($0, nil) }
        if let height = proposal.height {
            let total = max(height - gapY * CGFloat(max(cache.rows.count - 1, 0)), 0)
            heights = share(total, rows.map { tallest($0, 0) }, rows.map { tallest($0, .infinity) }, tallest)
        }
        return Frame(widths: widths, heights: heights)
    }
    nonisolated public func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache) -> CGSize {
        guard !cache.rows.isEmpty else { return .zero }
        let frame = frame(proposal, cache)
        return CGSize(width: frame.widths.reduce(0, +) + gapX * CGFloat(max(frame.widths.count - 1, 0)),
                      height: frame.heights.reduce(0, +) + gapY * CGFloat(max(frame.heights.count - 1, 0)))
    }
    nonisolated public func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache) {
        let frame = frame(ProposedViewSize(width: proposal.width == nil ? nil : bounds.width, height: proposal.height == nil ? nil : bounds.height), cache)
        var y = bounds.minY
        for (index, row) in cache.rows.enumerated() {
            let height = frame.heights[index], vertical = row.alignment ?? alignment.vertical
            let line = row.cells.map { $0.view.dimensions(in: ProposedViewSize(width: width($0, frame.widths), height: height))[vertical] }.max() ?? 0
            for cell in row.cells {
                let x = bounds.minX + frame.widths.prefix(cell.column).reduce(0, +) + gapX * CGFloat(cell.column)
                let proposed = ProposedViewSize(width: width(cell, frame.widths), height: height)
                let d = cell.view.dimensions(in: proposed), wide = proposed.width ?? 0
                if let anchor = cell.anchor {
                    cell.view.place(at: CGPoint(x: x + wide * anchor.x, y: y + height * anchor.y), anchor: anchor, proposal: proposed)
                    continue
                }
                let horizontal = cache.guides[cell.column] ?? alignment.horizontal
                let across: CGFloat = horizontal == .leading ? 0 : horizontal == .trailing ? wide - d.width : horizontal == .center ? (wide - d.width) / 2 : max(0, wide / 2 - d[horizontal])
                let down: CGFloat = vertical == .top ? 0 : vertical == .bottom ? height - d.height : vertical == .center ? (height - d.height) / 2 : line - d[vertical]
                cell.view.place(at: CGPoint(x: x + across, y: y + down), proposal: proposed)
            }
            y += height + gapY
        }
    }
}

@frozen nonisolated public struct Grid<Content: View>: View {
    @usableFromInline var _tree: _VariadicView.Tree<EncoreSwiftUI16::GridLayout, Content>
    @inlinable nonisolated public init(alignment: Alignment = .center, horizontalSpacing: CGFloat? = nil, verticalSpacing: CGFloat? = nil, @ViewBuilder content: () -> Content) {
        _tree = .init(EncoreSwiftUI16::GridLayout(alignment: alignment, horizontalSpacing: horizontalSpacing, verticalSpacing: verticalSpacing), content: content)
    }
    public var body: some View { _tree }
}
