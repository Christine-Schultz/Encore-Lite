// Foundation seam: iOS 16's AttributedStringKey default properties.
import Foundation

extension AttributedStringKey {
    public static var runBoundaries: AttributedString.AttributeRunBoundaries? { nil }
    public static var inheritedByAddedText: Bool { true }
    public static var invalidationConditions: Set<AttributedString.AttributeInvalidationCondition>? { nil }
}
