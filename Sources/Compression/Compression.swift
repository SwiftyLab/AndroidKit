import zlib

// `import Compression`, as on iOS: the C library's buffer and stream calls, with the names and raw values Swift
// sees there. `COMPRESSION_ZLIB` (raw DEFLATE, RFC 1951, with no zlib header or checksum, as on iOS) is done
// with the platform's zlib. The other algorithms are Apple's own formats or need libraries Android doesn't
// ship: their calls fail (a stream's `compression_stream_init` returns `COMPRESSION_STATUS_ERROR`, and the
// buffer calls return 0), as iOS's do for an algorithm it doesn't know.

/// A compression format.
public struct compression_algorithm: Equatable, Hashable, RawRepresentable, Sendable {
    public var rawValue: UInt32
    public init(_ rawValue: UInt32) { self.rawValue = rawValue }
    public init(rawValue: UInt32) { self.rawValue = rawValue }
}

public var COMPRESSION_LZ4: compression_algorithm { compression_algorithm(0x100) }
public var COMPRESSION_LZ4_RAW: compression_algorithm { compression_algorithm(0x101) }
public var COMPRESSION_ZLIB: compression_algorithm { compression_algorithm(0x205) }
public var COMPRESSION_LZMA: compression_algorithm { compression_algorithm(0x306) }
public var COMPRESSION_LZBITMAP: compression_algorithm { compression_algorithm(0x702) }
public var COMPRESSION_LZFSE: compression_algorithm { compression_algorithm(0x801) }
public var COMPRESSION_BROTLI: compression_algorithm { compression_algorithm(0xB02) }
/// Apple's newer buffer-only formats, which only Apple's library reads and writes: the calls fail for them.
public var COMPRESSION_LZRAVEN: compression_algorithm { compression_algorithm(0xD05) }
public var COMPRESSION_LZMESH: compression_algorithm { compression_algorithm(0xE05) }

/// Whether a stream compresses or decompresses.
public struct compression_stream_operation: Equatable, Hashable, RawRepresentable, Sendable {
    public var rawValue: UInt32
    public init(_ rawValue: UInt32) { self.rawValue = rawValue }
    public init(rawValue: UInt32) { self.rawValue = rawValue }
}

public var COMPRESSION_STREAM_ENCODE: compression_stream_operation { compression_stream_operation(0) }
public var COMPRESSION_STREAM_DECODE: compression_stream_operation { compression_stream_operation(1) }

/// Flags for `compression_stream_process`, as their raw values (`Int32(COMPRESSION_STREAM_FINALIZE.rawValue)`).
public struct compression_stream_flags: Equatable, Hashable, RawRepresentable, Sendable {
    public var rawValue: UInt32
    public init(_ rawValue: UInt32) { self.rawValue = rawValue }
    public init(rawValue: UInt32) { self.rawValue = rawValue }
}

/// No more input follows what the stream holds: write out everything.
public var COMPRESSION_STREAM_FINALIZE: compression_stream_flags { compression_stream_flags(1) }

/// What a stream call did.
public struct compression_status: Equatable, Hashable, RawRepresentable, Sendable {
    public var rawValue: Int32
    public init(_ rawValue: Int32) { self.rawValue = rawValue }
    public init(rawValue: Int32) { self.rawValue = rawValue }
}

/// Progress: call `compression_stream_process` again, with more input or more room for output.
public var COMPRESSION_STATUS_OK: compression_status { compression_status(0) }
public var COMPRESSION_STATUS_ERROR: compression_status { compression_status(-1) }
/// All the output has been written.
public var COMPRESSION_STATUS_END: compression_status { compression_status(1) }

/// A stream's buffers, which the caller sets and `compression_stream_process` advances, and its private state.
public struct compression_stream {
    /// Where the next output byte goes, and how much room is left there.
    public var dst_ptr: UnsafeMutablePointer<UInt8>!
    public var dst_size: Int
    /// The next input byte, and how many are left.
    public var src_ptr: UnsafePointer<UInt8>!
    public var src_size: Int
    /// Set by `compression_stream_init`, freed by `compression_stream_destroy`.
    public var state: UnsafeMutableRawPointer?

    public init() {
        dst_ptr = nil
        dst_size = 0
        src_ptr = nil
        src_size = 0
        state = nil
    }

