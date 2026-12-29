// What a widget says it supports, without the sizes that iOS 15 does not have (runtime/WidgetFamily.c).
import SwiftUI
import WidgetKit

extension WidgetConfiguration {
    @_silgen_name("$encoreSupportedFamilies")
    public func encoreSupportedFamilies(_ families: [WidgetFamily]) -> some WidgetConfiguration {
        supportedFamilies(families.filter { family in withUnsafeBytes(of: family) { $0.first ?? 0 } < 0xf0 })
    }
}
