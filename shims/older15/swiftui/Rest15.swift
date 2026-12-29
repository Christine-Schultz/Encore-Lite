// The rest of what apps use of iOS 16's SwiftUI, for iOS 15.
import SwiftUI

// MARK: - Styles

@frozen public struct _ImplicitShapeStyle: ShapeStyle {
    public init() {}
    public func _apply(to shape: inout _ShapeStyle_Shape) { ForegroundStyle()._apply(to: &shape) }
    public static func _apply(to type: inout _ShapeStyle_ShapeType) { ForegroundStyle._apply(to: &type) }
}
private struct BackgroundStyleKey: EnvironmentKey { static var defaultValue: AnyShapeStyle? { nil } }
extension EnvironmentValues {
    public var backgroundStyle: AnyShapeStyle? { get { self[BackgroundStyleKey.self] } set { self[BackgroundStyleKey.self] = newValue } }
}
extension View {
    nonisolated public func backgroundStyle<S: ShapeStyle>(_ style: S) -> some View { modifier(EncoreSwiftUI16::_EnvironmentBackgroundStyleModifier(style: style)) }
}
extension Path {
    public init(roundedRect rect: CGRect, cornerRadii: EncoreSwiftUI16::RectangleCornerRadii, style: RoundedCornerStyle = .continuous) { self = uneven(rect, cornerRadii, style) }
    public mutating func addRoundedRect(in rect: CGRect, cornerRadii: EncoreSwiftUI16::RectangleCornerRadii, style: RoundedCornerStyle = .continuous, transform: CGAffineTransform = .identity) {
        addPath(uneven(rect, cornerRadii, style), transform: transform)
    }
}

// MARK: - Grids, preferences, taps

extension View {
    nonisolated public func gridCellColumns(_ count: Int) -> some View { modifier(EncoreSwiftUI16::_GridCellSizeModifier(count: count, axis: .horizontal)) }
    nonisolated public func gridCellAnchor(_ anchor: UnitPoint) -> some View { modifier(EncoreSwiftUI16::_GridAnchorModifier(anchor: anchor)) }
    nonisolated public func gridCellUnsizedAxes(_ axes: Axis.Set) -> some View { modifier(EncoreSwiftUI16::_GridUnsizedAxesModifier(axes: axes)) }
    nonisolated public func gridColumnAlignment(_ guide: HorizontalAlignment) -> some View { modifier(EncoreSwiftUI16::_GridAlignmentModifier(alignment: guide)) }

    // Apps know what this returns: Apple's is inlinable.
    @_silgen_name("encore15_background_preference")
    nonisolated public func encoreBackgroundPreference<K: PreferenceKey, V: View>(_ key: K.Type, alignment: Alignment, @ViewBuilder _ transform: @escaping (K.Value) -> V) -> ModifiedContent<Self, EncoreSwiftUI16::_BackgroundPreferenceModifier<K, V>> {
        modifier(EncoreSwiftUI16::_BackgroundPreferenceModifier<K, V>(alignment: alignment, transform: transform))
    }
    nonisolated public func onTapGesture(count: Int = 1, coordinateSpace: CoordinateSpace, perform action: @escaping (CGPoint) -> Void) -> some View { modifier(EncorePlacedTap(count: count, space: coordinateSpace, action: action)) }
}
// A tap says where it was from iOS 16 on. A drag that never moves knows it, next to the tap.
private struct EncorePlacedTap: ViewModifier {
    init(count: Int, space: CoordinateSpace, action: @escaping (CGPoint) -> Void) { (self.count, self.space, self.action) = (count, space, action) }
    final class Place { var at = CGPoint.zero }
    let count: Int, space: CoordinateSpace, action: (CGPoint) -> Void
    private var kept = State(initialValue: Place())
    private var place: Place { kept.wrappedValue }
    func body(content: Content) -> some View {
        content.onTapGesture(count: count) { action(place.at) }
            .simultaneousGesture(DragGesture(minimumDistance: 0, coordinateSpace: space).onChanged { place.at = $0.startLocation })
    }
}

// MARK: - Windows, dates, menus

@MainActor @preconcurrency public struct OpenWindowAction {
    // One window: nothing opens.
    public func callAsFunction(id: String) {}
    public func callAsFunction<D: Decodable & Encodable & Hashable>(value: D) {}
    public func callAsFunction<D: Decodable & Encodable & Hashable>(id: String, value: D) {}
}
extension EnvironmentValues { public var openWindow: EncoreSwiftUI16::OpenWindowAction { MainActor.assumeIsolated { EncoreSwiftUI16::OpenWindowAction() } } }

