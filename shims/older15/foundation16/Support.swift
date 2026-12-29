// What Apple's sources of durations and locales take from the private parts of Foundation (scripts/ios15_foundation16.py).
import Foundation
internal import _FoundationICU

/// How a number within a duration is written: how many digits, and its sign.
struct EncoreNumberStyle {
    enum Sign { case automatic, always, never }
    var least: Int
    var most: Int?
    var fraction: ClosedRange<Int>
    var sign = Sign.automatic

    init(integers: Range<Int>?, zeros: Int, fraction: ClosedRange<Int>) {
        let least = max(integers?.lowerBound ?? 0, zeros, integers == nil && zeros == 0 ? 1 : 0)
        (self.least, self.fraction) = (least, fraction)
        most = integers.flatMap { $0.upperBound == .max ? nil : max($0.upperBound - 1, least) }
    }
    var skeleton: String {
        var parts: [String] = []
        parts.append(fraction.upperBound == 0 ? "precision-integer" : "." + String(repeating: "0", count: fraction.lowerBound)
                     + (fraction.upperBound > 20 ? "+" : String(repeating: "#", count: fraction.upperBound - fraction.lowerBound)))
        if let most { parts.append("integer-width/" + String(repeating: "#", count: most - least) + String(repeating: "0", count: least)) }
        else { parts.append("integer-width/+" + String(repeating: "0", count: least)) }
        switch sign {
        case .automatic: break
        case .always: parts.append("sign-always")
        case .never: parts.append("sign-never")
        }
        parts.append("rounding-mode-half-even")
        return parts.joined(separator: " ")
    }
}

final class ICUMeasurementNumberFormatter: @unchecked Sendable {
    enum UnitWidth {
        case wide, abbreviated, narrow
        init(_ width: Duration.EncoreFoundation16::UnitsFormatStyle.UnitWidth) {
            switch width.width {
            case .wide: self = .wide
            case .narrow: self = .narrow
            default: self = .abbreviated
            }
        }
        var skeleton: String { self == .wide ? "unit-width-full-name" : self == .narrow ? "unit-width-narrow" : "unit-width-short" }
    }
    enum Value { case floatingPoint(Double) }
    struct Position { let field: UNumberFormatFields, begin: Int, end: Int }

    nonisolated(unsafe) private static var known: [String: ICUMeasurementNumberFormatter] = [:]
    private static let lock = NSLock()
    private let formatter: OpaquePointer
    private let use = NSLock()

    static func skeleton(_ unit: String, width: UnitWidth, usage: Never?, numberFormatStyle: EncoreNumberStyle) -> String {
        "measure-unit/duration-\(unit.replacingOccurrences(of: "duration-", with: "").replacingOccurrences(of: "measure-unit/", with: "")) \(width.skeleton) \(numberFormatStyle.skeleton)"
    }
    static func create(for skeleton: String, locale: Locale) -> ICUMeasurementNumberFormatter? {
        lock.lock()
        defer { lock.unlock() }
        let key = locale.identifier + "/" + skeleton
        if let found = known[key] { return found }
        var status = U_ZERO_ERROR
        let text = Array(skeleton.utf16)
        guard let formatter = unumf_openForSkeletonAndLocale(text, Int32(text.count), locale.identifier, &status), status.isSuccess else { return nil }
        if known.count > 100 { known.removeAll() }
        let made = ICUMeasurementNumberFormatter(formatter)
        known[key] = made
        return made
    }
    private init(_ formatter: OpaquePointer) { self.formatter = formatter }
    deinit { unumf_close(formatter) }

    func format(_ value: Double) -> String? { attributedFormatPositions(.floatingPoint(value))?.0 }
    func attributedFormatPositions(_ value: Value) -> (String, [Position])? {
        guard case .floatingPoint(let number) = value else { return nil }
        use.lock()
        defer { use.unlock() }
        var status = U_ZERO_ERROR
        guard let result = unumf_openResult(&status), status.isSuccess else { return nil }
        defer { unumf_closeResult(result) }
        unumf_formatDouble(formatter, number, result, &status)
        guard status.isSuccess, let text = _withFixedUCharBuffer(size: 256, { unumf_resultToString(result, $0, $1, &$2) }) else { return nil }
        guard let iterator = ufieldpositer_open(&status), status.isSuccess else { return (text, []) }
        defer { ufieldpositer_close(iterator) }
        unumf_resultGetAllFieldPositions(result, iterator, &status)
        var positions: [Position] = [], begin: Int32 = 0, end: Int32 = 0
        while status.isSuccess {
            let field = ufieldpositer_next(iterator, &begin, &end)
            guard field >= 0 else { break }
            positions.append(Position(field: UNumberFormatFields(rawValue: UInt32(field)), begin: Int(begin), end: Int(end)))
        }
        return (text, positions)
    }
}

extension Duration {
    var nextDown: Duration { self - .nanoseconds(1) }
    var nextUp: Duration { self + .nanoseconds(1) }
}
extension RangeExpression where Bound == Int {
    /// The bounds of any kind of range; nil where it has none.
    func clampedLowerAndUpperBounds(_ boundary: Range<Int>) -> (lower: Int?, upper: Int?) {
        switch self {
        case let range as Range<Int>: return (range.lowerBound, range.upperBound)
        case let range as ClosedRange<Int>: return (range.lowerBound, range.upperBound == .max ? .max : range.upperBound + 1)
        case let range as PartialRangeFrom<Int>: return (range.lowerBound, nil)
        case let range as PartialRangeThrough<Int>: return (nil, range.upperBound == .max ? .max : range.upperBound + 1)
        case let range as PartialRangeUpTo<Int>: return (nil, range.upperBound)
        default: return (nil, nil)
        }
    }
}

// Which part of a duration a piece of text is.
extension AttributeScopes.FoundationAttributes {
    @frozen public enum DurationFieldAttribute: CodableAttributedStringKey {
        public typealias Value = AttributeScopes.FoundationAttributes.EncoreFoundation16::DurationFieldAttribute.Field
        public static let name = "NSDurationField"
        public enum Field: Int, Codable, Sendable { case weeks, days, hours, minutes, seconds, milliseconds, microseconds, nanoseconds }
    }
    public var durationField: AttributeScopes.FoundationAttributes.EncoreFoundation16::DurationFieldAttribute { fatalError() }
}
typealias EncoreDurationField = AttributeScopes.FoundationAttributes.EncoreFoundation16::DurationFieldAttribute
extension AttributeContainer {
    static func encoreDuration(_ field: EncoreDurationField.Field?) -> AttributeContainer {
        var container = AttributeContainer()
        container[EncoreDurationField.self] = field
        return container
    }
}
