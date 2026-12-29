// More of iOS 16's SwiftUI for iOS 15: single functions and small types.
import SwiftUI

extension View {
    // View.tint(_:) with any style. iOS 15 knows a color.
    @_silgen_name("encore15_tint_style") nonisolated public func encoreTint<S: ShapeStyle>(_ tint: S?) -> some View { self.accentColor(tint as? Color).tint(tint as? Color) }
    nonisolated public func focusedSceneValue<T: Observable & AnyObject>(_ object: T?) -> some View { self }
}
public struct NavigationLinkPickerStyle: PickerStyle {
    public init() {}
    public static func _makeView<SelectionValue: Hashable>(value: _GraphValue<_PickerValue<EncoreSwiftUI16::NavigationLinkPickerStyle, SelectionValue>>, inputs: _ViewInputs) -> _ViewOutputs {
        MenuPickerStyle._makeView(value: unsafeBitCast(value, to: _GraphValue<_PickerValue<MenuPickerStyle, SelectionValue>>.self), inputs: inputs)
    }
    public static func _makeViewList<SelectionValue: Hashable>(value: _GraphValue<_PickerValue<EncoreSwiftUI16::NavigationLinkPickerStyle, SelectionValue>>, inputs: _ViewListInputs) -> _ViewListOutputs {
        MenuPickerStyle._makeViewList(value: unsafeBitCast(value, to: _GraphValue<_PickerValue<MenuPickerStyle, SelectionValue>>.self), inputs: inputs)
    }
}
public struct DefaultFocusEvaluationPriority: Sendable {
    let kind: UInt8
    public static let automatic = Self(kind: 0), userInitiated = Self(kind: 1)
}
extension View {
    nonisolated public func defaultFocus<V: Hashable>(_ binding: FocusState<V>.Binding, _ value: V, priority: EncoreSwiftUI16::DefaultFocusEvaluationPriority = .automatic) -> some View { self }
    nonisolated public func focusedSceneValue<T>(_ keyPath: WritableKeyPath<FocusedValues, T?>, _ value: T?) -> some View { focusedSceneValue(keyPath, encoreOnly: value) }
    @ViewBuilder nonisolated fileprivate func focusedSceneValue<T>(_ keyPath: WritableKeyPath<FocusedValues, T?>, encoreOnly value: T?) -> some View { self }
}
extension ProgressView {
    public init(timerInterval: ClosedRange<Date>, countsDown: Bool = true, @ViewBuilder label: () -> Label, @ViewBuilder currentValueLabel: () -> CurrentValueLabel) {
        let whole = max(timerInterval.upperBound.timeIntervalSince(timerInterval.lowerBound), 0.001), done = min(max(Date().timeIntervalSince(timerInterval.lowerBound) / whole, 0), 1)
        self.init(value: countsDown ? 1 - done : done, label: label, currentValueLabel: currentValueLabel)
    }
}
extension Image {
    public init(_ name: String, variableValue: Double?, bundle: Bundle? = nil) { self.init(name, bundle: bundle) }
    public init(size: CGSize, label: Text? = nil, opaque: Bool = false, colorMode: ColorRenderingMode = .nonLinear, renderer: @escaping (inout GraphicsContext) -> Void) {
        let picture = MainActor.assumeIsolated {
            ImageRenderer(content: Canvas(opaque: opaque, colorMode: colorMode) { context, _ in renderer(&context) }.frame(width: size.width, height: size.height)).with(scale: UIScreen.main.scale).uiImage
        }
        self.init(uiImage: picture ?? UIImage())
    }
}
extension ImageRenderer { fileprivate func with(scale: CGFloat) -> Self { self.scale = scale; return self } }
extension EncoreSwiftUI16::ContentTransition {
    public static func symbolEffect<T>(_ effect: T, options: SymbolEffectOptions = .default) -> EncoreSwiftUI16::ContentTransition where T: ContentTransitionSymbolEffect, T: SymbolEffect { .opacity }
}
@frozen public struct _EnvironmentBackgroundStyleModifier<S: ShapeStyle>: ViewModifier {
    @usableFromInline var style: S
    @inlinable public init(style: S) { self.style = style }
    public func body(content: Content) -> some View { content.background(Color.clear) }
}
