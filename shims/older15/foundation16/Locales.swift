// Locale's own functions of iOS 16, over Apple's component types and ICU.
import Foundation
internal import _FoundationICU

extension Double {
    init(encoreSeconds duration: Duration) {
        let parts = duration.components
        self = Double(parts.seconds) + Double(parts.attoseconds) / 1e18
    }
}
extension String {
    init?(encoreUTF16 units: UnsafePointer<UChar>?) {
        guard let units else { return nil }
        self.init(decodingCString: units, as: UTF16.self)
    }
    init?(encoreUTF16 units: UnsafePointer<UChar>?, count: Int) {
        guard let units else { return nil }
        self.init(utf16CodeUnits: units, count: count)
    }
}

extension Calendar.Identifier {
    static let legacyKeywordKey = ICULegacyKey("calendar")
    private static let names: [(Calendar.Identifier, String)] = [
        (.gregorian, "gregorian"), (.buddhist, "buddhist"), (.chinese, "chinese"), (.coptic, "coptic"), (.ethiopicAmeteMihret, "ethiopic"),
        (.ethiopicAmeteAlem, "ethiopic-amete-alem"), (.hebrew, "hebrew"), (.iso8601, "iso8601"), (.indian, "indian"), (.islamic, "islamic"),
        (.islamicCivil, "islamic-civil"), (.japanese, "japanese"), (.persian, "persian"), (.republicOfChina, "roc"),
        (.islamicTabular, "islamic-tbla"), (.islamicUmmAlQura, "islamic-umalqura")]
    var cldrIdentifier: String { Self.names.first { $0.0 == self }?.1 ?? "gregorian" }
    init?(identifierString: String) {
        guard let known = Self.names.first(where: { $0.1 == identifierString || $0.1 == "gregorian" && identifierString == "gregory" }) else { return nil }
        self = known.0
    }
}
extension TimeZone { static let legacyKeywordKey = ICULegacyKey("timezone") }

extension Locale {
    public enum IdentifierType: Sendable { case icu, bcp47, cldr }

    static func legacyKey(forKey key: String) -> ICULegacyKey? {
        let short = ["ca": "calendar", "co": "collation", "cu": "currency", "fw": "fw", "hc": "hours", "ms": "measure", "nu": "numbers", "rg": "rg", "sd": "sd", "tz": "timezone", "va": "va"]
        return ICULegacyKey(short[key] ?? key)
    }
    static func keywordValue(identifier: String, key: ICULegacyKey) -> String? { keywordValue(identifier: identifier, key: key.key) }
    static func keywordValue(identifier: String, key: String) -> String? {
        _withFixedCharBuffer(size: ULOC_KEYWORD_AND_VALUES_CAPACITY + 1) { uloc_getKeywordValue(identifier, key, $0, $1, &$2) }
    }

    // The user's settings are in the locale's identifier on iOS 15, or not to be had.
    var forceHourCycle: Locale.EncoreFoundation16::HourCycle? { nil }
    var forceMeasurementSystem: Locale.EncoreFoundation16::MeasurementSystem? { nil }
    var _calendarIdentifier: Calendar.Identifier { calendar.identifier }
    func forceFirstWeekday(_ calendar: Calendar.Identifier) -> Locale.EncoreFoundation16::Weekday? { nil }
    private var parts: Locale.EncoreFoundation16::Components { Locale.EncoreFoundation16::Components(identifier: identifier) }

    public init(components: Locale.EncoreFoundation16::Components) { self.init(identifier: components.icuIdentifier) }
    public init(languageCode: Locale.EncoreFoundation16::LanguageCode? = nil, script: Locale.EncoreFoundation16::Script? = nil, languageRegion: Locale.EncoreFoundation16::Region? = nil) {
        self.init(components: Locale.EncoreFoundation16::Components(languageCode: languageCode, script: script, languageRegion: languageRegion))
    }
    public init(languageComponents: Locale.EncoreFoundation16::Language.Components) {
        self.init(languageCode: languageComponents.languageCode, script: languageComponents.script, languageRegion: languageComponents.region)
    }
    public func identifier(_ type: Locale.EncoreFoundation16::IdentifierType) -> String {
        switch type {
        case .icu: return _withFixedCharBuffer { uloc_canonicalize(identifier, $0, $1, &$2) } ?? identifier
        case .bcp47: return _withFixedCharBuffer { uloc_toLanguageTag(identifier, $0, $1, 0, &$2) } ?? identifier.replacingOccurrences(of: "_", with: "-")
        case .cldr: return (_withFixedCharBuffer { uloc_toLanguageTag(identifier, $0, $1, 0, &$2) } ?? identifier).replacingOccurrences(of: "-", with: "_")
        }
    }
    public static func identifier(_ type: Locale.EncoreFoundation16::IdentifierType, from string: String) -> String { Locale(identifier: string).identifier(type) }

