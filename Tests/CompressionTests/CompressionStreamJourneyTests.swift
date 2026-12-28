import Compression
import Foundation
import Testing

@Suite struct CompressionStreamJourneyTests {
    @Test func aDecoderResumesAfterRunningOutOfInputOrOutputSpace() throws {
        let algorithm = compression_algorithm(rawValue: 0x205)
        let operation = compression_stream_operation(rawValue: 1)
        let finish = compression_stream_flags(rawValue: 1)
        let progress = compression_status(rawValue: 0)
        let end = compression_status(rawValue: 1)
        #expect(Algorithm(rawValue: algorithm) == .zlib)
        #expect(FilterOperation(rawValue: operation) == .decompress)
        #expect(finish == COMPRESSION_STREAM_FINALIZE)
        #expect(compression_encode_scratch_buffer_size(algorithm) == 0)
        #expect(compression_decode_scratch_buffer_size(algorithm) == 0)

        let original = Array(String(repeating: "Reading in pieces\n", count: 32).utf8)
        var encoded = [UInt8](repeating: 0, count: original.count)
        let length = compression_encode_buffer(&encoded, original.count, original, original.count, nil, algorithm)
        try #require(length > 1)
        let sentinel = UInt8(0xA5)
        var decoded = [UInt8](repeating: sentinel, count: original.count + 1)

        try encoded.withUnsafeBufferPointer { input in
            try decoded.withUnsafeMutableBufferPointer { output in
                let source = try #require(input.baseAddress)
                let destination = try #require(output.baseAddress)
                var stream = compression_stream(dst_ptr: destination, dst_size: output.count, src_ptr: source,
                                                src_size: length, state: nil)
                #expect(stream.dst_ptr == destination && stream.src_ptr == source)
                let initialized = compression_stream_init(&stream, operation, algorithm)
                try #require(initialized == progress)
                defer { compression_stream_destroy(&stream) }
                #expect(stream.dst_size == 0 && stream.src_size == 0 && stream.state != nil)

                // The first byte cannot contain the entire stream. A finalizing call must report
                // progress rather than the end until the decoder has seen the last block.
                stream.src_ptr = source
                stream.src_size = 1
                stream.dst_ptr = destination
                stream.dst_size = output.count
                let flags = Int32(finish.rawValue)
                #expect(compression_stream_process(&stream, flags) == progress)
                #expect(stream.src_size == 0 && stream.src_ptr == source + 1)

                stream.src_size = length - 1
                stream.dst_size = 0
                #expect(compression_stream_process(&stream, flags) == progress)
                #expect(stream.dst_ptr == destination && stream.dst_size == 0)
                #expect(stream.src_ptr == source + (length - stream.src_size))
                stream.dst_size = output.count
                #expect(compression_stream_process(&stream, flags) == end)
                #expect(stream.src_size == 0 && stream.dst_size == 1)
                #expect(stream.src_ptr == source + length && stream.dst_ptr == destination + original.count)
                #expect(compression_stream_process(&stream, flags) == end)
            }
        }
        #expect(decoded.last == sentinel && Array(decoded.dropLast()) == original)
    }

    @Test(arguments: [0, 1, 23])
    func nilTerminatedInputCanBeReadThroughAnOutputFilter(capacity: Int) throws {
        let original = Data((0..<128).map(UInt8.init))
        var remaining = original
        var ends = 0
        let encoder = try InputFilter<Data>(.compress, using: .zlib, bufferCapacity: capacity) { count in
            #expect(count == max(1, capacity))
            guard !remaining.isEmpty else {
                ends += 1
                return nil
            }
            let region = remaining.prefix(count)
            remaining.removeFirst(region.count)
            return Data(region)
        }

        var recovered = Data()
        var completions = 0
        let decoder = try OutputFilter(.decompress, using: .zlib, bufferCapacity: capacity) { chunk in
            if let chunk {
                #expect(!chunk.isEmpty && chunk.count <= max(1, capacity))
                recovered.append(chunk)
            } else {
                completions += 1
            }
        }
        while let bytes = try encoder.readData(ofLength: 7) {
            try decoder.write(bytes)
        }
        try decoder.write(nil as Data?)
        try decoder.finalize()
        #expect(try encoder.readData(ofLength: 7) == nil)
        #expect(ends == 1 && completions == 1)
        #expect(recovered == original)
    }

    @Test func aPullDecoderRejectsPrematureEndOfInput() throws {
        var chunks = [Data([0x03])].makeIterator()
        let decoder = try InputFilter<Data>(.decompress, using: .zlib, bufferCapacity: 1) { _ in chunks.next() }
        #expect(throws: FilterError.invalidData) { try decoder.readData(ofLength: 1) }
    }
}
