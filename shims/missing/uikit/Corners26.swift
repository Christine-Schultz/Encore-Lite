// UIKit's corners and layout regions of iOS 26, with the corner radius and the layout guides older systems have. Module UIKit (module-abi-name).
import ObjectiveC
import UIKit

public struct UICornerRadius: Equatable, Hashable, ExpressibleByFloatLiteral, ExpressibleByIntegerLiteral, CustomStringConvertible {
    let points: CGFloat
    let follows: Bool
    public static func fixed(_ radius: Double) -> Self { Self(points: CGFloat(radius), follows: false) }
    // What it is in has no corners that could be asked for.
    public static func containerConcentric(minimum: CGFloat? = nil) -> Self { Self(points: minimum ?? 20, follows: true) }
    init(points: CGFloat, follows: Bool) { self.points = points; self.follows = follows }
    public init(floatLiteral value: Double) { self.init(points: CGFloat(value), follows: false) }
    public init(integerLiteral value: Int) { self.init(points: CGFloat(value), follows: false) }
    public var description: String { "\(points)" }
}

public struct UICornerConfiguration: Equatable, Hashable, CustomStringConvertible {
    typealias Radius = EncoreCorners::UICornerRadius
    var topLeft, topRight, bottomLeft, bottomRight: EncoreCorners::UICornerRadius?
    var isCapsule = false
    var most: CGFloat?
    init(_ topLeft: EncoreCorners::UICornerRadius?, _ topRight: EncoreCorners::UICornerRadius?, _ bottomLeft: EncoreCorners::UICornerRadius?, _ bottomRight: EncoreCorners::UICornerRadius?) {
        self.topLeft = topLeft; self.topRight = topRight; self.bottomLeft = bottomLeft; self.bottomRight = bottomRight
    }
    public static func corners(radius r: EncoreCorners::UICornerRadius) -> Self { Self(r, r, r, r) }
    public static func corners(topLeftRadius: EncoreCorners::UICornerRadius?, topRightRadius: EncoreCorners::UICornerRadius?, bottomLeftRadius: EncoreCorners::UICornerRadius?,
                               bottomRightRadius: EncoreCorners::UICornerRadius?) -> Self { Self(topLeftRadius, topRightRadius, bottomLeftRadius, bottomRightRadius) }
    public static func capsule(maximumRadius: Double? = nil) -> Self {
        var it = Self(nil, nil, nil, nil)
        it.isCapsule = true; it.most = maximumRadius.map { CGFloat($0) }
        return it
    }
    public static func uniformCorners(radius r: EncoreCorners::UICornerRadius) -> Self { Self(r, r, r, r) }
    public static func uniformEdges(topRadius t: EncoreCorners::UICornerRadius, bottomRadius b: EncoreCorners::UICornerRadius) -> Self { Self(t, t, b, b) }
    public static func uniformEdges(leftRadius l: EncoreCorners::UICornerRadius, rightRadius r: EncoreCorners::UICornerRadius) -> Self { Self(l, r, l, r) }
    public static func uniformTopRadius(_ t: EncoreCorners::UICornerRadius, bottomLeftRadius: EncoreCorners::UICornerRadius? = nil, bottomRightRadius: EncoreCorners::UICornerRadius? = nil) -> Self {
        Self(t, t, bottomLeftRadius, bottomRightRadius)
    }
    public static func uniformBottomRadius(_ b: EncoreCorners::UICornerRadius, topLeftRadius: EncoreCorners::UICornerRadius? = nil, topRightRadius: EncoreCorners::UICornerRadius? = nil) -> Self {
        Self(topLeftRadius, topRightRadius, b, b)
    }
    public static func uniformLeftRadius(_ l: EncoreCorners::UICornerRadius, topRightRadius: EncoreCorners::UICornerRadius? = nil, bottomRightRadius: EncoreCorners::UICornerRadius? = nil) -> Self {
        Self(l, topRightRadius, l, bottomRightRadius)
    }
    public static func uniformRightRadius(_ r: EncoreCorners::UICornerRadius, topLeftRadius: EncoreCorners::UICornerRadius? = nil, bottomLeftRadius: EncoreCorners::UICornerRadius? = nil) -> Self {
        Self(topLeftRadius, r, bottomLeftRadius, r)
    }
    public var description: String { isCapsule ? "capsule" : "\([topLeft, topRight, bottomLeft, bottomRight])" }

