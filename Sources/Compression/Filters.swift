import Foundation

// The Swift API iOS 13 added over the C streams: `Algorithm`, `FilterOperation`, and the two filters that push data
// through a stream (`OutputFilter`) or pull it out of one (`InputFilter`). They run on the C calls in
// Compression.swift, so `.zlib` works and the other algorithms fail when the filter is made.

/// A compression format, for the filters.
public enum Algorithm: CaseIterable, RawRepresentable {
    public typealias RawValue = compression_algorithm
    public typealias AllCases = [Algorithm]

    case lzfse
    case zlib
    case lz4
    case lzma
    case lzbitmap
    case brotli

    public init?(rawValue: compression_algorithm) {
        switch rawValue {
        case COMPRESSION_LZFSE: self = .lzfse
        case COMPRESSION_ZLIB: self = .zlib
        case COMPRESSION_LZ4: self = .lz4
        case COMPRESSION_LZMA: self = .lzma
        case COMPRESSION_LZBITMAP: self = .lzbitmap
        case COMPRESSION_BROTLI: self = .brotli
        default: return nil
        }
    }

    public var rawValue: compression_algorithm {
        switch self {
        case .lzfse: COMPRESSION_LZFSE
        case .zlib: COMPRESSION_ZLIB
        case .lz4: COMPRESSION_LZ4
        case .lzma: COMPRESSION_LZMA
        case .lzbitmap: COMPRESSION_LZBITMAP
        case .brotli: COMPRESSION_BROTLI
        }
    }
}

/// Whether a filter compresses or decompresses.
public enum FilterOperation: RawRepresentable {
    public typealias RawValue = compression_stream_operation

    case compress
    case decompress

    public init?(rawValue: compression_stream_operation) {
        switch rawValue {
        case COMPRESSION_STREAM_ENCODE: self = .compress
        case COMPRESSION_STREAM_DECODE: self = .decompress
        default: return nil
        }
    }

    public var rawValue: compression_stream_operation {
        switch self {
        case .compress: COMPRESSION_STREAM_ENCODE
        case .decompress: COMPRESSION_STREAM_DECODE
        }
    }
}

/// What went wrong in a filter.
public enum FilterError: Error, Sendable {
    /// The filter couldn't start (an algorithm that isn't available), or was used after it ended.
    case invalidState
    /// The input isn't valid compressed data.
    case invalidData
}

/// A C stream owned by a filter: set up in `init`, freed in `deinit`.
private final class _FilterStream {
    let stream = UnsafeMutablePointer<compression_stream>.allocate(capacity: 1)
    let output: UnsafeMutablePointer<UInt8>
    let capacity: Int
    var ended = false

    init(_ operation: FilterOperation, _ algorithm: Algorithm, capacity: Int) throws {
        self.capacity = max(capacity, 1)
        output = .allocate(capacity: self.capacity)
        stream.initialize(to: compression_stream())
        // On failure `deinit` still runs (every property is set), and frees the buffers.
        guard compression_stream_init(stream, operation.rawValue, algorithm.rawValue) == COMPRESSION_STATUS_OK else {
            throw FilterError.invalidState
        }
    }

    deinit {
        compression_stream_destroy(stream)
        stream.deinitialize(count: 1)
        stream.deallocate()
        output.deallocate()
    }

    /// Runs `input` through the stream (all of it, or until the stream ends), handing each full output buffer to
    /// `emit`, and the partial one at the end too when `flushingPartial` (or when the stream ended). Returns the
    /// number of input bytes consumed.
    @discardableResult
    func process(_ input: UnsafeRawBufferPointer, finalize: Bool, flushingPartial: Bool,
                 _ emit: (Data) throws -> Void) throws -> Int {
        guard !ended else { return 0 }
        let base = input.baseAddress?.assumingMemoryBound(to: UInt8.self)
        stream.pointee.src_ptr = base.map { UnsafePointer($0) } ?? UnsafePointer(output)
        stream.pointee.src_size = base == nil ? 0 : input.count
        let flags = finalize ? Int32(COMPRESSION_STREAM_FINALIZE.rawValue) : 0
        func resetOutput() {
            stream.pointee.dst_ptr = output
            stream.pointee.dst_size = capacity
        }
        if stream.pointee.dst_ptr == nil { resetOutput() }
        while true {
            let roomBefore = stream.pointee.dst_size
            let inputBefore = stream.pointee.src_size
            let status = compression_stream_process(stream, flags)
            let produced = capacity - stream.pointee.dst_size
            if status == COMPRESSION_STATUS_END {
                ended = true
                if produced > 0 { try emit(Data(bytes: output, count: produced)) }
                resetOutput()
                return input.count - stream.pointee.src_size
            }
            guard status == COMPRESSION_STATUS_OK else { throw FilterError.invalidData }
            if stream.pointee.dst_size == 0 {
                try emit(Data(bytes: output, count: produced))
                resetOutput()
                continue
            }
            let stalled = stream.pointee.dst_size == roomBefore && stream.pointee.src_size == inputBefore
            guard stream.pointee.src_size == 0 || stalled else { continue }
            if finalize {
                // Out of input with room to write and no end: the compressed data stops short.
                if stalled { throw FilterError.invalidData }
                continue
            }
            if flushingPartial && produced > 0 {
                try emit(Data(bytes: output, count: produced))
                resetOutput()
            }
            return input.count - stream.pointee.src_size
        }
    }
}