    public init(dst_ptr: UnsafeMutablePointer<UInt8>!, dst_size: Int, src_ptr: UnsafePointer<UInt8>!, src_size: Int,
                state: UnsafeMutableRawPointer?) {
        self.dst_ptr = dst_ptr
        self.dst_size = dst_size
        self.src_ptr = src_ptr
        self.src_size = src_size
        self.state = state
    }
}

/// A stream's zlib state.
private struct _ZlibStream {
    var z: z_stream
    var encodes: Bool
    var finished: Bool
}

/// The deflate level iOS's zlib encoder uses.
private let _deflateLevel: Int32 = 5
/// Negative window bits: raw DEFLATE, with no zlib header or trailer.
private let _rawWindowBits: Int32 = -15

/// Readies `stream` for `operation` in `algorithm`, clearing its buffers. Only `COMPRESSION_ZLIB` is available.
@discardableResult
public func compression_stream_init(_ stream: UnsafeMutablePointer<compression_stream>,
                                    _ operation: compression_stream_operation,
                                    _ algorithm: compression_algorithm) -> compression_status {
    stream.pointee = compression_stream()
    guard algorithm == COMPRESSION_ZLIB,
          operation == COMPRESSION_STREAM_ENCODE || operation == COMPRESSION_STREAM_DECODE else { return COMPRESSION_STATUS_ERROR }
    let encodes = operation == COMPRESSION_STREAM_ENCODE
    let state = UnsafeMutablePointer<_ZlibStream>.allocate(capacity: 1)
    state.initialize(to: _ZlibStream(z: z_stream(), encodes: encodes, finished: false))
    let size = Int32(MemoryLayout<z_stream>.size)
    let result = encodes
        ? deflateInit2_(&state.pointee.z, _deflateLevel, Z_DEFLATED, _rawWindowBits, 8, Z_DEFAULT_STRATEGY, zlibVersion(), size)
        : inflateInit2_(&state.pointee.z, _rawWindowBits, zlibVersion(), size)
    guard result == Z_OK else {
        state.deinitialize(count: 1)
        state.deallocate()
        return COMPRESSION_STATUS_ERROR
    }
    stream.pointee.state = UnsafeMutableRawPointer(state)
    return COMPRESSION_STATUS_OK
}

/// Consumes input and writes output, advancing the stream's pointers and sizes. Returns `COMPRESSION_STATUS_END`
/// once all output is written (when encoding, only after `COMPRESSION_STREAM_FINALIZE`), `COMPRESSION_STATUS_OK`
/// when it needs more input or room, and `COMPRESSION_STATUS_ERROR` for data that isn't valid.
@discardableResult
public func compression_stream_process(_ stream: UnsafeMutablePointer<compression_stream>, _ flags: Int32) -> compression_status {
    guard let raw = stream.pointee.state else { return COMPRESSION_STATUS_ERROR }
    let state = raw.assumingMemoryBound(to: _ZlibStream.self)
    if state.pointee.finished { return COMPRESSION_STATUS_END }
    let finalize = UInt32(bitPattern: flags) & COMPRESSION_STREAM_FINALIZE.rawValue != 0
    // zlib counts in 32 bits: feed it in pieces that fit.
    while true {
        let inChunk = min(stream.pointee.src_size, Int(UInt32.max))
        let outChunk = min(stream.pointee.dst_size, Int(UInt32.max))
        state.pointee.z.next_in = UnsafeMutablePointer(mutating: stream.pointee.src_ptr)
        state.pointee.z.avail_in = uInt(inChunk)
        state.pointee.z.next_out = stream.pointee.dst_ptr
        state.pointee.z.avail_out = uInt(outChunk)
        let lastInput = inChunk == stream.pointee.src_size
        let result = state.pointee.encodes
            ? deflate(&state.pointee.z, finalize && lastInput ? Z_FINISH : Z_NO_FLUSH)
            : inflate(&state.pointee.z, Z_NO_FLUSH)
        let read = inChunk - Int(state.pointee.z.avail_in)
        let written = outChunk - Int(state.pointee.z.avail_out)
        if read > 0 { stream.pointee.src_ptr = stream.pointee.src_ptr + read }
        stream.pointee.src_size -= read
        if written > 0 { stream.pointee.dst_ptr = stream.pointee.dst_ptr + written }
        stream.pointee.dst_size -= written
        switch result {
        case Z_STREAM_END:
            state.pointee.finished = true
            return COMPRESSION_STATUS_END
        case Z_OK, Z_BUF_ERROR:
            // Go on while zlib can: more input in another piece, and room to write.
            if read == 0 && written == 0 { return COMPRESSION_STATUS_OK }
            if stream.pointee.dst_size == 0 || (stream.pointee.src_size == 0 && !(finalize && state.pointee.encodes)) {
                return COMPRESSION_STATUS_OK
            }
        default:
            return COMPRESSION_STATUS_ERROR
        }
    }
}

