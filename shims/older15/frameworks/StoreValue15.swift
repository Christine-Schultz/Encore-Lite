// Reading a value out of a transaction (iOS 16's StoreKit), for iOS 15. Apart from StoreKit15.swift: the compiler cannot have the
// stand-in for this type and the real one in one place.
import EncoreStoreValue

extension BackingValue {
    public func value<T>(atKeyPath keyPath: String..., sentinel: @autoclosure () -> T, transform: (BackingValue) -> T?) -> T {
        var current = self
        for key in keyPath {
            current = current[key]
            if case .nil = current { return sentinel() }
        }
        return transform(current) ?? sentinel()
    }
}
