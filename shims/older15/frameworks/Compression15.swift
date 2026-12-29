// Swift's layer over libcompression with the kinds that iOS 16 added to it. The C library of iOS 15 knows Brotli itself. A new case cannot
// be added to a type that is there, so apps get this whole layer (shims/mobile/forced.txt).
import Compression
import Foundation

public enum Algorithm: CaseIterable, RawRepresentable, Hashable {
    case lzfse, zlib, lz4, lzma, lzbitmap, brotli
    public init?(rawValue: compression_algorithm) {
        guard let found = Algorithm.allCases.first(where: { $0.number == rawValue.rawValue }) else { return nil }
        self = found
    }
    var number: UInt32 {
        switch self {
        case .lzfse: return 0x801
        case .zlib: return 0x205
        case .lz4: return 0x100
        case .lzma: return 0x306
        case .lzbitmap: return 0x702
        case .brotli: return 0xb02
        }
    }
    public var rawValue: compression_algorithm { compression_algorithm(number) }
}
public enum FilterOperation: RawRepresentable, Hashable {
    case compress, decompress
    public init?(rawValue: compression_stream_operation) {
        switch rawValue {
        case COMPRESSION_STREAM_ENCODE: self = .compress
        case COMPRESSION_STREAM_DECODE: self = .decompress
        default: return nil
        }
    }
    public var rawValue: compression_stream_operation {        // no ==, which asks for this
        switch self { case .compress: return COMPRESSION_STREAM_ENCODE; case .decompress: return COMPRESSION_STREAM_DECODE }
    }
}
public enum FilterError: Error, Hashable { case invalidState, invalidData }

// One run of the C library's stream: what goes in, and what comes out so far.
private final class Stream {
    private var stream: compression_stream
    private let buffer: UnsafeMutablePointer<UInt8>, capacity: Int
    private(set) var ended = false
    init(_ operation: FilterOperation, _ algorithm: Algorithm, _ capacity: Int) throws {
        self.capacity = max(capacity, 1)
        buffer = .allocate(capacity: self.capacity)
        stream = compression_stream(dst_ptr: buffer, dst_size: 0, src_ptr: UnsafePointer(buffer), src_size: 0, state: nil)
        guard compression_stream_init(&stream, operation.rawValue, algorithm.rawValue) == COMPRESSION_STATUS_OK else { throw FilterError.invalidState }
    }
    deinit {
        if stream.state != nil { compression_stream_destroy(&stream) }
        buffer.deallocate()
    }
    /// All that comes out for `data`; `last` ends the stream.
    func take(_ data: Data, last: Bool) throws -> Data {
        guard !ended else { throw FilterError.invalidState }
        var out = Data()
        try data.withUnsafeBytes { (bytes: UnsafeRawBufferPointer) in
            stream.src_ptr = bytes.bindMemory(to: UInt8.self).baseAddress ?? UnsafePointer(buffer)
            stream.src_size = bytes.count
            while true {
                stream.dst_ptr = buffer
                stream.dst_size = capacity
                let status = compression_stream_process(&stream, last ? Int32(COMPRESSION_STREAM_FINALIZE.rawValue) : 0)
                let made = capacity - stream.dst_size
                out.append(buffer, count: made)
                if status == COMPRESSION_STATUS_END { ended = true; return }
                guard status == COMPRESSION_STATUS_OK else { throw FilterError.invalidData }
                if stream.src_size == 0, stream.dst_size > 0, !last || made == 0 { break }
            }
        }
        return out
    }
}

public class OutputFilter {
    private var stream: Stream?
    private let writeFunc: (Data?) throws -> Void
    public init(_ operation: FilterOperation, using algorithm: Algorithm, bufferCapacity: Int = 65536, writingTo writeFunc: @escaping (Data?) throws -> Void) throws {
        self.writeFunc = writeFunc
        stream = try Stream(operation, algorithm, bufferCapacity)
    }
    public func write<D: DataProtocol>(_ data: D?) throws {
        guard let data, !data.isEmpty else { return try finalize() }
        guard let stream else { throw FilterError.invalidState }
        let out = try stream.take(Data(data), last: false)
        if !out.isEmpty { try writeFunc(out) }
    }
    public func finalize() throws {
        guard let stream else { return }
        self.stream = nil
        if !stream.ended {
            let out = try stream.take(Data(), last: true)
            if !out.isEmpty { try writeFunc(out) }
            guard stream.ended else { throw FilterError.invalidData }
        }
        try writeFunc(nil)
    }
    deinit { try? finalize() }
}

public class InputFilter<D: DataProtocol> {
    private var stream: Stream?
    private let readFunc: (Int) throws -> D?, capacity: Int
    private var ready = Data()
    public init(_ operation: FilterOperation, using algorithm: Algorithm, bufferCapacity: Int = 65536, readingFrom readFunc: @escaping (Int) throws -> D?) throws {
        (self.readFunc, capacity) = (readFunc, max(bufferCapacity, 1))
        stream = try Stream(operation, algorithm, bufferCapacity)
    }
    public func readData(ofLength count: Int) throws -> Data? {
        precondition(count > 0, "number of bytes to read can't be 0")
        while ready.count < count, let stream {
            let more = try readFunc(capacity).map { Data($0) } ?? Data()
            ready.append(try stream.take(more, last: more.isEmpty))
            if stream.ended { self.stream = nil }
            else if more.isEmpty { throw FilterError.invalidData }
        }
        guard !ready.isEmpty else { return nil }
        let out = Data(ready.prefix(count))
        ready = Data(ready.dropFirst(count))
        return out
    }
}
