// Settings of scroll views that iOS 16 has and iOS 15 does not: made on the UIScrollView that SwiftUI uses.
import SwiftUI
import UIKit

public struct ScrollIndicatorVisibility: Equatable, Sendable {
    let kind: UInt8
    public static var automatic: Self { Self(kind: 0) }
    public static var visible: Self { Self(kind: 1) }
    public static var hidden: Self { Self(kind: 2) }
    public static var never: Self { Self(kind: 3) }
}
public struct ScrollDismissesKeyboardMode: Equatable, Sendable {
    let kind: UInt8
    public static var automatic: Self { Self(kind: 0) }
    public static var immediately: Self { Self(kind: 1) }
    public static var interactively: Self { Self(kind: 2) }
    public static var never: Self { Self(kind: 3) }
}

/// A view behind a SwiftUI view that finds the scroll views in front of it.
final class EncoreScrollFinder: UIView {
    var apply: ((UIScrollView) -> Void)?
    private var pending = false

    override init(frame: CGRect) { super.init(frame: frame); isUserInteractionEnabled = false; isHidden = true }
    required init?(coder: NSCoder) { fatalError() }
    override func didMoveToWindow() { super.didMoveToWindow(); schedule() }
    override func layoutSubviews() { super.layoutSubviews(); schedule() }
    func schedule() {
        guard window != nil, !pending else { return }
        pending = true
        find()
        DispatchQueue.main.async { [weak self] in self?.pending = false; self?.find() }
    }
    private func find() {
        guard window != nil else { return }
        let area = convert(bounds, to: nil).insetBy(dx: -1, dy: -1)
        var child: UIView = self
        // The nearest view around this one that has scroll views within our area.
        for _ in 0..<12 {
            guard let parent = child.superview, !(parent is UIWindow) else { return }
            var found: [UIScrollView] = []
            for view in parent.subviews where view !== child { EncoreScrollFinder.collect(view, area, &found) }
            if !found.isEmpty { return found.forEach { apply?($0) } }
            child = parent
        }
    }
    private static func collect(_ view: UIView, _ area: CGRect, _ found: inout [UIScrollView]) {
        if let scroll = view as? UIScrollView, !(view is UITextView) {
            if area.intersects(scroll.convert(scroll.bounds, to: nil)) { found.append(scroll) }
            return
        }
        for child in view.subviews { collect(child, area, &found) }
    }
}
struct EncoreScrollSetting: UIViewRepresentable {
    let apply: (UIScrollView) -> Void
    func makeUIView(context: Context) -> EncoreScrollFinder { let view = EncoreScrollFinder(); view.apply = apply; return view }
    func updateUIView(_ view: EncoreScrollFinder, context: Context) { view.apply = apply; view.schedule() }
}

private struct EncoreScrollEnabledKey: EnvironmentKey { static let defaultValue = true }
extension EnvironmentValues {
    public var isScrollEnabled: Bool {
        get { self[EncoreScrollEnabledKey.self] }
        set { self[EncoreScrollEnabledKey.self] = newValue }
    }
}
extension View {
    nonisolated public func scrollDisabled(_ disabled: Bool) -> some View {
        environment(\.isScrollEnabled, !disabled).background(EncoreScrollSetting { $0.isScrollEnabled = !disabled })
    }
    nonisolated public func scrollIndicators(_ visibility: EncoreSwiftUI16::ScrollIndicatorVisibility, axes: Axis.Set = [.vertical, .horizontal]) -> some View {
        background(EncoreScrollSetting {
            guard visibility.kind != 0 else { return }
            if axes.contains(.vertical) { $0.showsVerticalScrollIndicator = visibility.kind == 1 }
            if axes.contains(.horizontal) { $0.showsHorizontalScrollIndicator = visibility.kind == 1 }
        })
    }
    nonisolated public func scrollDismissesKeyboard(_ mode: EncoreSwiftUI16::ScrollDismissesKeyboardMode) -> some View {
        background(EncoreScrollSetting { $0.keyboardDismissMode = mode.kind == 2 || mode.kind == 0 ? .interactive : mode.kind == 1 ? .onDrag : .none })
    }
    nonisolated public func scrollContentBackground(_ visibility: Visibility) -> some View {
        background(EncoreScrollSetting { if visibility == .hidden { $0.backgroundColor = .clear; ($0 as? UITableView)?.backgroundView = nil } })
    }
}
