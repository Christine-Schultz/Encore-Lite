// Text and font settings of iOS 16 for iOS 15.
import SwiftUI

private struct EncoreFontChange: ViewModifier {
    let change: (Font) -> Font
    func body(content: Content) -> some View { content.transformEnvironment(\.font) { $0 = change($0 ?? .body) } }
}
extension View {
    // What only Text can do on iOS 15: for a text it is done, other views stay as they are.
    @ViewBuilder nonisolated fileprivate func asText(_ change: (Text) -> Text) -> some View {
        if let text = self as? Text { change(text) } else { self }
    }
    nonisolated public func fontWeight(_ weight: Font.Weight?) -> some View { modifier(EncoreFontChange { weight.map($0.weight) ?? $0 }) }
    nonisolated public func bold(_ isActive: Bool = true) -> some View { modifier(EncoreFontChange { isActive ? $0.bold() : $0 }) }
    nonisolated public func italic(_ isActive: Bool = true) -> some View { modifier(EncoreFontChange { isActive ? $0.italic() : $0 }) }
    nonisolated public func monospaced(_ isActive: Bool = true) -> some View { modifier(EncoreFontChange { isActive ? $0.monospaced() : $0 }) }
    nonisolated public func fontWidth(_ width: Font.EncoreSwiftUI16::Width?) -> some View { self }
    nonisolated public func tracking(_ tracking: CGFloat) -> some View { asText { $0.tracking(tracking) } }
    nonisolated public func kerning(_ kerning: CGFloat) -> some View { asText { $0.kerning(kerning) } }
    nonisolated public func baselineOffset(_ baselineOffset: CGFloat) -> some View { asText { $0.baselineOffset(baselineOffset) } }
    nonisolated public func strikethrough(_ isActive: Bool = true, pattern: Text.LineStyle.Pattern = .solid, color: Color? = nil) -> some View {
        asText { $0.strikethrough(isActive, color: color) }
    }
    nonisolated public func underline(_ isActive: Bool = true, pattern: Text.LineStyle.Pattern = .solid, color: Color? = nil) -> some View {
        asText { $0.underline(isActive, color: color) }
    }
    nonisolated public func lineLimit(_ limit: PartialRangeFrom<Int>) -> some View { lineLimit(Int?.none) }
    nonisolated public func lineLimit(_ limit: PartialRangeThrough<Int>) -> some View { lineLimit(Int?.some(limit.upperBound)) }
    nonisolated public func lineLimit(_ limit: ClosedRange<Int>) -> some View { lineLimit(Int?.some(limit.upperBound)) }
    nonisolated public func lineLimit(_ limit: Int, reservesSpace: Bool) -> some View {
        ZStack(alignment: .topLeading) {
            if reservesSpace, limit > 1 { Text(verbatim: String(repeating: " \n", count: limit - 1) + " ").hidden().accessibilityHidden(true) }
            self
        }.lineLimit(Int?.some(limit))
    }
}
extension Text {
    nonisolated public func bold(_ isActive: Bool) -> Text { isActive ? bold() : self }
    nonisolated public func italic(_ isActive: Bool) -> Text { isActive ? italic() : self }
    nonisolated public func monospaced(_ isActive: Bool = true) -> Text { isActive ? font(.body.monospaced()) : self }
    nonisolated public func fontWidth(_ width: Font.EncoreSwiftUI16::Width?) -> Text { self }
    nonisolated public func strikethrough(_ isActive: Bool = true, pattern: Text.LineStyle.Pattern, color: Color? = nil) -> Text { strikethrough(isActive, color: color) }
    nonisolated public func underline(_ isActive: Bool = true, pattern: Text.LineStyle.Pattern, color: Color? = nil) -> Text { underline(isActive, color: color) }
    public init(_ resource: LocalizedStringResource) { self.init(verbatim: String(localized: resource)) }
    public init(timerInterval: ClosedRange<Date>, pauseTime: Date? = nil, countsDown: Bool = true, showsHours: Bool = true) {
        if let pauseTime {
            let seconds = Int((countsDown ? timerInterval.upperBound.timeIntervalSince(pauseTime) : pauseTime.timeIntervalSince(timerInterval.lowerBound)).rounded())
            self.init(verbatim: seconds >= 3600 ? String(format: "%d:%02d:%02d", seconds / 3600, seconds / 60 % 60, seconds % 60) : String(format: "%d:%02d", seconds / 60, seconds % 60))
        } else {
            self.init(countsDown ? timerInterval.upperBound : timerInterval.lowerBound, style: .timer)
        }
    }
}
extension Font {
    public struct Width: Hashable, Sendable {
        public var value: CGFloat
        public init(_ value: CGFloat) { self.value = value }
        public static let compressed = Self(-0.3)
        public static let condensed = Self(-0.2)
        public static let standard = Self(0)
        public static let expanded = Self(0.2)
    }
    public func width(_ width: Font.EncoreSwiftUI16::Width) -> Font { self }
    public static func system(_ style: Font.TextStyle, design: Font.Design?, weight: Font.Weight?) -> Font {
        let font = Font.system(style, design: design ?? .default)
        return weight.map(font.weight) ?? font
    }
    public static func system(size: CGFloat, weight: Font.Weight?, design: Font.Design?) -> Font {
        Font.system(size: size, weight: weight ?? .regular, design: design ?? .default)
    }
}

// MARK: - How a text changes. iOS 15 fades.

public struct ContentTransition: Equatable, Sendable {
    let kind: UInt8
    public static let identity = ContentTransition(kind: 0)
    public static let opacity = ContentTransition(kind: 1)
    public static let interpolate = ContentTransition(kind: 2)
    public static func numericText(countsDown: Bool = false) -> ContentTransition { ContentTransition(kind: 3) }
    public static func numericText(value: Double) -> ContentTransition { ContentTransition(kind: 3) }
}
private struct EncoreContentTransitionKey: EnvironmentKey { static let defaultValue = ContentTransition.identity }
extension EnvironmentValues {
    public var contentTransition: ContentTransition {
        get { self[EncoreContentTransitionKey.self] }
        set { self[EncoreContentTransitionKey.self] = newValue }
    }
}

// MARK: - Text fields that grow. On iOS 15 a text field has one line.

extension TextField where Label == Text {
    public init(_ titleKey: LocalizedStringKey, text: Binding<String>, axis: Axis) { self.init(titleKey, text: text) }
    @_disfavoredOverload public init<S: StringProtocol>(_ title: S, text: Binding<String>, axis: Axis) { self.init(title, text: text) }
    public init(_ titleKey: LocalizedStringKey, text: Binding<String>, prompt: Text?, axis: Axis) { self.init(titleKey, text: text, prompt: prompt) }
    @_disfavoredOverload public init<S: StringProtocol>(_ title: S, text: Binding<String>, prompt: Text?, axis: Axis) { self.init(title, text: text, prompt: prompt) }
}
extension TextField {
    public init(text: Binding<String>, prompt: Text? = nil, axis: Axis, @ViewBuilder label: () -> Label) { self.init(text: text, prompt: prompt, label: label) }
}