/// Frees what `compression_stream_init` allocated.
@discardableResult
public func compression_stream_destroy(_ stream: UnsafeMutablePointer<compression_stream>) -> compression_status {
    guard let raw = stream.pointee.state else { return COMPRESSION_STATUS_ERROR }
    let state = raw.assumingMemoryBound(to: _ZlibStream.self)
    if state.pointee.encodes { deflateEnd(&state.pointee.z) } else { inflateEnd(&state.pointee.z) }
    state.deinitialize(count: 1)
    state.deallocate()
    stream.pointee.state = nil
    return COMPRESSION_STATUS_OK
}

/// The scratch space `compression_encode_buffer` wants. None: it allocates what zlib needs itself.
@discardableResult
public func compression_encode_scratch_buffer_size(_ algorithm: compression_algorithm) -> Int { 0 }

/// The scratch space `compression_decode_buffer` wants. None, as for encoding.
@discardableResult
public func compression_decode_scratch_buffer_size(_ algorithm: compression_algorithm) -> Int { 0 }

/// Compresses all of `src_buffer` into `dst_buffer`. Returns the compressed size, or 0 if it doesn't fit or
/// `algorithm` isn't available. `scratch_buffer` is ignored.
@discardableResult
public func compression_encode_buffer(_ dst_buffer: UnsafeMutablePointer<UInt8>, _ dst_size: Int,
                                      _ src_buffer: UnsafePointer<UInt8>, _ src_size: Int,
                                      _ scratch_buffer: UnsafeMutableRawPointer?,
                                      _ algorithm: compression_algorithm) -> Int {
    _buffer(COMPRESSION_STREAM_ENCODE, dst_buffer, dst_size, src_buffer, src_size, algorithm, wholeOutput: true)
}

/// Decompresses `src_buffer` into `dst_buffer`. Returns the number of bytes written: all of them, or as many as
/// fit when `dst_buffer` is too small. 0 for data that isn't valid or an algorithm that isn't available.
@discardableResult
public func compression_decode_buffer(_ dst_buffer: UnsafeMutablePointer<UInt8>, _ dst_size: Int,
                                      _ src_buffer: UnsafePointer<UInt8>, _ src_size: Int,
                                      _ scratch_buffer: UnsafeMutableRawPointer?,
                                      _ algorithm: compression_algorithm) -> Int {
    _buffer(COMPRESSION_STREAM_DECODE, dst_buffer, dst_size, src_buffer, src_size, algorithm, wholeOutput: false)
}

private func _buffer(_ operation: compression_stream_operation, _ dst: UnsafeMutablePointer<UInt8>, _ dstSize: Int,
                     _ src: UnsafePointer<UInt8>, _ srcSize: Int, _ algorithm: compression_algorithm, wholeOutput: Bool) -> Int {
    var stream = compression_stream()
    guard compression_stream_init(&stream, operation, algorithm) == COMPRESSION_STATUS_OK else { return 0 }
    defer { _ = compression_stream_destroy(&stream) }
    stream.dst_ptr = dst
    stream.dst_size = dstSize
    stream.src_ptr = src
    stream.src_size = srcSize
    let status = compression_stream_process(&stream, Int32(COMPRESSION_STREAM_FINALIZE.rawValue))
    let written = dstSize - stream.dst_size
    switch status {
    case COMPRESSION_STATUS_END: return written
    case COMPRESSION_STATUS_OK: return wholeOutput ? 0 : written
    default: return 0
    }
}
