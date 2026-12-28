// Where an intent may run, which older systems do not ask: they go by openAppWhenRun. Module AppIntents (module-abi-name).
import AppIntents

public struct IntentModes: OptionSet, Hashable, Sendable {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }
    public struct ForegroundMode: Hashable, Sendable {
        let number: Int
        public static var immediate: Self { Self(number: 2) }
        public static var deferred: Self { Self(number: 4) }
        public static var dynamic: Self { Self(number: 8) }
    }
    public static var background: Self { Self(rawValue: 1) }
    public static var foreground: Self { foreground(.immediate) }
    public static func foreground(_ mode: EncoreIntents26::IntentModes.ForegroundMode) -> Self { Self(rawValue: mode.number) }
}
extension AppIntent {
    public static var supportedModes: EncoreIntents26::IntentModes { .background }
}
