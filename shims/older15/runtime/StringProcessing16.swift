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
            return full as! Output
        }
        if type == ObjectIdentifier(AnyRegexOutput.self) {
            return AnyRegexOutput() as! Output
        }
        let meta = unsafeBitCast(Output.self, to: UnsafeRawPointer.self)
        guard meta.load(as: UInt.self) == 0x301 else {
            return full as! Output
        }
        let count = meta.load(fromByteOffset: 8, as: Int.self)
        let substringMeta = unsafeBitCast(Substring.self, to: UnsafeRawPointer.self)
        let optionalSubstringMeta = unsafeBitCast(Optional<Substring>.self, to: UnsafeRawPointer.self)
        var elementTypes: [UnsafeRawPointer] = []
        var offsets: [Int] = []
        elementTypes.reserveCapacity(count)
        offsets.reserveCapacity(count)
        for index in 0..<count {
            let elementType = meta.load(fromByteOffset: 24 + index * 16, as: UnsafeRawPointer.self)
            guard elementType == substringMeta || elementType == optionalSubstringMeta else {
                return full as! Output
            }
            elementTypes.append(elementType)
            offsets.append(meta.load(fromByteOffset: 32 + index * 16, as: Int.self))
        }
        let dst = UnsafeMutablePointer<Output>.allocate(capacity: 1)
        let raw = UnsafeMutableRawPointer(dst)
        let empty = full[full.startIndex..<full.startIndex]
        for index in 0..<count {
            let capture: Substring? = index == 0 ? full : (index - 1 < captures.count ? captures[index - 1] : nil)
            let slot = raw.advanced(by: offsets[index])
            if elementTypes[index] == substringMeta {
                slot.assumingMemoryBound(to: Substring.self).initialize(to: capture ?? empty)
            } else {
                slot.assumingMemoryBound(to: Substring?.self).initialize(to: capture)
            }
        }
        return dst.move()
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
        _ = try NSRegularExpression(pattern: pattern, options: [])
        self._pattern = pattern
    }
}

extension Regex {
    public init(_ pattern: String, as outputType: Output.Type = Output.self) throws {
        _ = try NSRegularExpression(pattern: pattern, options: [])
        self._pattern = pattern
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
