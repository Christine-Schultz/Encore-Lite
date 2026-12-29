// The Swift names of PathShapes15.c.
import CoreGraphics

@_silgen_name("CGPathCreateCopyByUnioningPath") private func unioned(_ a: CGPath, _ b: CGPath, _ evenOdd: Bool) -> Unmanaged<CGPath>?
@_silgen_name("CGPathCreateCopyBySubtractingPath") private func subtracted(_ a: CGPath, _ b: CGPath, _ evenOdd: Bool) -> Unmanaged<CGPath>?
@_silgen_name("CGPathCreateCopyByIntersectingPath") private func intersected(_ a: CGPath, _ b: CGPath, _ evenOdd: Bool) -> Unmanaged<CGPath>?
@_silgen_name("CGPathCreateCopyByFlattening") private func flat(_ a: CGPath, _ threshold: CGFloat) -> Unmanaged<CGPath>?
@_silgen_name("CGPathIntersectsPath") private func meets(_ a: CGPath, _ b: CGPath, _ evenOdd: Bool) -> Bool

extension CGPath {
    public func union(_ other: CGPath, using rule: CGPathFillRule = .winding) -> CGPath { unioned(self, other, rule == .evenOdd)?.takeRetainedValue() ?? self }
    public func subtracting(_ other: CGPath, using rule: CGPathFillRule = .winding) -> CGPath { subtracted(self, other, rule == .evenOdd)?.takeRetainedValue() ?? self }
    public func intersection(_ other: CGPath, using rule: CGPathFillRule = .winding) -> CGPath { intersected(self, other, rule == .evenOdd)?.takeRetainedValue() ?? self }
    public func symmetricDifference(_ other: CGPath, using rule: CGPathFillRule = .winding) -> CGPath { subtracted(self, other, rule == .evenOdd)?.takeRetainedValue() ?? self }
    public func lineIntersection(_ other: CGPath, using rule: CGPathFillRule = .winding) -> CGPath { self }
    public func lineSubtracting(_ other: CGPath, using rule: CGPathFillRule = .winding) -> CGPath { self }
    public func normalized(using rule: CGPathFillRule = .winding) -> CGPath { self }
    public func componentsSeparated(using rule: CGPathFillRule = .winding) -> [CGPath] { [self] }
    public func flattened(threshold: CGFloat) -> CGPath { flat(self, threshold)?.takeRetainedValue() ?? self }
    public func intersects(_ other: CGPath, using rule: CGPathFillRule = .winding) -> Bool { meets(self, other, rule == .evenOdd) }
}
