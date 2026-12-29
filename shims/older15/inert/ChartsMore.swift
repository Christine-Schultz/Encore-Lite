// What a chart's marks say about themselves that Apple's interface leaves out: they have no body of their own.
import SwiftUI

extension ChartContent where Body == Never {
    public var body: Never { fatalError("a mark has no body") }
}
extension Chart3DContent where Body == Never {
    public var body: Never { fatalError("a mark has no body") }
}

// These are for charts in depth too, and the interface says it in a way that the generator leaves out.
extension PointMark: ChartContent { public typealias Body = Never }
extension RectangleMark: ChartContent { public typealias Body = Never }
extension RuleMark: ChartContent { public typealias Body = Never }
