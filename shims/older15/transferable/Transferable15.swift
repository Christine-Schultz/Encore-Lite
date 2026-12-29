// CoreTransferable (iOS 16) for iOS 15: how a value is given to and taken from other apps. Module CoreTransferable (module-abi-name).
import Combine
import Foundation
import UniformTypeIdentifiers

@preconcurrency public protocol Transferable: Sendable {
    associatedtype Representation: TransferRepresentation
    @TransferRepresentationBuilder<Self> static var transferRepresentation: Representation { get }
}
public protocol TransferRepresentation<Item>: Sendable {
    associatedtype Item: Transferable
    associatedtype Body: TransferRepresentation
    @TransferRepresentationBuilder<Item> var body: Body { get }
}
extension Never: Transferable, TransferRepresentation {
    public typealias Item = Never
    public typealias Body = Never
    public typealias Representation = Never
    public var body: Never { fatalError() }
    public static var transferRepresentation: Never { fatalError() }
}
extension TransferRepresentation where Body == Never { public var body: Never { fatalError() } }

// MARK: - One way to write or read an item

enum EncorePayload { case data(Data), file(URL)
    func data() throws -> Data { switch self { case .data(let d): return d; case .file(let u): return try Data(contentsOf: u) } }
    func file(_ type: UTType, _ name: String?) throws -> URL {
        switch self {
        case .file(let url): return url
        case .data(let data):
            let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let url = folder.appendingPathComponent(name ?? "Item." + (type.preferredFilenameExtension ?? "data"))
            try data.write(to: url)
            return url
        }
    }
}
struct EncoreWay<Item>: @unchecked Sendable {
    var type: UTType
    var export: ((Item) async throws -> EncorePayload)?
    var take: ((EncorePayload) async throws -> Item)?
    var name: ((Item) -> String?)?
    var allowed: ((Item) -> Bool)?
}
protocol EncoreWays { func ways<I>(_ type: I.Type) -> [EncoreWay<I>] }
private func same<A, B>(_ ways: [EncoreWay<A>], _ type: B.Type) -> [EncoreWay<B>] { (ways as Any) as? [EncoreWay<B>] ?? [] }

func encoreWays<R: TransferRepresentation, I>(_ representation: R, _ type: I.Type) -> [EncoreWay<I>] {
    if let known = representation as? any EncoreWays { return known.ways(type) }
    return R.Body.self == Never.self ? [] : encoreWays(representation.body, type)
}
func encoreWays<T: Transferable>(_ type: T.Type) -> [EncoreWay<T>] { encoreWays(T.transferRepresentation, type) }

public enum EncoreTransferError: Error { case noRepresentation }

// MARK: - The kinds of representations