/// Compresses or decompresses data written to it, handing the result to a closure in pieces of up to
/// `bufferCapacity` bytes, and `nil` once it's finalized.
public class OutputFilter {
    private let stream: _FilterStream
    private let writeFunc: (Data?) throws -> Void
    private var finalized = false

    /// A filter that runs `operation` in `algorithm`. Throws `FilterError.invalidState` when the algorithm isn't
    /// available (all but `.zlib` on Android).
    public init(_ operation: FilterOperation, using algorithm: Algorithm, bufferCapacity: Int = 65536,
                writingTo writeFunc: @escaping (Data?) throws -> Void) throws {
        stream = try _FilterStream(operation, algorithm, capacity: bufferCapacity)
        self.writeFunc = writeFunc
    }

    /// Feeds `data` to the filter. `nil` or empty data finalizes it. Throws `FilterError.invalidState` after the
    /// filter is finalized and `FilterError.invalidData` for input that can't be decompressed.
    public func write<D>(_ data: D?) throws where D: DataProtocol {
        guard let data, !data.isEmpty else {
            try finalize()
            return
        }
        guard !finalized else { throw FilterError.invalidState }
        for region in data.regions {
            try region.withUnsafeBytes { bytes in
                _ = try stream.process(bytes, finalize: false, flushingPartial: false, writeFunc)
            }
        }
    }

    /// Writes out what's left and then `nil`. Calling it again does nothing.
    public func finalize() throws {
        guard !finalized else { return }
        finalized = true
        try stream.process(UnsafeRawBufferPointer(start: nil, count: 0), finalize: true, flushingPartial: true, writeFunc)
        try writeFunc(nil)
    }
}

/// Compresses or decompresses data it reads from a closure, as the caller asks for it.
public class InputFilter<D> where D: DataProtocol {
    private let stream: _FilterStream
    private let readFunc: (Int) throws -> D?
    private let bufferCapacity: Int
    private var pending = Data()
    private var inputEnded = false

    /// A filter that runs `operation` in `algorithm` over what `readFunc` returns when asked for up to
    /// `bufferCapacity` bytes (`nil` or empty at the end). Throws `FilterError.invalidState` when the algorithm isn't
    /// available (all but `.zlib` on Android).
    public init(_ operation: FilterOperation, using algorithm: Algorithm, bufferCapacity: Int = 65536,
                readingFrom readFunc: @escaping (Int) throws -> D?) throws {
        stream = try _FilterStream(operation, algorithm, capacity: bufferCapacity)
        self.readFunc = readFunc
        self.bufferCapacity = max(bufferCapacity, 1)
    }

    /// Up to `count` bytes of output, fewer only at the end; `nil` once all of it has been read.
    public func readData(ofLength count: Int) throws -> Data? {
        while pending.count < count && !stream.ended {
            let chunk = inputEnded ? nil : try readFunc(bufferCapacity)
            let bytes = chunk.map { Data($0) } ?? Data()
            if bytes.isEmpty { inputEnded = true }
            try bytes.withUnsafeBytes { raw in
                _ = try stream.process(raw, finalize: inputEnded, flushingPartial: true) { pending.append($0) }
            }
            if inputEnded && !stream.ended { throw FilterError.invalidData }
        }
        guard !pending.isEmpty else { return nil }
        let length = min(count, pending.count)
        let result = pending.prefix(length)
        pending.removeFirst(length)
        return Data(result)
    }
}
