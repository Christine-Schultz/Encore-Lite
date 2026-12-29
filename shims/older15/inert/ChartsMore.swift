// What a chart's marks say about themselves that Apple's interface leaves out: they have no body of their own.
import SwiftUI

extension ChartContent where Body == Never {
    public var body: Never { fatalError("a mark has no body") }
}
extension Chart3DContent where Body == Never {
    public var body: Never { fatalError("a mark has no body") }
}