public struct DataRepresentation<Item: Transferable>: TransferRepresentation, EncoreWays {
    public typealias Body = Never
    let way: EncoreWay<Item>
    public init(contentType: UTType, exporting: @escaping @Sendable (Item) async throws -> Data, importing: @escaping @Sendable (Data) async throws -> Item) {
        way = EncoreWay(type: contentType, export: { .data(try await exporting($0)) }, take: { try await importing($0.data()) })
    }
    public init(exportedContentType: UTType, exporting: @escaping @Sendable (Item) async throws -> Data) { way = EncoreWay(type: exportedContentType, export: { .data(try await exporting($0)) }) }
    public init(importedContentType: UTType, importing: @escaping @Sendable (Data) async throws -> Item) { way = EncoreWay(type: importedContentType, take: { try await importing($0.data()) }) }
    func ways<I>(_ type: I.Type) -> [EncoreWay<I>] { same([way], type) }
}
public struct SentTransferredFile: Sendable {
    public let file: URL
    public let allowAccessingOriginalFile: Bool
    public init(_ file: URL, allowAccessingOriginalFile: Bool = false) { (self.file, self.allowAccessingOriginalFile) = (file, allowAccessingOriginalFile) }
}
public struct ReceivedTransferredFile: Sendable {
    public let file: URL
    public let isOriginalFile: Bool
}
public struct FileRepresentation<Item: Transferable>: TransferRepresentation, EncoreWays {
    public typealias Body = Never
    let way: EncoreWay<Item>
    public init(contentType: UTType, shouldAttemptToOpenInPlace: Bool = false, exporting: @escaping @Sendable (Item) async throws -> SentTransferredFile,
                importing: @escaping @Sendable (ReceivedTransferredFile) async throws -> Item) {
        way = EncoreWay(type: contentType, export: { .file(try await exporting($0).file) }, take: { try await importing(ReceivedTransferredFile(file: $0.file(contentType, nil), isOriginalFile: false)) })
    }
    public init(exportedContentType: UTType, shouldAllowToOpenInPlace: Bool = false, exporting: @escaping @Sendable (Item) async throws -> SentTransferredFile) {
        way = EncoreWay(type: exportedContentType, export: { .file(try await exporting($0).file) })
    }
    public init(importedContentType: UTType, shouldAttemptToOpenInPlace: Bool = false, importing: @escaping @Sendable (ReceivedTransferredFile) async throws -> Item) {
        way = EncoreWay(type: importedContentType, take: { try await importing(ReceivedTransferredFile(file: $0.file(importedContentType, nil), isOriginalFile: false)) })
    }
    func ways<I>(_ type: I.Type) -> [EncoreWay<I>] { same([way], type) }
}
@preconcurrency public struct CodableRepresentation<Item, Encoder, Decoder>: TransferRepresentation, Sendable, EncoreWays
    where Item: Transferable, Item: Decodable, Item: Encodable, Encoder: TopLevelEncoder, Encoder: Sendable, Decoder: TopLevelDecoder, Decoder: Sendable, Encoder.Output == Data, Decoder.Input == Data {
    public typealias Body = Never
    let way: EncoreWay<Item>
    public init(for itemType: Item.Type = Item.self, contentType: UTType) where Encoder == JSONEncoder, Decoder == JSONDecoder {
        self.init(for: itemType, contentType: contentType, encoder: JSONEncoder(), decoder: JSONDecoder())
    }
    public init(for itemType: Item.Type = Item.self, contentType: UTType, encoder: Encoder, decoder: Decoder) {
        way = EncoreWay(type: contentType, export: { .data(try encoder.encode($0)) }, take: { try decoder.decode(Item.self, from: $0.data()) })
    }
    func ways<I>(_ type: I.Type) -> [EncoreWay<I>] { same([way], type) }
}
public struct ProxyRepresentation<Item: Transferable, ProxyRepresentation: Transferable>: TransferRepresentation, EncoreWays {
    public typealias Body = Never
    typealias Proxy = ProxyRepresentation
    let give: (@Sendable (Item) async throws -> Proxy)?
    let take: (@Sendable (Proxy) async throws -> Item)?
    public init(importing: @escaping @Sendable (ProxyRepresentation) throws -> Item) { (give, take) = (nil, { try importing($0) }) }
    public init(importing: @escaping @Sendable (ProxyRepresentation) async throws -> Item) { (give, take) = (nil, importing) }
    public init(exporting: @escaping @Sendable (Item) throws -> ProxyRepresentation) { (give, take) = ({ try exporting($0) }, nil) }
    public init(exporting: @escaping @Sendable (Item) async throws -> ProxyRepresentation) { (give, take) = (exporting, nil) }
    public init(exporting: @escaping @Sendable (Item) throws -> ProxyRepresentation, importing: @escaping @Sendable (ProxyRepresentation) throws -> Item) {
        (give, take) = ({ try exporting($0) }, { try importing($0) })
    }
    public init(exporting: @escaping @Sendable (Item) async throws -> ProxyRepresentation, importing: @escaping @Sendable (ProxyRepresentation) async throws -> Item) { (give, take) = (exporting, importing) }
    public init(exporting: @escaping @Sendable (Item) throws -> ProxyRepresentation, importing: @escaping @Sendable (ProxyRepresentation) async throws -> Item) { (give, take) = ({ try exporting($0) }, importing) }
    func ways<I>(_ type: I.Type) -> [EncoreWay<I>] {
        let (give, take) = (give, take)
        let own: [EncoreWay<Item>] = encoreWays(Proxy.self).map { way in
            var result = EncoreWay<Item>(type: way.type)
            if let give, let export = way.export { result.export = { try await export(give($0)) } }
            if let take, let read = way.take { result.take = { try await take(read($0)) } }
            return result
        }
        return same(own.filter { $0.export != nil || $0.take != nil }, type)
    }
}
public struct TupleTransferRepresentation<Item: Transferable, Value: Sendable>: TransferRepresentation, EncoreWays {
    public typealias Body = Never
    @usableFromInline var value: Value
    @usableFromInline init(_ value: Value) { self.value = value }
    func ways<I>(_ type: I.Type) -> [EncoreWay<I>] {
        Mirror(reflecting: value).children.flatMap { child -> [EncoreWay<I>] in (child.value as? any TransferRepresentation).map { encoreWays($0, type) } ?? [] }
    }
}
struct EncoreChanged<Base: TransferRepresentation>: TransferRepresentation, EncoreWays {
    typealias Item = Base.Item
    typealias Body = Never
    let base: Base
    nonisolated(unsafe) var name: ((Item) -> String?)?
    func ways<I>(_ type: I.Type) -> [EncoreWay<I>] { same(encoreWays(base, Item.self).map { var way = $0; way.name = name ?? way.name; return way }, type) }
}
public struct _ConditionalTransferRepresentation<Base: TransferRepresentation>: TransferRepresentation, EncoreWays {
    public typealias Item = Base.Item
    public typealias Body = Never
    let base: Base
    let condition: @Sendable (Item) -> Bool
    func ways<I>(_ type: I.Type) -> [EncoreWay<I>] { same(encoreWays(base, Item.self).map { var way = $0; way.allowed = condition; return way }, type) }
}
public struct TransferRepresentationVisibility: Sendable, Equatable {
    let kind: UInt8
    public static let all = Self(kind: 0), team = Self(kind: 1), group = Self(kind: 2), ownProcess = Self(kind: 3)
}
extension TransferRepresentation {
    public func exportingCondition(_ condition: @escaping @Sendable (Item) -> Bool) -> _ConditionalTransferRepresentation<Self> { _ConditionalTransferRepresentation(base: self, condition: condition) }
    public func suggestedFileName(_ fileName: String) -> some TransferRepresentation<Item> { EncoreChanged(base: self, name: { _ in fileName }) }
    public func suggestedFileName(_ fileName: @escaping @Sendable (Item) -> String?) -> some TransferRepresentation<Item> { EncoreChanged(base: self, name: fileName) }
    public func visibility(_ visibility: TransferRepresentationVisibility) -> some TransferRepresentation<Item> { EncoreChanged(base: self, name: nil) }
}
@resultBuilder public struct TransferRepresentationBuilder<Item: Transferable> {
    public static func buildExpression<Encoder, Decoder>(_ content: CodableRepresentation<Item, Encoder, Decoder>) -> CodableRepresentation<Item, Encoder, Decoder> { content }
    @_alwaysEmitIntoClient public static func buildExpression<R: TransferRepresentation>(_ content: R) -> R where Item == R.Item { content }
    @_alwaysEmitIntoClient public static func buildBlock<Content: TransferRepresentation>(_ content: Content) -> Content where Item == Content.Item { content }
}

