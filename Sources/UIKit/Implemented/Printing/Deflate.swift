import Foundation

/// A zlib (RFC 1950) stream of DEFLATE (RFC 1951) data, for PDF's FlateDecode: LZ77 with hash chains and the
/// fixed Huffman codes, in one block. Smaller than dynamic codes would make it, but simple and fast enough for
/// page content and images.
enum _Deflate {
    static func zlib(_ input: [UInt8]) -> [UInt8] {
        var out = BitWriter()
        out.bytes.reserveCapacity(input.count / 2 + 64)
        out.bytes.append(0x78)
        out.bytes.append(0x01)
        out.write(1, count: 1) // BFINAL
        out.write(1, count: 2) // BTYPE 01: fixed Huffman codes
        compress(input, into: &out)
        out.writeLiteral(256)
        out.flush()
        let adler = adler32(input)
        out.bytes += [UInt8(adler >> 24), UInt8(adler >> 16 & 0xFF), UInt8(adler >> 8 & 0xFF), UInt8(adler & 0xFF)]
        return out.bytes
    }

    static func adler32(_ data: [UInt8]) -> UInt32 {
        var a: UInt32 = 1, b: UInt32 = 0
        var i = 0
        data.withUnsafeBufferPointer { p in
            while i < p.count {
                let end = min(i + 5552, p.count)
                while i < end { a += UInt32(p[i]); b += a; i += 1 }
                a %= 65521; b %= 65521
            }
        }
        return b << 16 | a
    }

    struct BitWriter {
        var bytes: [UInt8] = []
        var bitBuffer: UInt32 = 0
        var bitCount: UInt32 = 0

        /// `count` bits of `value`, least significant first (extra bits and headers).
        mutating func write(_ value: UInt32, count: UInt32) {
            bitBuffer |= value << bitCount
            bitCount += count
            while bitCount >= 8 {
                bytes.append(UInt8(bitBuffer & 0xFF))
                bitBuffer >>= 8
                bitCount -= 8
            }
        }

        /// A Huffman code, most significant bit first.
        mutating func writeCode(_ code: UInt32, length: UInt32) {
            var reversed: UInt32 = 0
            for i in 0..<length { reversed |= (code >> i & 1) << (length - 1 - i) }
            write(reversed, count: length)
        }

        mutating func writeLiteral(_ value: Int) {
            switch value {
            case 0...143: writeCode(UInt32(0x30 + value), length: 8)
            case 144...255: writeCode(UInt32(0x190 + value - 144), length: 9)
            case 256...279: writeCode(UInt32(value - 256), length: 7)
            default: writeCode(UInt32(0xC0 + value - 280), length: 8)
            }
        }

        mutating func flush() {
            if bitCount > 0 { bytes.append(UInt8(bitBuffer & 0xFF)) }
            bitBuffer = 0
            bitCount = 0
        }
    }

    static let lengthBase: [Int] = [3, 4, 5, 6, 7, 8, 9, 10, 11, 13, 15, 17, 19, 23, 27, 31, 35, 43, 51, 59, 67, 83, 99, 115, 131, 163, 195, 227, 258]
    static let lengthExtra: [UInt32] = [0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 2, 2, 2, 2, 3, 3, 3, 3, 4, 4, 4, 4, 5, 5, 5, 5, 0]
    static let distBase: [Int] = [1, 2, 3, 4, 5, 7, 9, 13, 17, 25, 33, 49, 65, 97, 129, 193, 257, 385, 513, 769, 1025, 1537, 2049,
                                  3073, 4097, 6145, 8193, 12289, 16385, 24577]
    static let distExtra: [UInt32] = [0, 0, 0, 0, 1, 1, 2, 2, 3, 3, 4, 4, 5, 5, 6, 6, 7, 7, 8, 8, 9, 9, 10, 10, 11, 11, 12, 12, 13, 13]

    private static func writeMatch(length: Int, distance: Int, into out: inout BitWriter) {
        var li = lengthBase.count - 1
        while lengthBase[li] > length { li -= 1 }
        out.writeLiteral(257 + li)
        if lengthExtra[li] > 0 { out.write(UInt32(length - lengthBase[li]), count: lengthExtra[li]) }
        var di = distBase.count - 1
        while distBase[di] > distance { di -= 1 }
        out.writeCode(UInt32(di), length: 5)
        if distExtra[di] > 0 { out.write(UInt32(distance - distBase[di]), count: distExtra[di]) }
    }

    private static func compress(_ input: [UInt8], into out: inout BitWriter) {
        let n = input.count
        guard n > 0 else { return }
        let window = 32768, hashSize = 1 << 15, maxChain = 48, maxLength = 258
        var head = [Int32](repeating: -1, count: hashSize)
        var prev = [Int32](repeating: -1, count: window)
        input.withUnsafeBufferPointer { p in
            func hash(_ i: Int) -> Int {
                (Int(p[i]) << 10 ^ Int(p[i + 1]) << 5 ^ Int(p[i + 2])) & (hashSize - 1)
            }
            func insert(_ i: Int) {
                guard i + 2 < n else { return }
                let h = hash(i)
                prev[i & (window - 1)] = head[h]
                head[h] = Int32(i)
            }
            var i = 0
            while i < n {
                var bestLength = 0, bestDistance = 0
                if i + 2 < n {
                    var candidate = Int(head[hash(i)])
                    var chain = 0
                    let limit = min(maxLength, n - i)
                    while candidate >= 0, i - candidate <= window, chain < maxChain {
                        if p[candidate + bestLength] == p[i + bestLength] || bestLength == 0 {
                            var l = 0
                            while l < limit, p[candidate + l] == p[i + l] { l += 1 }
                            if l > bestLength {
                                bestLength = l
                                bestDistance = i - candidate
                                if l == limit { break }
                            }
                        }
                        let next = Int(prev[candidate & (window - 1)])
                        if next >= candidate { break }
                        candidate = next
                        chain += 1
                    }
                }
                if bestLength >= 3 {
                    writeMatch(length: bestLength, distance: bestDistance, into: &out)
                    for k in 0..<bestLength { insert(i + k) }
                    i += bestLength
                } else {
                    out.writeLiteral(Int(p[i]))
                    insert(i)
                    i += 1
                }
            }
        }
    }
}
