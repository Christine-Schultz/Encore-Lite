// Minimal _StringProcessing (Regex) for iOS 15.6.
// Apps built for iOS 16+ call these symbols; matching uses Foundation's ICU engine.
import Foundation

public protocol RegexComponent<RegexOutput> {
    associatedtype RegexOutput
    var regex: Regex<Self.RegexOutput> { get }
}

public struct AnyRegexOutput {
    internal var _storage: UInt8 = 0
    public init() {}
}

@usableFromInline internal func _encoreRegexBody(_ raw: String) -> String {
    if raw.hasPrefix("#/") && raw.hasSuffix("/#") {
        return String(raw.dropFirst(2).dropLast(2))
    }
    if raw.count >= 2 && raw.first == "/" && raw.last == "/" {
        return String(raw.dropFirst().dropLast())
    }
    return raw
}

public struct Regex<Output>: RegexComponent {
    @usableFromInline internal var _pattern: String

    @usableFromInline internal init(_regexString pattern: String) {
        self._pattern = _encoreRegexBody(pattern)
    }

    @usableFromInline internal init(_regexString pattern: String, version: Int) {
        self._pattern = _encoreRegexBody(pattern)
    }

    public typealias RegexOutput = Output

    public var regex: Regex<Output> { self }

    @dynamicMemberLookup
    public struct Match {
        @usableFromInline internal let _range: Range<String.Index>
        @usableFromInline internal let _output: Output

        @usableFromInline internal init(range: Range<String.Index>, output: Output) {
            self._range = range
            self._output = output
        }

        public var range: Range<String.Index> { _range }
        public var output: Output { _output }
    }

    @usableFromInline internal func _buildOutput(full: Substring, captures: [Substring?]) -> Output {
        let type = ObjectIdentifier(Output.self)
        if type == ObjectIdentifier(Substring.self) {
            return unsafeBitCast(full, to: Output.self)
        }
        if type == ObjectIdentifier((Substring, Substring).self) {
            let value: (Substring, Substring) = (full, captures.first.flatMap { $0 } ?? "")
            return unsafeBitCast(value, to: Output.self)
        }
        if type == ObjectIdentifier((Substring, Substring?).self) {
            let value: (Substring, Substring?) = (full, captures.first ?? nil)
            return unsafeBitCast(value, to: Output.self)
        }
        if type == ObjectIdentifier((Substring, Substring, Substring?).self) {
            let value: (Substring, Substring, Substring?) =
                (full, captures.count > 0 ? (captures[0] ?? "") : "", captures.count > 1 ? captures[1] : nil)
            return unsafeBitCast(value, to: Output.self)
        }
        if type == ObjectIdentifier((Substring, Substring, Substring?, Substring?).self) {
            let value: (Substring, Substring, Substring?, Substring?) =
                (full,
                 captures.count > 0 ? (captures[0] ?? "") : "",
                 captures.count > 1 ? captures[1] : nil,
                 captures.count > 2 ? captures[2] : nil)
            return unsafeBitCast(value, to: Output.self)
        }
        if type == ObjectIdentifier((Substring, type: Substring, tier: Substring, term: Substring?).self) {
            let value: (Substring, type: Substring, tier: Substring, term: Substring?) =
                (full,
                 captures.count > 0 ? (captures[0] ?? "") : "",
                 captures.count > 1 ? (captures[1] ?? "") : "",
                 captures.count > 2 ? captures[2] : nil)
            return unsafeBitCast(value, to: Output.self)
        }
        if type == ObjectIdentifier(AnyRegexOutput.self) {
            return unsafeBitCast(AnyRegexOutput(), to: Output.self)
        }
        // Unknown capture shape: preserve the whole match when its layout allows it.
        return unsafeBitCast(full, to: Output.self)
    }

