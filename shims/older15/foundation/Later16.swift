// The smaller things that Foundation got with iOS 16 and that apps use.
import Foundation
import _StringProcessing

// MARK: - Reading and writing a URL as text

extension URL {
    public struct ParseStrategy: Codable, Hashable, Sendable, Foundation::ParseStrategy {
        var parts: [String: ComponentParseStrategy<String>]
        var portPart: ComponentParseStrategy<Int>
        public init(scheme: ComponentParseStrategy<String> = .required, user: ComponentParseStrategy<String> = .optional, password: ComponentParseStrategy<String> = .optional,
                    host: ComponentParseStrategy<String> = .required, port: ComponentParseStrategy<Int> = .optional, path: ComponentParseStrategy<String> = .optional,
                    query: ComponentParseStrategy<String> = .optional, fragment: ComponentParseStrategy<String> = .optional) {
            parts = ["scheme": scheme, "user": user, "password": password, "host": host, "path": path, "query": query, "fragment": fragment]
            portPart = port
        }
        func with(_ name: String, _ part: ComponentParseStrategy<String>) -> Self { var copy = self; copy.parts[name] = part; return copy }
        public func scheme(_ s: ComponentParseStrategy<String> = .required) -> Self { with("scheme", s) }
        public func user(_ s: ComponentParseStrategy<String> = .optional) -> Self { with("user", s) }
        public func password(_ s: ComponentParseStrategy<String> = .optional) -> Self { with("password", s) }
        public func host(_ s: ComponentParseStrategy<String> = .required) -> Self { with("host", s) }
        public func port(_ s: ComponentParseStrategy<Int> = .optional) -> Self { var copy = self; copy.portPart = s; return copy }
        public func path(_ s: ComponentParseStrategy<String> = .optional) -> Self { with("path", s) }
        public func query(_ s: ComponentParseStrategy<String> = .optional) -> Self { with("query", s) }
        public func fragment(_ s: ComponentParseStrategy<String> = .optional) -> Self { with("fragment", s) }

        public enum ComponentParseStrategy<Component: Codable & Hashable & Sendable>: Codable, Hashable, CustomStringConvertible, Sendable {
            case required, optional
            case defaultValue(Component)
            public var description: String {
                switch self {
                case .required: return "required"
                case .optional: return "optional"
                case .defaultValue(let value): return "default value: \(value)"
                }
            }
        }

        public func parse(_ value: String) throws -> URL {
            func wrong(_ what: String) -> CocoaError { CocoaError(.formatting, userInfo: [NSDebugDescriptionErrorKey: "Cannot parse \(value)\(what)."]) }
            let text = value.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty, var found = URLComponents(string: text) else { throw wrong("") }
            // "example.com/path" has its host in the path when there is no scheme.
            if found.scheme == nil, found.host == nil, case .defaultValue(let scheme)? = parts["scheme"], let again = URLComponents(string: scheme + "://" + text) { found = again }
            func fill(_ name: String, _ now: String?, _ set: (String) -> Void) throws {
                guard now?.isEmpty ?? true, let part = parts[name] else { return }
                switch part {
                case .required: throw wrong(", which has no \(name)")
                case .optional: break
                case .defaultValue(let value): set(value)
                }
            }
            try fill("scheme", found.scheme) { found.scheme = $0 }
            try fill("user", found.user) { found.user = $0 }
            try fill("password", found.password) { found.password = $0 }
            try fill("host", found.host) { found.host = $0 }
            try fill("path", found.path) { found.path = $0 }
            try fill("query", found.query) { found.query = $0 }
            try fill("fragment", found.fragment) { found.fragment = $0 }
            if found.port == nil {
                switch portPart {
                case .required: throw wrong(", which has no port")
                case .optional: break
                case .defaultValue(let value): found.port = value
                }
            }
            guard let url = found.url else { throw wrong("") }
            return url
        }
    }

