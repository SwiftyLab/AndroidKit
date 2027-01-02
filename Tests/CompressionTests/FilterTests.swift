import Compression
import Foundation
import Testing

@Suite struct FilterTests {
    let text = Data(String(repeating: "Filters push data through a compression stream. ", count: 300).utf8)

    /// Runs `data` through an output filter in pieces of `piece` bytes and returns what it wrote, and whether it
    /// heard the end.
    private func outputFilter(_ operation: FilterOperation, _ data: Data, piece: Int, capacity: Int = 65536) throws -> (Data, Bool) {
        var output = Data()
        var ended = false
        let filter = try OutputFilter(operation, using: .zlib, bufferCapacity: capacity) { chunk in
            if let chunk { output.append(chunk) } else { ended = true }
        }
        var index = 0
        while index < data.count {
            let end = min(index + piece, data.count)
            try filter.write(data[index..<end])
            index = end
        }
        try filter.finalize()
        return (output, ended)
    }

    @Test func algorithmsAndOperationsMapToTheCConstants() {
        #expect(Algorithm.allCases == [.lzfse, .zlib, .lz4, .lzma, .lzbitmap, .brotli])
        #expect(Algorithm.zlib.rawValue == COMPRESSION_ZLIB)
        #expect(Algorithm(rawValue: COMPRESSION_LZFSE) == .lzfse)
        #expect(Algorithm(rawValue: COMPRESSION_LZMESH) == nil)
        #expect(FilterOperation.compress.rawValue == COMPRESSION_STREAM_ENCODE)
        #expect(FilterOperation(rawValue: COMPRESSION_STREAM_DECODE) == .decompress)
        #expect(COMPRESSION_LZRAVEN.rawValue == 0xD05)
        #expect(COMPRESSION_LZMESH.rawValue == 0xE05)
    }

    @Test func outputFilterRoundTrip() throws {
        let (compressed, ended) = try outputFilter(.compress, text, piece: 1000, capacity: 256)
        #expect(ended)
        #expect(compressed.count < text.count / 4)
        let (decompressed, decodeEnded) = try outputFilter(.decompress, compressed, piece: 7, capacity: 100)
        #expect(decodeEnded)
        #expect(decompressed == text)
    }

    @Test func outputFilterMatchesTheBufferCall() throws {
        let (compressed, _) = try outputFilter(.compress, text, piece: 4096)
        var decoded = [UInt8](repeating: 0, count: text.count + 16)
        let count = compressed.withUnsafeBytes { source in
            compression_decode_buffer(&decoded, decoded.count, source.bindMemory(to: UInt8.self).baseAddress!, source.count,
                                      nil, COMPRESSION_ZLIB)
        }
        #expect(Data(decoded.prefix(count)) == text)
    }

    @Test func writingAfterFinalizeIsInvalidState() throws {
        let filter = try OutputFilter(.compress, using: .zlib) { _ in }
        try filter.write(Data([1, 2, 3]))
        try filter.write(nil as Data?)
        #expect(throws: FilterError.invalidState) { try filter.write(Data([4])) }
        // Finalizing again does nothing.
        try filter.finalize()
    }

    @Test func inputFilterRoundTrip() throws {
        var source = text
        let compressor = try InputFilter<Data>(.compress, using: .zlib, bufferCapacity: 500) { count in
            let piece = source.prefix(count)
            source.removeFirst(piece.count)
            return Data(piece)
        }
        var compressed = Data()
        while let chunk = try compressor.readData(ofLength: 333) {
            #expect(chunk.count <= 333)
            compressed.append(chunk)
        }

        var input = compressed
        let decompressor = try InputFilter<Data>(.decompress, using: .zlib, bufferCapacity: 64) { count in
            guard !input.isEmpty else { return nil }
            let piece = input.prefix(count)
            input.removeFirst(piece.count)
            return Data(piece)
        }
        var output = Data()
        while let chunk = try decompressor.readData(ofLength: 1024) { output.append(chunk) }
        #expect(output == text)
    }

    @Test func truncatedInputIsInvalidData() throws {
        let (compressed, _) = try outputFilter(.compress, text, piece: 4096)
        let half = compressed.prefix(compressed.count / 2)
        let filter = try OutputFilter(.decompress, using: .zlib) { _ in }
        try filter.write(half)
        #expect(throws: FilterError.invalidData) { try filter.finalize() }
    }

    @Test func garbageIsInvalidData() throws {
        let filter = try OutputFilter(.decompress, using: .zlib) { _ in }
        #expect(throws: FilterError.invalidData) { try filter.write(Data(repeating: 0xFF, count: 64)) }
    }

    @Test func unavailableAlgorithmsThrowInvalidState() {
        for algorithm in [Algorithm.lzfse, .lz4, .lzma, .lzbitmap, .brotli] {
            #expect(throws: FilterError.invalidState) { try OutputFilter(.compress, using: algorithm) { _ in } }
            #expect(throws: FilterError.invalidState) { try InputFilter<Data>(.decompress, using: algorithm) { _ in nil } }
        }
    }
}
