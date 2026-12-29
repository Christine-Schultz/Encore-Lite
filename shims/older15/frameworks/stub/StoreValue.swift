// A type of iOS 15's StoreKit that is not public but that functions built into apps use: only its shape, never linked.
import Foundation

public enum BackingValue {
    case string(String)
    case number(Double)
    case bigInt(Int64)
    case bool(Bool)
    case array([BackingValue])
    case dictionary([String: BackingValue])
    case `nil`
    public subscript(key: String) -> BackingValue { get { fatalError() } set { fatalError() } }
}
