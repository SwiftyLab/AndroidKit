// `import zlib`: the C library, called as iOS code calls it.
import Foundation
import Testing
import zlib

@Suite struct ZlibTests {
    @Test func checksums() {
        let digits = Array("123456789".utf8)
        #expect(crc32(0, digits, uInt(digits.count)) == 0xCBF4_3926)
        let word = Array("Wikipedia".utf8)
        #expect(adler32(1, word, uInt(word.count)) == 0x11E6_0398)
    }

    @Test func compressAndUncompress() {
        let original = Array(String(repeating: "zlib on Android and Linux. ", count: 40).utf8)
        var compressedLength = compressBound(uLong(original.count))
        var compressed = [Bytef](repeating: 0, count: Int(compressedLength))
        #expect(compress2(&compressed, &compressedLength, original, uLong(original.count), Z_BEST_COMPRESSION) == Z_OK)
        #expect(Int(compressedLength) < original.count)

        var restoredLength = uLongf(original.count)
        var restored = [Bytef](repeating: 0, count: original.count)
        #expect(uncompress(&restored, &restoredLength, compressed, compressedLength) == Z_OK)
        #expect(restored == original)
    }

    /// A raw deflate stream (RFC 1951) through `z_stream`, as code that speaks gzip or deflate does.
    @Test func streamRoundTrip() {
        let original = Array(String(repeating: "stream ", count: 100).utf8)
        var stream = z_stream()
        #expect(deflateInit2_(&stream, Z_DEFAULT_COMPRESSION, Z_DEFLATED, -MAX_WBITS, 8, Z_DEFAULT_STRATEGY,
                              ZLIB_VERSION, Int32(MemoryLayout<z_stream>.size)) == Z_OK)
        var output = [Bytef](repeating: 0, count: 1024)
        var input = original
        let produced: Int = input.withUnsafeMutableBufferPointer { inBuffer in
            output.withUnsafeMutableBufferPointer { outBuffer in
                stream.next_in = inBuffer.baseAddress
                stream.avail_in = uInt(inBuffer.count)
                stream.next_out = outBuffer.baseAddress
                stream.avail_out = uInt(outBuffer.count)
                let status = deflate(&stream, Z_FINISH)
                #expect(status == Z_STREAM_END)
                return outBuffer.count - Int(stream.avail_out)
            }
        }
        deflateEnd(&stream)

        var inflater = z_stream()
        #expect(inflateInit2_(&inflater, -MAX_WBITS, ZLIB_VERSION, Int32(MemoryLayout<z_stream>.size)) == Z_OK)
        var restored = [Bytef](repeating: 0, count: original.count)
        var compressed = Array(output.prefix(produced))
        compressed.withUnsafeMutableBufferPointer { inBuffer in
            restored.withUnsafeMutableBufferPointer { outBuffer in
                inflater.next_in = inBuffer.baseAddress
                inflater.avail_in = uInt(inBuffer.count)
                inflater.next_out = outBuffer.baseAddress
                inflater.avail_out = uInt(outBuffer.count)
                #expect(inflate(&inflater, Z_FINISH) == Z_STREAM_END)
            }
        }
        inflateEnd(&inflater)
        #expect(restored == original)
    }
}