    public var language: Locale.EncoreFoundation16::Language { Locale.EncoreFoundation16::Language(identifier: identifier) }
    public var region: Locale.EncoreFoundation16::Region? {
        if let value = Self.keywordValue(identifier: identifier, key: Locale.EncoreFoundation16::Region.legacyKeywordKey), value.count > 2 {
            return Locale.EncoreFoundation16::Region(String(value.prefix(2)).uppercased())
        }
        return language.components.region
    }
    public var subdivision: Locale.EncoreFoundation16::Subdivision? { parts.subdivision }
    public var variant: Locale.EncoreFoundation16::Variant? { parts.variant }
    public var timeZone: TimeZone? { parts.timeZone }
    public var collation: Locale.EncoreFoundation16::Collation { parts.collation ?? Locale.EncoreFoundation16::Collation("standard") }
    public var currency: Locale.EncoreFoundation16::Currency? {
        if let known = parts.currency { return known }
        return currencyCode.map { Locale.EncoreFoundation16::Currency($0) }
    }
    public var numberingSystem: Locale.EncoreFoundation16::NumberingSystem {
        if let known = parts.numberingSystem { return known }
        var status = U_ZERO_ERROR
        guard let system = unumsys_open(identifier, &status), status.isSuccess, let name = unumsys_getName(system) else { return Locale.EncoreFoundation16::NumberingSystem("latn") }
        defer { unumsys_close(system) }
        return Locale.EncoreFoundation16::NumberingSystem(String(cString: name))
    }
    public var availableNumberingSystems: [Locale.EncoreFoundation16::NumberingSystem] {
        let own = numberingSystem, latin = Locale.EncoreFoundation16::NumberingSystem("latn")
        return own == latin ? [latin] : [own, latin]
    }
    public var measurementSystem: Locale.EncoreFoundation16::MeasurementSystem {
        if let known = parts.measurementSystem { return known }
        var status = U_ZERO_ERROR
        let system = ulocdata_getMeasurementSystem(identifier, &status)
        guard status.isSuccess else { return usesMetricSystem ? .metric : .us }
        return system == UMS_US ? .us : system == UMS_UK ? .uk : .metric
    }
    public var hourCycle: Locale.EncoreFoundation16::HourCycle {
        if let known = parts.hourCycle { return known }
        // What this locale, with the user's 24-hour setting, writes for "the hour".
        let pattern = DateFormatter.dateFormat(fromTemplate: "j", options: 0, locale: self) ?? "HH"
        var quoted = false
        for character in pattern {
            if character == "'" { quoted.toggle() }
            guard !quoted else { continue }
            switch character {
            case "H": return .zeroToTwentyThree
            case "h": return .oneToTwelve
            case "K": return .zeroToEleven
            case "k": return .oneToTwentyFour
            default: break
            }
        }
        return .zeroToTwentyThree
    }
    public var firstDayOfWeek: Locale.EncoreFoundation16::Weekday {
        if let known = parts.firstDayOfWeek { return known }
        var calendar = calendar
        calendar.locale = self
        return [.sunday, .monday, .tuesday, .wednesday, .thursday, .friday, .saturday][max(min(calendar.firstWeekday, 7), 1) - 1]
    }
}

extension Locale.EncoreFoundation16::Components: Codable {
    private enum Key: String, CodingKey {
        case languageComponents, calendar, collation, currency, numberingSystem, firstDayOfWeek, hourCycle, measurementSystem, region, subdivision, timeZone, variant
    }
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: Key.self)
        self.init()
        languageComponents = try c.decode(Locale.EncoreFoundation16::Language.Components.self, forKey: .languageComponents)
        calendar = try c.decodeIfPresent(String.self, forKey: .calendar).flatMap(Calendar.Identifier.init(identifierString:))
        collation = try c.decodeIfPresent(Locale.EncoreFoundation16::Collation.self, forKey: .collation)
        currency = try c.decodeIfPresent(Locale.EncoreFoundation16::Currency.self, forKey: .currency)
        numberingSystem = try c.decodeIfPresent(Locale.EncoreFoundation16::NumberingSystem.self, forKey: .numberingSystem)
        firstDayOfWeek = try c.decodeIfPresent(Locale.EncoreFoundation16::Weekday.self, forKey: .firstDayOfWeek)
        hourCycle = try c.decodeIfPresent(Locale.EncoreFoundation16::HourCycle.self, forKey: .hourCycle)
        measurementSystem = try c.decodeIfPresent(Locale.EncoreFoundation16::MeasurementSystem.self, forKey: .measurementSystem)
        region = try c.decodeIfPresent(Locale.EncoreFoundation16::Region.self, forKey: .region)
        subdivision = try c.decodeIfPresent(Locale.EncoreFoundation16::Subdivision.self, forKey: .subdivision)
        timeZone = try c.decodeIfPresent(TimeZone.self, forKey: .timeZone)
        variant = try c.decodeIfPresent(Locale.EncoreFoundation16::Variant.self, forKey: .variant)
    }
    public func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: Key.self)
        try c.encode(languageComponents, forKey: .languageComponents)
        try c.encodeIfPresent(calendar?.cldrIdentifier, forKey: .calendar)
        try c.encodeIfPresent(collation, forKey: .collation)
        try c.encodeIfPresent(currency, forKey: .currency)
        try c.encodeIfPresent(numberingSystem, forKey: .numberingSystem)
        try c.encodeIfPresent(firstDayOfWeek, forKey: .firstDayOfWeek)
        try c.encodeIfPresent(hourCycle, forKey: .hourCycle)
        try c.encodeIfPresent(measurementSystem, forKey: .measurementSystem)
        try c.encodeIfPresent(region, forKey: .region)
        try c.encodeIfPresent(subdivision, forKey: .subdivision)
        try c.encodeIfPresent(timeZone, forKey: .timeZone)
        try c.encodeIfPresent(variant, forKey: .variant)
    }
}