// MARK: - What the system's own types are

extension Data: Transferable { public static var transferRepresentation: some TransferRepresentation { DataRepresentation<Data>(contentType: .data, exporting: { $0 }, importing: { $0 }) } }
extension String: Transferable {
    public static var transferRepresentation: some TransferRepresentation { DataRepresentation<String>(contentType: .utf8PlainText, exporting: { Data($0.utf8) }, importing: { String(decoding: $0, as: UTF8.self) }) }
}
extension AttributedString: Transferable {
    public static var transferRepresentation: some TransferRepresentation { ProxyRepresentation<AttributedString, String>(exporting: { String($0.characters) }, importing: { AttributedString($0) }) }
}
extension URL: Transferable {
    public static var transferRepresentation: some TransferRepresentation {
        DataRepresentation<URL>(contentType: .url, exporting: { $0.dataRepresentation }, importing: { data in
            guard let url = URL(dataRepresentation: data, relativeTo: nil) else { throw EncoreTransferError.noRepresentation }
            return url
        })
    }
}

// MARK: - Giving and taking

extension Transferable {
    public static func exportedContentTypes(visibility: TransferRepresentationVisibility = .all) -> [UTType] { encoreWays(Self.self).filter { $0.export != nil }.map(\.type) }
    public static func importedContentTypes() -> [UTType] { encoreWays(Self.self).filter { $0.take != nil }.map(\.type) }
    public func exportedContentTypes(_ visibility: TransferRepresentationVisibility = .all) -> [UTType] { encoreWays(Self.self).filter { $0.export != nil && $0.allowed?(self) != false }.map(\.type) }
    public func importedContentTypes() -> [UTType] { Self.importedContentTypes() }
    public var suggestedFilename: String? { encoreWays(Self.self).lazy.compactMap { $0.name?(self) }.first }

