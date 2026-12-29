// Buttons and switches that run an intent (iOS 17), for iOS 15: ordinary ones. In the app they run it; a widget is only a picture there,
// and a tap on it opens the app.
// inert: without extension.Button
// inert: without extension.Toggle
import AppIntents
import DeveloperToolsSupport
import SwiftUI

private func encoreRun(_ intent: some AppIntent) -> () -> Void { { Task { @MainActor in _ = try? await intent.perform() } } }

extension Button {
    nonisolated public init<I: AppIntent>(intent: I, @ViewBuilder label: () -> Label) { self.init(action: encoreRun(intent), label: label) }
    nonisolated public init(role: ButtonRole?, intent: some AppIntent, @ViewBuilder label: () -> Label) { self.init(role: role, action: encoreRun(intent), label: label) }
}
extension Button where Label == Text {
    nonisolated public init(_ titleKey: LocalizedStringKey, intent: some AppIntent) { self.init(titleKey, action: encoreRun(intent)) }
    @_disfavoredOverload nonisolated public init<S: StringProtocol>(_ title: S, intent: some AppIntent) { self.init(title, action: encoreRun(intent)) }
    nonisolated public init(_ titleKey: LocalizedStringKey, role: ButtonRole?, intent: some AppIntent) { self.init(titleKey, role: role, action: encoreRun(intent)) }
    @_disfavoredOverload nonisolated public init(_ title: some StringProtocol, role: ButtonRole?, intent: some AppIntent) { self.init(title, role: role, action: encoreRun(intent)) }
}
extension Button where Label == SwiftUI.Label<Text, Image> {
    nonisolated public init(_ titleKey: LocalizedStringKey, systemImage: String, role: ButtonRole? = nil, intent: some AppIntent) {
        self.init(role: role, action: encoreRun(intent)) { SwiftUI.Label(titleKey, systemImage: systemImage) }
    }
    @_disfavoredOverload nonisolated public init(_ title: some StringProtocol, systemImage: String, role: ButtonRole? = nil, intent: some AppIntent) {
        self.init(role: role, action: encoreRun(intent)) { SwiftUI.Label(title, systemImage: systemImage) }
    }
    nonisolated public init(_ titleKey: LocalizedStringKey, image: ImageResource, role: ButtonRole? = nil, intent: some AppIntent) {
        self.init(role: role, action: encoreRun(intent)) { SwiftUI.Label(title: { Text(titleKey) }, icon: { Image(image) }) }
    }
    @_disfavoredOverload nonisolated public init(_ title: some StringProtocol, image: ImageResource, role: ButtonRole? = nil, intent: some AppIntent) {
        self.init(role: role, action: encoreRun(intent)) { SwiftUI.Label(title: { Text(title) }, icon: { Image(image) }) }
    }
}
extension Toggle {
    nonisolated public init<I: AppIntent>(isOn: Bool, intent: I, @ViewBuilder label: () -> Label) {
        self.init(isOn: Binding(get: { isOn }, set: { _ in encoreRun(intent)() }), label: label)
    }
}
extension Toggle where Label == Text {
    nonisolated public init(_ titleKey: LocalizedStringKey, isOn: Bool, intent: some AppIntent) { self.init(isOn: isOn, intent: intent) { Text(titleKey) } }
    @_disfavoredOverload nonisolated public init<S: StringProtocol>(_ title: S, isOn: Bool, intent: some AppIntent) { self.init(isOn: isOn, intent: intent) { Text(title) } }
}
