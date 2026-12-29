// OSAllocatedUnfairLock (iOS 16). Everything it does is compiled into the app; iOS 15 only lacks the type. Module os (module-abi-name).
import Darwin

public struct OSAllocatedUnfairLockFlags: OptionSet, Sendable {
    public let rawValue: UInt32
    public init(rawValue: UInt32) { self.rawValue = rawValue }
}
@frozen public struct OSAllocatedUnfairLock<State>: @unchecked Sendable {
    @usableFromInline let __lock: ManagedBuffer<State, os_unfair_lock>
}