    private func payload(_ type: UTType?) async throws -> (EncorePayload, EncoreWay<Self>) {
        let ways = encoreWays(Self.self).filter { $0.export != nil && $0.allowed?(self) != false }
        guard let way = ways.first(where: { type == nil || $0.type == type }) ?? ways.first(where: { $0.type.conforms(to: type!) }), let export = way.export else { throw EncoreTransferError.noRepresentation }
        return (try await export(self), way)
    }
    public func exported(as contentType: UTType?) async throws -> Data { try await payload(contentType).0.data() }
    public func export(to destinationDirectory: URL, contentType: UTType?) async throws -> URL {
        let (payload, way) = try await payload(contentType), source = try payload.file(way.type, way.name?(self))
        let target = destinationDirectory.appendingPathComponent(way.name?(self) ?? source.lastPathComponent)
        try FileManager.default.copyItem(at: source, to: target)
        return target
    }
    public func withExportedFile<Result>(contentType: UTType?, fileHandler: (URL) async throws -> Result) async throws -> Result {
        let (payload, way) = try await payload(contentType)
        return try await fileHandler(payload.file(way.type, way.name?(self)))
    }
    private static func made(_ payload: EncorePayload, _ type: UTType?) async throws -> Self {
        let ways = encoreWays(Self.self).filter { $0.take != nil }
        guard let way = ways.first(where: { type == nil || $0.type == type || type!.conforms(to: $0.type) }) ?? ways.first, let take = way.take else { throw EncoreTransferError.noRepresentation }
        return try await take(payload)
    }
    public init(importing data: Data, contentType: UTType?) async throws { self = try await Self.made(.data(data), contentType) }
    public init(importing file: URL, contentType: UTType?) async throws { self = try await Self.made(.file(file), contentType) }
}
extension NSItemProvider {
    public func register<T: Transferable>(_ transferable: @autoclosure @escaping @Sendable () -> T) {
        for way in encoreWays(T.self) where way.export != nil {
            registerDataRepresentation(forTypeIdentifier: way.type.identifier, visibility: .all) { done in
                Task { do { done(try await way.export!(transferable()).data(), nil) } catch { done(nil, error) } }
                return nil
            }
        }
    }
    public func loadTransferable<T: Transferable>(type transferableType: T.Type, completionHandler: @escaping @Sendable (Result<T, any Error>) -> Void) -> Progress {
        let ways = encoreWays(T.self).filter { $0.take != nil }
        for way in ways {
            guard let offered = registeredTypeIdentifiers.first(where: { UTType($0)?.conforms(to: way.type) == true }) else { continue }
            return loadFileRepresentation(forTypeIdentifier: offered) { url, error in
                guard let url else { return completionHandler(.failure(error ?? EncoreTransferError.noRepresentation)) }
                // The file is gone when this returns.
                let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true), kept = folder.appendingPathComponent(url.lastPathComponent)
                do {
                    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                    try FileManager.default.copyItem(at: url, to: kept)
                } catch { return completionHandler(.failure(error)) }
                Task { do { completionHandler(.success(try await way.take!(.file(kept)))) } catch { completionHandler(.failure(error)) } }
            }
        }
        completionHandler(.failure(EncoreTransferError.noRepresentation))
        return Progress()
    }
}