public struct MultiDatePicker<Label: View>: View {
    let label: Label, selection: Binding<Set<DateComponents>>, range: Range<Date>
    @Environment(\.calendar) private var calendar
    @Environment(\.locale) private var locale
    private var kept = State(initialValue: Date())
    private var month: Date { get { kept.wrappedValue } nonmutating set { kept.wrappedValue = newValue } }
    init(label: Label, selection: Binding<Set<DateComponents>>, range: Range<Date>) { (self.label, self.selection, self.range) = (label, selection, range) }
    public init(selection: Binding<Set<DateComponents>>, @ViewBuilder label: () -> Label) { self.init(label: label(), selection: selection, range: .distantPast ..< .distantFuture) }
    public init(selection: Binding<Set<DateComponents>>, in bounds: Range<Date>, @ViewBuilder label: () -> Label) { self.init(label: label(), selection: selection, range: bounds) }
    public init(selection: Binding<Set<DateComponents>>, in bounds: PartialRangeFrom<Date>, @ViewBuilder label: () -> Label) { self.init(label: label(), selection: selection, range: bounds.lowerBound ..< .distantFuture) }
    public init(selection: Binding<Set<DateComponents>>, in bounds: PartialRangeUpTo<Date>, @ViewBuilder label: () -> Label) { self.init(label: label(), selection: selection, range: .distantPast ..< bounds.upperBound) }

    private var days: [Date?] {
        guard let interval = calendar.dateInterval(of: .month, for: month), let count = calendar.range(of: .day, in: .month, for: month)?.count else { return [] }
        let before = (calendar.component(.weekday, from: interval.start) - calendar.firstWeekday + 7) % 7
        return Array(repeating: nil, count: before) + (0..<count).map { calendar.date(byAdding: .day, value: $0, to: interval.start) }
    }
    private func chosen(_ day: Date) -> DateComponents? { selection.wrappedValue.first { calendar.date(from: $0).map { calendar.isDate($0, inSameDayAs: day) } ?? false } }
    private var title: String { let f = DateFormatter(); f.calendar = calendar; f.locale = locale; f.setLocalizedDateFormatFromTemplate("MMMMyyyy"); return f.string(from: month) }
    private var names: [String] { let s = calendar.veryShortStandaloneWeekdaySymbols, first = calendar.firstWeekday - 1; return Array(s[first...] + s[..<first]) }
    private func go(_ by: Int) { if let next = calendar.date(byAdding: .month, value: by, to: month) { month = next } }

    @ViewBuilder private func cell(_ day: Date) -> some View {
        let picked = chosen(day), allowed = range.contains(day) || range.contains(calendar.date(byAdding: .day, value: 1, to: day) ?? day)
        Button {
            if let picked { selection.wrappedValue.remove(picked) }
            else { selection.wrappedValue.insert(calendar.dateComponents([.calendar, .era, .year, .month, .day], from: day)) }
        } label: {
            Text("\(calendar.component(.day, from: day))").font(.title3).foregroundColor(picked != nil ? .accentColor : allowed ? .primary : .secondary)
                .frame(maxWidth: .infinity, minHeight: 40).background(Circle().fill(Color.accentColor.opacity(picked != nil ? 0.15 : 0)))
        }.buttonStyle(.plain).disabled(!allowed)
    }
    public var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 24) {
                Text(title).font(.headline); Spacer()
                Button { go(-1) } label: { Image(systemName: "chevron.backward") }
                Button { go(1) } label: { Image(systemName: "chevron.forward") }
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 7), spacing: 4) {
                ForEach(Array(names.enumerated()), id: \.offset) { Text($0.element).font(.footnote.weight(.semibold)).foregroundColor(.secondary) }
                ForEach(Array(days.enumerated()), id: \.offset) { item in if let day = item.element { cell(day) } else { Color.clear.frame(height: 40) } }
            }
        }.accessibilityElement(children: .contain).accessibilityLabel(Text(title))
    }
}
extension MultiDatePicker where Label == Text {
    public init(_ titleKey: LocalizedStringKey, selection: Binding<Set<DateComponents>>) { self.init(label: Text(titleKey), selection: selection, range: .distantPast ..< .distantFuture) }
    public init<S: StringProtocol>(_ title: S, selection: Binding<Set<DateComponents>>) { self.init(label: Text(title), selection: selection, range: .distantPast ..< .distantFuture) }
    public init(_ titleKey: LocalizedStringKey, selection: Binding<Set<DateComponents>>, in bounds: Range<Date>) { self.init(label: Text(titleKey), selection: selection, range: bounds) }
    public init<S: StringProtocol>(_ title: S, selection: Binding<Set<DateComponents>>, in bounds: Range<Date>) { self.init(label: Text(title), selection: selection, range: bounds) }
    public init(_ titleKey: LocalizedStringKey, selection: Binding<Set<DateComponents>>, in bounds: PartialRangeFrom<Date>) { self.init(label: Text(titleKey), selection: selection, range: bounds.lowerBound ..< .distantFuture) }
    public init<S: StringProtocol>(_ title: S, selection: Binding<Set<DateComponents>>, in bounds: PartialRangeFrom<Date>) { self.init(label: Text(title), selection: selection, range: bounds.lowerBound ..< .distantFuture) }
}