    // A layer has one radius, and a choice of the corners that get it.
    func apply(to layer: CALayer) {
        let half = min(layer.bounds.width, layer.bounds.height) / 2
        let each: [(EncoreCorners::UICornerRadius?, CACornerMask)] = [(topLeft, .layerMinXMinYCorner), (topRight, .layerMaxXMinYCorner), (bottomLeft, .layerMinXMaxYCorner), (bottomRight, .layerMaxXMaxYCorner)]
        let radius = isCapsule ? min(half, most ?? half) : min(half, each.compactMap { $0.0?.points }.max() ?? 0)
        let round = isCapsule ? each.map(\.1) : each.filter { ($0.0?.points ?? 0) > 0 }.map(\.1)
        if layer.cornerRadius != radius { layer.cornerRadius = radius }
        layer.maskedCorners = CACornerMask(round)
        layer.cornerCurve = .continuous
    }
}

private final class Corners: NSObject {
    let configuration: EncoreCorners::UICornerConfiguration
    private var sizes: NSKeyValueObservation?
    init(_ configuration: EncoreCorners::UICornerConfiguration, _ layer: CALayer) {
        self.configuration = configuration
        super.init()
        configuration.apply(to: layer)
        sizes = layer.observe(\.bounds) { layer, _ in configuration.apply(to: layer) }
    }
}
private var cornersKey: UInt8 = 0

extension UIView {
    @MainActor @preconcurrency public var cornerConfiguration: EncoreCorners::UICornerConfiguration {
        get { (objc_getAssociatedObject(self, &cornersKey) as? Corners)?.configuration ?? .corners(radius: .fixed(Double(layer.cornerRadius))) }
        set { objc_setAssociatedObject(self, &cornersKey, Corners(newValue, layer), .OBJC_ASSOCIATION_RETAIN_NONATOMIC) }
    }

    public struct LayoutRegion: Hashable {
        public enum AdaptivityAxis: Hashable { case horizontal, vertical }
        enum Kind { case safeArea, margins, readable }
        let kind: Kind
        // There are no window controls to stay clear of.
        public static func safeArea(cornerAdaptation: UIView.EncoreCorners::LayoutRegion.AdaptivityAxis? = nil) -> Self { Self(kind: .safeArea) }
        public static func margins(cornerAdaptation: UIView.EncoreCorners::LayoutRegion.AdaptivityAxis? = nil) -> Self { Self(kind: .margins) }
        public static func readableContent(cornerAdaptation: UIView.EncoreCorners::LayoutRegion.AdaptivityAxis? = nil) -> Self { Self(kind: .readable) }
    }
    @MainActor @preconcurrency public func layoutGuide(for region: UIView.EncoreCorners::LayoutRegion) -> UILayoutGuide {
        switch region.kind {
        case .safeArea: return safeAreaLayoutGuide
        case .margins: return layoutMarginsGuide
        case .readable: return readableContentGuide
        }
    }
    @MainActor @preconcurrency public func edgeInsets(for region: UIView.EncoreCorners::LayoutRegion) -> UIEdgeInsets {
        if region.kind == .safeArea { return safeAreaInsets }
        let inside = layoutGuide(for: region).layoutFrame
        return UIEdgeInsets(top: inside.minY - bounds.minY, left: inside.minX - bounds.minX, bottom: bounds.maxY - inside.maxY, right: bounds.maxX - inside.maxX)
    }
    @MainActor @preconcurrency public func directionalEdgeInsets(for region: UIView.EncoreCorners::LayoutRegion) -> NSDirectionalEdgeInsets {
        let it = edgeInsets(for: region), flipped = effectiveUserInterfaceLayoutDirection == .rightToLeft
        return NSDirectionalEdgeInsets(top: it.top, leading: flipped ? it.right : it.left, bottom: it.bottom, trailing: flipped ? it.left : it.right)
    }
}
