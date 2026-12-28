// Text.Layout is only reached from a TextRenderer's draw(layout:), which iOS 16 never calls. The types let an
// app's renderer and its conformances load; every collection is empty.
import SwiftUI

extension Text {
    @available(iOS 17.0, *)
    public struct Layout: RandomAccessCollection, Equatable {
        public struct TypographicBounds: Equatable {
            public var origin: CGPoint = .zero
            public var width: CGFloat = 0
            public var ascent: CGFloat = 0
            public var descent: CGFloat = 0
            public var leading: CGFloat = 0
            public var rect: CGRect { CGRect(x: origin.x, y: origin.y - ascent, width: width, height: ascent + descent) }
        }

        public struct DrawingOptions: OptionSet {
            public let rawValue: UInt32
            public init(rawValue: UInt32) { self.rawValue = rawValue }
            public static var disablesSubpixelQuantization: DrawingOptions { DrawingOptions(rawValue: 1) }
        }

        @frozen public struct CharacterIndex: Comparable, Hashable, Strideable, Sendable {
            @usableFromInline var value: Int
            @usableFromInline init(value: Int) { self.value = value }
            public static func < (lhs: Self, rhs: Self) -> Bool { lhs.value < rhs.value }
            public func advanced(by n: Int) -> Self { Self(value: value + n) }
            public func distance(to other: Self) -> Int { other.value - value }
        }

        public struct RunSlice: Equatable {
            public var run: Text.EncoreSwiftUIMissing::Layout.Run
            public var indices: Range<Int>
            public init(run: Text.EncoreSwiftUIMissing::Layout.Run, indices: Range<Int>) { self.run = run; self.indices = indices }
            public var characterIndices: [CharacterIndex] { [] }
            public var typographicBounds: TypographicBounds { TypographicBounds() }
        }

        public struct Run: RandomAccessCollection, Equatable {
            public var characterIndices: [CharacterIndex] { [] }
            public subscript<T: TextAttribute>(key: T.Type) -> T? { nil }
            let items: [RunSlice]
            public var startIndex: Int { 0 }
            public var endIndex: Int { items.count }
            public subscript(position: Int) -> RunSlice { items[position] }
        }

        public struct Line: RandomAccessCollection, Equatable {
            let items: [Run]
            public var startIndex: Int { 0 }
            public var endIndex: Int { items.count }
            public subscript(position: Int) -> Run { items[position] }
        }

        let items: [Line]
        public var startIndex: Int { 0 }
        public var endIndex: Int { items.count }
        public subscript(position: Int) -> Line { items[position] }
    }
}

extension GraphicsContext {
    @available(iOS 17.0, *)
    public func draw(_ slice: Text.EncoreSwiftUIMissing::Layout.RunSlice, options: Text.EncoreSwiftUIMissing::Layout.DrawingOptions = .init()) {}
}

@available(iOS 17.0, *)
public struct TextProxy {
    public func sizeThatFits(_ proposal: ProposedViewSize) -> CGSize {
        proposal.replacingUnspecifiedDimensions(by: .zero)
    }
}