public struct LabeledControlGroupContent<Content: View, Label: View>: View {
    let content: Content, label: Label
    public var body: some View { content }
}
extension ControlGroup {
    public init<C: View, L: View>(@ViewBuilder content: () -> C, @ViewBuilder label: () -> L) where Content == EncoreSwiftUI16::LabeledControlGroupContent<C, L> {
        self.init(content: { EncoreSwiftUI16::LabeledControlGroupContent(content: content(), label: label()) })
    }
}
public struct DefaultDateProgressLabel: View {
    let interval: ClosedRange<Date>, down: Bool
    public var body: some View { Text(interval.upperBound, style: .timer) }
}
extension ProgressView where CurrentValueLabel == EncoreSwiftUI16::DefaultDateProgressLabel {
    public init(timerInterval: ClosedRange<Date>, countsDown: Bool = true, @ViewBuilder label: () -> Label) {
        self.init(timerInterval: timerInterval, countsDown: countsDown, label: label) { EncoreSwiftUI16::DefaultDateProgressLabel(interval: timerInterval, down: countsDown) }
    }
}
extension ToolbarItemPlacement { public static var secondaryAction: ToolbarItemPlacement { .navigationBarTrailing } }
extension Image { public init(decorative name: String, variableValue: Double?, bundle: Bundle? = nil) { self.init(decorative: name, bundle: bundle) } }

// MARK: - The looks of a split view

public struct NavigationSplitViewStyleConfiguration { let content: AnyView }
@preconcurrency @MainActor public protocol NavigationSplitViewStyle {
    associatedtype Body: View
    @ViewBuilder @MainActor @preconcurrency func makeBody(configuration: Self.Configuration) -> Self.Body
    typealias Configuration = EncoreSwiftUI16::NavigationSplitViewStyleConfiguration
}
public struct AutomaticNavigationSplitViewStyle: EncoreSwiftUI16::NavigationSplitViewStyle {
    public init() {}
    public func makeBody(configuration: Configuration) -> some View { configuration.content }
}
public struct BalancedNavigationSplitViewStyle: EncoreSwiftUI16::NavigationSplitViewStyle {
    public init() {}
    public func makeBody(configuration: Configuration) -> some View { configuration.content }
}
public struct ProminentDetailNavigationSplitViewStyle: EncoreSwiftUI16::NavigationSplitViewStyle {
    public init() {}
    public func makeBody(configuration: Configuration) -> some View { configuration.content }
}
extension EncoreSwiftUI16::NavigationSplitViewStyle where Self == EncoreSwiftUI16::AutomaticNavigationSplitViewStyle { public static var automatic: Self { Self() } }
extension EncoreSwiftUI16::NavigationSplitViewStyle where Self == EncoreSwiftUI16::BalancedNavigationSplitViewStyle { public static var balanced: Self { Self() } }
extension EncoreSwiftUI16::NavigationSplitViewStyle where Self == EncoreSwiftUI16::ProminentDetailNavigationSplitViewStyle { public static var prominentDetail: Self { Self() } }
extension View {
    nonisolated public func navigationSplitViewStyle<S: EncoreSwiftUI16::NavigationSplitViewStyle>(_ style: S) -> some View { self }
}