    @usableFromInline internal func _match<S: StringProtocol>(in string: S, whole: Bool) throws -> Match? {
        let source = String(string)
        let expression = try NSRegularExpression(pattern: _pattern, options: [])
        let fullRange = NSRange(location: 0, length: source.utf16.count)
        guard let result = expression.firstMatch(in: source, options: [], range: fullRange) else { return nil }
        let matched = result.range(at: 0)
        if whole && (matched.location != 0 || matched.length != fullRange.length) { return nil }
        guard let range = Range(matched, in: string) else { return nil }
        let full = Substring(string[range])
        var captures: [Substring?] = []
        if result.numberOfRanges > 1 {
            captures.reserveCapacity(result.numberOfRanges - 1)
            for index in 1..<result.numberOfRanges {
                let nsRange = result.range(at: index)
                if nsRange.location == NSNotFound {
                    captures.append(nil)
                } else if let captureRange = Range(nsRange, in: string) {
                    captures.append(Substring(string[captureRange]))
                } else {
                    captures.append(nil)
                }
            }
        }
        return Match(range: range, output: _buildOutput(full: full, captures: captures))
    }

    public func wholeMatch(in string: String) throws -> Match? {
        try _match(in: string, whole: true)
    }

    public func wholeMatch(in string: Substring) throws -> Match? {
        try _match(in: string, whole: true)
    }

    public func firstMatch(in string: String) throws -> Match? {
        try _match(in: string, whole: false)
    }

    public func firstMatch(in string: Substring) throws -> Match? {
        try _match(in: string, whole: false)
    }

    public func prefixMatch(in string: String) throws -> Match? {
        try _prefixMatch(in: string)
    }

    public func prefixMatch(in string: Substring) throws -> Match? {
        try _prefixMatch(in: string)
    }

    @usableFromInline internal func _prefixMatch<S: StringProtocol>(in string: S) throws -> Match? {
        guard let match = try _match(in: string, whole: false) else { return nil }
        return match.range.lowerBound == string.startIndex ? match : nil
    }
}

extension Regex.Match {
    public subscript<T>(dynamicMember keyPath: KeyPath<Output, T>) -> T {
        output[keyPath: keyPath]
    }
}

extension Regex where Output == AnyRegexOutput {
    public init(_ pattern: String) throws {
        let body = _encoreRegexBody(pattern)
        _ = try NSRegularExpression(pattern: body, options: [])
        self._pattern = body
    }
}

extension Regex {
    public init(_ pattern: String, as outputType: Output.Type = Output.self) throws {
        let body = _encoreRegexBody(pattern)
        _ = try NSRegularExpression(pattern: body, options: [])
        self._pattern = body
    }

    public init(verbatim verbatimString: String) {
        self._pattern = NSRegularExpression.escapedPattern(for: verbatimString)
    }
}

extension BidirectionalCollection where SubSequence == Substring {
    public func wholeMatch<R: RegexComponent>(of regex: R) -> Regex<R.RegexOutput>.Match? {
        try? regex.regex.wholeMatch(in: self[...])
    }

    public func contains<R: RegexComponent>(_ regex: R) -> Bool {
        (try? regex.regex.firstMatch(in: self[...])) != nil
    }
}

extension Collection {
    public func trimmingPrefix(while predicate: (Element) throws -> Bool) rethrows -> SubSequence {
        var index = startIndex
        while index != endIndex {
            if try !predicate(self[index]) { break }
            index = self.index(after: index)
        }
        return self[index...]
    }
}

extension Collection where Element: Equatable {
    @_disfavoredOverload
    public func split<C: Collection>(separator: C, maxSplits: Int = Int.max,
                                     omittingEmptySubsequences: Bool = true) -> [SubSequence]
        where C.Element == Element {
        var pieces: [SubSequence] = []
        var pieceStart = startIndex
        var index = startIndex
        var splits = 0
        func emit(_ end: Index) {
            let piece = self[pieceStart..<end]
            if !piece.isEmpty || !omittingEmptySubsequences { pieces.append(piece) }
        }
        while index != endIndex && splits < maxSplits {
            var matchEnd = index
            var sepIndex = separator.startIndex
            var matched = true
            var cursor = index
            while sepIndex != separator.endIndex {
                if cursor == endIndex || self[cursor] != separator[sepIndex] { matched = false; break }
                cursor = self.index(after: cursor)
                sepIndex = separator.index(after: sepIndex)
            }
            if matched {
                matchEnd = cursor
                emit(index)
                pieceStart = matchEnd
                splits += 1
                index = matchEnd
                // consume one separator element? no: matchEnd already after separator
                continue
            }
            index = self.index(after: index)
        }
        emit(endIndex)
        return pieces
    }
}