    public struct FormatStyle: Codable, Hashable, Sendable, Foundation::ParseableFormatStyle {
        var parts: [Component: ComponentDisplayOption]
        var hostPart: HostDisplayOption
        public init(scheme: ComponentDisplayOption = .always, user: ComponentDisplayOption = .never, password: ComponentDisplayOption = .never, host: HostDisplayOption = .always,
                    port: ComponentDisplayOption = .omitIfHTTPFamily, path: ComponentDisplayOption = .always, query: ComponentDisplayOption = .never, fragment: ComponentDisplayOption = .never) {
            parts = [.scheme: scheme, .user: user, .password: password, .port: port, .path: path, .query: query, .fragment: fragment]
            hostPart = host
        }
        public enum Component: Int, Codable, Hashable, CustomStringConvertible, Sendable {
            case scheme, user, password, host, port, path, query, fragment
            public var description: String {
                switch self {
                case .scheme: return "scheme"
                case .user: return "user"
                case .password: return "password"
                case .host: return "host"
                case .port: return "port"
                case .path: return "path"
                case .query: return "query"
                case .fragment: return "fragment"
                }
            }
        }
        struct Condition: Codable, Hashable, Sendable {
            enum Kind: Int, Codable { case always, never, shownWhen, omittedWhen }
            var kind: Kind, component = Component.scheme, values = Set<String>()
            func shows(_ url: URLComponents) -> Bool {
                switch kind {
                case .always: return true
                case .never: return false
                case .shownWhen: return values.contains(FormatStyle.text(component, url) ?? "")
                case .omittedWhen: return !values.contains(FormatStyle.text(component, url) ?? "")
                }
            }
            var description: String {
                switch kind {
                case .always: return "always display"
                case .never: return "never display"
                case .shownWhen: return "display when \(component) matches \(values.sorted())"
                case .omittedWhen: return "omit when \(component) matches \(values.sorted())"
                }
            }
        }
        public struct ComponentDisplayOption: Codable, Hashable, CustomStringConvertible, Sendable {
            var condition: Condition
            public var description: String { condition.description }
            public static var always: ComponentDisplayOption { .init(condition: .init(kind: .always)) }
            public static var never: ComponentDisplayOption { .init(condition: .init(kind: .never)) }
            public static func displayWhen(_ component: Component, matches requirements: Set<String>) -> ComponentDisplayOption { .init(condition: .init(kind: .shownWhen, component: component, values: requirements)) }
            public static func omitWhen(_ component: Component, matches requirements: Set<String>) -> ComponentDisplayOption { .init(condition: .init(kind: .omittedWhen, component: component, values: requirements)) }
            public static var omitIfHTTPFamily: ComponentDisplayOption { omitWhen(.scheme, matches: ["http", "https"]) }
        }
        public struct HostDisplayOption: Codable, Hashable, CustomStringConvertible, Sendable {
            var condition: Condition
            var omitted: Set<String>?, several = false          // the subdomains left out, when the condition holds
            public var description: String { condition.description }
            public static var always: HostDisplayOption { .init(condition: .init(kind: .always)) }
            public static var never: HostDisplayOption { .init(condition: .init(kind: .never)) }
            public static func displayWhen(_ component: Component, matches requirements: Set<String>) -> HostDisplayOption { .init(condition: .init(kind: .shownWhen, component: component, values: requirements)) }
            public static func omitWhen(_ component: Component, matches requirements: Set<String>) -> HostDisplayOption { .init(condition: .init(kind: .omittedWhen, component: component, values: requirements)) }
            public static var omitIfHTTPFamily: HostDisplayOption { omitWhen(.scheme, matches: ["http", "https"]) }
            public static func omitSpecificSubdomains(_ subdomainsToOmit: Set<String> = Set(), includeMultiLevelSubdomains omitMultiLevelSubdomains: Bool = false) -> HostDisplayOption {
                .init(condition: .init(kind: .always), omitted: subdomainsToOmit, several: omitMultiLevelSubdomains)
            }
            public static func omitSpecificSubdomains(_ subdomainsToOmit: Set<String> = Set(), includeMultiLevelSubdomains omitMultiLevelSubdomains: Bool = false, when component: Component, matches requirements: Set<String>) -> HostDisplayOption {
                .init(condition: .init(kind: .shownWhen, component: component, values: requirements), omitted: subdomainsToOmit, several: omitMultiLevelSubdomains)
            }
            func text(_ url: URLComponents) -> String? {
                guard let host = url.host else { return nil }
                guard let omitted else { return condition.shows(url) ? host : nil }
                guard condition.shows(url) else { return host }
                var labels = host.split(separator: ".").map(String.init)
                while labels.count > 2, omitted.contains(labels[0]) || several && labels.count > 3 { labels.removeFirst(); if !several { break } }
                return labels.joined(separator: ".")
            }
        }
        static func text(_ component: Component, _ url: URLComponents) -> String? {
            switch component {
            case .scheme: return url.scheme
            case .user: return url.user
            case .password: return url.password
            case .host: return url.host
            case .port: return url.port.map(String.init)
            case .path: return url.path
            case .query: return url.query
            case .fragment: return url.fragment
            }
        }
        func with(_ component: Component, _ option: ComponentDisplayOption) -> Self { var copy = self; copy.parts[component] = option; return copy }
        public func scheme(_ s: ComponentDisplayOption = .always) -> Self { with(.scheme, s) }
        public func user(_ s: ComponentDisplayOption = .never) -> Self { with(.user, s) }
        public func password(_ s: ComponentDisplayOption = .never) -> Self { with(.password, s) }
        public func host(_ s: HostDisplayOption = .always) -> Self { var copy = self; copy.hostPart = s; return copy }
        public func port(_ s: ComponentDisplayOption = .omitIfHTTPFamily) -> Self { with(.port, s) }
        public func path(_ s: ComponentDisplayOption = .always) -> Self { with(.path, s) }
        public func query(_ s: ComponentDisplayOption = .never) -> Self { with(.query, s) }
        public func fragment(_ s: ComponentDisplayOption = .never) -> Self { with(.fragment, s) }
        public var parseStrategy: URL.EncoreFoundationSeam::ParseStrategy { .init() }
        public func format(_ value: URL) -> String {
            guard let url = URLComponents(url: value, resolvingAgainstBaseURL: true) else { return value.absoluteString }
            func shown(_ component: Component) -> String? { parts[component]?.condition.shows(url) ?? false ? FormatStyle.text(component, url) : nil }
            var result = ""
            let host = hostPart.text(url)
            if let scheme = shown(.scheme) { result += scheme + (url.host == nil ? ":" : "://") }
            if let user = shown(.user) { result += user + (shown(.password).map { ":" + $0 } ?? "") + "@" }
            result += host ?? ""
            if let port = shown(.port) { result += ":" + port }
            if let path = shown(.path) { result += path }
            if let query = shown(.query) { result += "?" + query }
            if let fragment = shown(.fragment) { result += "#" + fragment }
            return result
        }
    }

