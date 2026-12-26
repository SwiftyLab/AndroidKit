import Foundation
import zlib

/// Raw DEFLATE (RFC 1951, as zip stores it), through the platform's zlib.
enum _Inflate {
    struct Failed: Error {}

    static func raw(_ input: [UInt8], expectedSize: Int) throws -> Data {
        var stream = z_stream()
        guard inflateInit2_(&stream, -15, zlibVersion(), Int32(MemoryLayout<z_stream>.size)) == Z_OK else { throw Failed() }
        defer { inflateEnd(&stream) }
        var output = [UInt8](repeating: 0, count: max(expectedSize, 64))
        var input = input
        var written = 0
        var status: Int32 = Z_OK
        try input.withUnsafeMutableBufferPointer { source in
            stream.next_in = source.baseAddress
            stream.avail_in = UInt32(source.count)
            while status != Z_STREAM_END {
                if written == output.count { output.append(contentsOf: [UInt8](repeating: 0, count: output.count)) }
                status = output.withUnsafeMutableBufferPointer { destination in
                    stream.next_out = destination.baseAddress! + written
                    stream.avail_out = UInt32(destination.count - written)
                    let result = inflate(&stream, Z_NO_FLUSH)
                    written = destination.count - Int(stream.avail_out)
                    return result
                }
                guard status == Z_OK || status == Z_STREAM_END else { throw Failed() }
                if status == Z_OK, stream.avail_in == 0, written < output.count { throw Failed() }
            }
        }
        return Data(output[0..<written])
    }
}
