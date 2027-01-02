import Compression

// This file imports only Compression, which brings neither Foundation nor zlib, as on iOS: the C calls and the
// Swift enums are all it needs. It doesn't import Testing (see ReexportTests.swift).

/// Compression's names, through `import Compression` alone.
func namesThroughCompression() -> [String] {
    let algorithm = Algorithm.zlib
    let operation: FilterOperation = .compress
    let size = compression_encode_scratch_buffer_size(algorithm.rawValue)
    return [String(algorithm.rawValue.rawValue, radix: 16), String(describing: operation), String(size >= 0)]
}