    public func formatted<F: Foundation::FormatStyle>(_ style: F) -> F.FormatOutput where F.FormatInput == URL { style.format(self) }
    public func formatted() -> String { URL.EncoreFoundationSeam::FormatStyle().format(self) }
    public init<T: Foundation::ParseStrategy>(_ value: T.ParseInput, strategy: T) throws where T.ParseOutput == URL { self = try strategy.parse(value) }
}
extension Foundation::ParseStrategy where Self == URL.EncoreFoundationSeam::ParseStrategy { public static var url: Self { .init() } }
extension Foundation::FormatStyle where Self == URL.EncoreFoundationSeam::FormatStyle { public static var url: Self { .init() } }
extension Foundation::ParseableFormatStyle where Self == URL.EncoreFoundationSeam::FormatStyle { public static var url: Self { .init() } }

// MARK: - Where in the Markdown a text was (iOS 15 does not say: the attribute is never there)

extension AttributedString {
    public struct MarkdownSourcePosition: Hashable, Codable, Sendable {
        public let startLine: Int, startColumn: Int, endLine: Int, endColumn: Int
        public init(startLine: Int, startColumn: Int, endLine: Int, endColumn: Int) {
            (self.startLine, self.startColumn, self.endLine, self.endColumn) = (startLine, startColumn, endLine, endColumn)
        }
    }
    public init(localized resource: LocalizedStringResource, options: AttributedString.LocalizationOptions) { self.init(String(localized: resource)) }
}
extension AttributedString.MarkdownParsingOptions {
    public init(allowsExtendedAttributes: Bool = false, interpretedSyntax: InterpretedSyntax = .full, failurePolicy: FailurePolicy = .throwError, languageCode: String? = nil,
                appliesSourcePositionAttributes: Bool) {
        self.init(allowsExtendedAttributes: allowsExtendedAttributes, interpretedSyntax: interpretedSyntax, failurePolicy: failurePolicy, languageCode: languageCode)
    }
    public var appliesSourcePositionAttributes: Bool { get { false } nonmutating set {} }
}
extension AttributeScopes.FoundationAttributes {
    @frozen public enum MarkdownSourcePositionAttribute: CodableAttributedStringKey {
        public static let name = "NSMarkdownSourcePosition"
        public typealias Value = AttributedString.EncoreFoundationSeam::MarkdownSourcePosition
    }
    public var markdownSourcePosition: AttributeScopes.FoundationAttributes.EncoreFoundationSeam::MarkdownSourcePositionAttribute { unsafeBitCast((), to: AttributeScopes.FoundationAttributes.EncoreFoundationSeam::MarkdownSourcePositionAttribute.self) }
}

// MARK: - Units and sizes

