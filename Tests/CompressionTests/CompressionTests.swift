import Compression
import Foundation
import Testing
import zlib

/// Runs a whole buffer through a stream with a small output buffer, the way iOS code usually drives one.
private func stream(_ operation: compression_stream_operation, _ algorithm: compression_algorithm, _ input: [UInt8],
                    outputChunk: Int = 64) -> [UInt8]? {
    var stream = compression_stream()
    guard compression_stream_init(&stream, operation, algorithm) != COMPRESSION_STATUS_ERROR else { return nil }
    defer { compression_stream_destroy(&stream) }
    let buffer = UnsafeMutablePointer<UInt8>.allocate(capacity: outputChunk)
    defer { buffer.deallocate() }
    return input.withUnsafeBufferPointer { source -> [UInt8]? in
        stream.src_ptr = source.baseAddress
        stream.src_size = source.count
        stream.dst_ptr = buffer
        stream.dst_size = outputChunk
        var output: [UInt8] = []
        let flags = Int32(COMPRESSION_STREAM_FINALIZE.rawValue)
        while true {
            switch compression_stream_process(&stream, flags) {
            case COMPRESSION_STATUS_OK:
                guard stream.dst_size == 0 else { return nil }
                output.append(contentsOf: UnsafeBufferPointer(start: buffer, count: stream.dst_ptr - buffer))
                stream.dst_ptr = buffer
                stream.dst_size = outputChunk
            case COMPRESSION_STATUS_END:
                output.append(contentsOf: UnsafeBufferPointer(start: buffer, count: stream.dst_ptr - buffer))
                return output
            default:
                return nil
            }
        }
    }
}

@Suite struct CompressionTests {
    let text = Array(String(repeating: "Compression streams round-trip their input. ", count: 200).utf8)

    @Test func rawValuesMatchApplesHeader() {
        #expect(COMPRESSION_ZLIB.rawValue == 0x205)
        #expect(COMPRESSION_LZFSE.rawValue == 0x801)
        #expect(COMPRESSION_LZ4.rawValue == 0x100)
        #expect(COMPRESSION_LZMA.rawValue == 0x306)
        #expect(COMPRESSION_STREAM_DECODE.rawValue == 1)
        #expect(COMPRESSION_STATUS_ERROR.rawValue == -1)
    }

    @Test func streamRoundTrip() throws {
        let compressed = try #require(stream(COMPRESSION_STREAM_ENCODE, COMPRESSION_ZLIB, text))
        #expect(compressed.count < text.count / 10)
        let decompressed = try #require(stream(COMPRESSION_STREAM_DECODE, COMPRESSION_ZLIB, compressed))
        #expect(decompressed == text)
        // Empty input encodes to a valid, empty stream.
        let empty = try #require(stream(COMPRESSION_STREAM_ENCODE, COMPRESSION_ZLIB, []))
        #expect(stream(COMPRESSION_STREAM_DECODE, COMPRESSION_ZLIB, empty) == [])
    }

    /// `COMPRESSION_ZLIB` is raw DEFLATE: zlib reads it with negative window bits, and its output decodes here.
    @Test func zlibIsRawDeflate() throws {
        let compressed = try #require(stream(COMPRESSION_STREAM_ENCODE, COMPRESSION_ZLIB, text))
        var z = z_stream()
        #expect(inflateInit2_(&z, -15, zlibVersion(), Int32(MemoryLayout<z_stream>.size)) == Z_OK)
        defer { inflateEnd(&z) }
        var output = [UInt8](repeating: 0, count: text.count)
        var input = compressed
        let result = input.withUnsafeMutableBufferPointer { src in
            output.withUnsafeMutableBufferPointer { dst in
                z.next_in = src.baseAddress
                z.avail_in = uInt(src.count)
                z.next_out = dst.baseAddress
                z.avail_out = uInt(dst.count)
                return inflate(&z, Z_FINISH)
            }
        }
        #expect(result == Z_STREAM_END)
        #expect(output == text)

        // And what zlib's raw deflate writes decodes with the buffer call.
        var d = z_stream()
        #expect(deflateInit2_(&d, 9, Z_DEFLATED, -15, 8, Z_DEFAULT_STRATEGY, zlibVersion(), Int32(MemoryLayout<z_stream>.size)) == Z_OK)
        var deflated = [UInt8](repeating: 0, count: text.count + 64)
        var source = text
        let written = source.withUnsafeMutableBufferPointer { src in
            deflated.withUnsafeMutableBufferPointer { dst -> Int in
                d.next_in = src.baseAddress
                d.avail_in = uInt(src.count)
                d.next_out = dst.baseAddress
                d.avail_out = uInt(dst.count)
                _ = deflate(&d, Z_FINISH)
                return dst.count - Int(d.avail_out)
            }
        }
        deflateEnd(&d)
        var decoded = [UInt8](repeating: 0, count: text.count)
        let count = compression_decode_buffer(&decoded, decoded.count, deflated, written, nil, COMPRESSION_ZLIB)
        #expect(count == text.count && decoded == text)
    }

    @Test func bufferCalls() {
        var compressed = [UInt8](repeating: 0, count: text.count)
        let scratch = UnsafeMutablePointer<UInt8>.allocate(capacity: max(1, compression_encode_scratch_buffer_size(COMPRESSION_ZLIB)))
        defer { scratch.deallocate() }
        let size = compression_encode_buffer(&compressed, compressed.count, text, text.count, scratch, COMPRESSION_ZLIB)
        #expect(size > 0 && size < text.count)
        // Too little room to encode: 0.
        var tiny = [UInt8](repeating: 0, count: 4)
        #expect(compression_encode_buffer(&tiny, tiny.count, text, text.count, nil, COMPRESSION_ZLIB) == 0)
        var decoded = [UInt8](repeating: 0, count: text.count)
        #expect(compression_decode_buffer(&decoded, decoded.count, compressed, size, nil, COMPRESSION_ZLIB) == text.count)
        #expect(decoded == text)
        // Too little room to decode: as much as fits.
        var part = [UInt8](repeating: 0, count: 10)
        #expect(compression_decode_buffer(&part, part.count, compressed, size, nil, COMPRESSION_ZLIB) == 10)
        #expect(part == Array(text.prefix(10)))
        // Not DEFLATE data: 0.
        var junk: [UInt8] = [0xFF, 0xFF, 0xFF, 0xFF]
        #expect(compression_decode_buffer(&decoded, decoded.count, &junk, junk.count, nil, COMPRESSION_ZLIB) == 0)
    }

    @Test func unavailableAlgorithmsFail() {
        for algorithm in [COMPRESSION_LZFSE, COMPRESSION_LZ4, COMPRESSION_LZ4_RAW, COMPRESSION_LZMA, COMPRESSION_BROTLI] {
            var s = compression_stream()
            #expect(compression_stream_init(&s, COMPRESSION_STREAM_ENCODE, algorithm) == COMPRESSION_STATUS_ERROR)
            var out = [UInt8](repeating: 0, count: 64)
            #expect(compression_encode_buffer(&out, out.count, text, text.count, nil, algorithm) == 0)
        }
    }

    @Test func corruptStreamIsAnError() {
        #expect(stream(COMPRESSION_STREAM_DECODE, COMPRESSION_ZLIB, [0xFF, 0x00, 0x13, 0x37]) == nil)
    }
}