private let imperial: (Locale) -> Bool = { ["US", "LR", "MM"].contains($0.regionCode ?? "") }
private func unit(_ kind: Dimension.Type, _ locale: Locale) -> Dimension {
    let region = locale.regionCode ?? ""
    if kind == UnitTemperature.self { return ["US", "BS", "BZ", "KY", "PW", "FM", "MH", "LR"].contains(region) ? UnitTemperature.fahrenheit : UnitTemperature.celsius }
    if kind == UnitLength.self { return imperial(locale) ? UnitLength.miles : UnitLength.kilometers }
    if kind == UnitMass.self { return imperial(locale) ? UnitMass.pounds : UnitMass.kilograms }
    if kind == UnitSpeed.self { return imperial(locale) || region == "GB" ? UnitSpeed.milesPerHour : UnitSpeed.kilometersPerHour }
    if kind == UnitVolume.self { return imperial(locale) ? UnitVolume.gallons : UnitVolume.liters }
    return kind.baseUnit()
}
extension Dimension {
    @_silgen_name("$sSo11NSDimensionC10FoundationE9forLocaleAbC0D0V_tcfC")
    public class func encoreForLocale(_ locale: Locale) -> Dimension { unit(self, locale) }
}
extension UnitTemperature {
    @_silgen_name("$sSo17NSUnitTemperatureC10FoundationE9forLocale5usageAbC0E0V_AC26MeasurementFormatUnitUsageVyABGtcfC")
    public class func encoreForLocale(_ locale: Locale, usage: MeasurementFormatUnitUsage<UnitTemperature>) -> UnitTemperature { unit(self, locale) as! UnitTemperature }
}

extension Measurement.FormatStyle where UnitType == UnitInformationStorage {
    public struct ByteCount: Foundation::FormatStyle, Sendable {
        public typealias Style = ByteCountFormatStyle.Style
        public typealias Units = ByteCountFormatStyle.Units
        public var style: Style, allowedUnits: Units, spellsOutZero: Bool, includesActualByteCount: Bool, locale: Locale
        public init(style: Style, allowedUnits: Units, spellsOutZero: Bool, includesActualByteCount: Bool, locale: Locale) {
            (self.style, self.allowedUnits, self.spellsOutZero, self.includesActualByteCount, self.locale) = (style, allowedUnits, spellsOutZero, includesActualByteCount, locale)
        }
        public func format(_ value: Measurement<UnitInformationStorage>) -> String {
            let bytes = value.converted(to: .bytes).value
            return ByteCountFormatStyle(style: style, allowedUnits: allowedUnits, spellsOutZero: spellsOutZero, includesActualByteCount: includesActualByteCount, locale: locale)
                .format(Int64(exactly: bytes.rounded()) ?? (bytes > 0 ? .max : .min))
        }
        public func locale(_ locale: Locale) -> Self { var copy = self; copy.locale = locale; return copy }
    }
}
extension Foundation::FormatStyle where Self == Measurement<UnitInformationStorage>.FormatStyle.EncoreFoundationSeam::ByteCount {
    public static func byteCount(style: Self.Style, allowedUnits: Self.Units = .all, spellsOutZero: Bool = true, includesActualByteCount: Bool = false) -> Self {
        Self(style: style, allowedUnits: allowedUnits, spellsOutZero: spellsOutZero, includesActualByteCount: includesActualByteCount, locale: .autoupdatingCurrent)
    }
}
extension Foundation::FormatStyle where Self == Date.VerbatimFormatStyle {
    public static func verbatim(_ format: Date.FormatString, locale: Locale? = nil, timeZone: TimeZone, calendar: Calendar) -> Date.VerbatimFormatStyle {
        Date.VerbatimFormatStyle(format: format, locale: locale, timeZone: timeZone, calendar: calendar)
    }
}

// MARK: - Dates and numbers in a regular expression

extension RegexComponent where Self == Date.ISO8601FormatStyle {
    public static func iso8601WithTimeZone(includingFractionalSeconds: Bool = false, dateSeparator: Date.ISO8601FormatStyle.DateSeparator = .dash, dateTimeSeparator: Date.ISO8601FormatStyle.DateTimeSeparator = .standard,
                                           timeSeparator: Date.ISO8601FormatStyle.TimeSeparator = .colon, timeZoneSeparator: Date.ISO8601FormatStyle.TimeZoneSeparator = .omitted) -> Date.ISO8601FormatStyle {
        Date.ISO8601FormatStyle(dateSeparator: dateSeparator, dateTimeSeparator: dateTimeSeparator, timeZoneSeparator: timeZoneSeparator, timeZone: TimeZone(secondsFromGMT: 0)!)
            .year().month().day().timeZone(separator: timeZoneSeparator).time(includingFractionalSeconds: includingFractionalSeconds).timeSeparator(timeSeparator)
    }
}
extension RegexComponent where Self == Decimal.FormatStyle.Currency {
    public static func localizedCurrency(code: Locale.Currency, locale: Locale) -> Decimal.FormatStyle.Currency { Decimal.FormatStyle.Currency(code: code.identifier, locale: locale) }
}
extension RegexComponent where Self == Decimal.FormatStyle {
    public static func localizedDecimal(locale: Locale) -> Decimal.FormatStyle { Decimal.FormatStyle(locale: locale) }
}
