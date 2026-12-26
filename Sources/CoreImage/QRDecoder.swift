// A QR code reader (ISO/IEC 18004) for CIDetector: a symbol's modules to its message, with Reed-Solomon error
// correction, and the symbols in a grayscale image, found by their three finder patterns.
import Foundation

extension QRCode {
    /// A symbol read from its modules.
    struct Decoded: Equatable {
        var version: Int
        var level: Level
        var mask: Int
        /// The data codewords after error correction.
        var dataCodewords: [UInt8]
        /// The message's bytes as text, or nil when the bytes aren't text in a known encoding.
        var message: String?
    }

    // MARK: Format and version information

    /// The 15-bit format word of a level and mask, as the encoder writes it.
    static func formatWord(level: Level, mask: Int) -> Int {
        let data = level.formatBits << 3 | mask
        var rem = data
        for _ in 0..<10 { rem = (rem << 1) ^ ((rem >> 9) * 0x537) }
        return (data << 10 | rem) ^ 0x5412
    }

    /// The 18-bit version word of versions 7 and up.
    static func versionWord(_ version: Int) -> Int {
        var rem = version
        for _ in 0..<12 { rem = (rem << 1) ^ ((rem >> 11) * 0x1F25) }
        return version << 12 | rem
    }

    /// The level and mask whose format word is nearest `word`, within three bits.
    static func format(nearest words: [Int]) -> (Level, Int)? {
        var best: (Level, Int)?
        var bestDistance = 4
        for level in [Level.low, .medium, .quartile, .high] {
            for mask in 0..<8 {
                let expected = formatWord(level: level, mask: mask)
                for word in words {
                    let distance = (expected ^ word).nonzeroBitCount
                    if distance < bestDistance { bestDistance = distance; best = (level, mask) }
                }
            }
        }
        return best
    }

    /// The version whose version word is nearest `word`, within three bits.
    static func version(nearest words: [Int]) -> Int? {
        var best: Int?
        var bestDistance = 4
        for version in 7...40 {
            let expected = versionWord(version)
            for word in words {
                let distance = (expected ^ word).nonzeroBitCount
                if distance < bestDistance { bestDistance = distance; best = version }
            }
        }
        return best
    }

    /// The version a symbol of `size` modules says it is (its version information, for 7 and up); nil when it
    /// can't be read.
    static func readVersion(size: Int, dark: (Int, Int) -> Bool) -> Int? {
        guard size >= 21, (size - 17) % 4 == 0 else { return nil }
        let estimate = (size - 17) / 4
        guard estimate >= 7 else { return estimate }
        var first = 0, second = 0
        for i in stride(from: 17, through: 0, by: -1) {
            let a = size - 11 + i % 3, b = i / 3
            first = first << 1 | (dark(a, b) ? 1 : 0)
            second = second << 1 | (dark(b, a) ? 1 : 0)
        }
        return version(nearest: [first, second])
    }

    // MARK: Modules to message

    /// Reads a symbol of `size`×`size` modules (`dark(x, y)`, from the top left). Nil when it isn't a QR code
    /// that can be corrected.
    static func decode(size: Int, dark: (Int, Int) -> Bool) -> Decoded? {
        guard size >= 21, size <= 177, (size - 17) % 4 == 0 else { return nil }
        let version = (size - 17) / 4
        var first = 0, second = 0
        // The format bits in the order the encoder writes them (bit 0 first), read back into words.
        var firstBits: [(Int, Int)] = (0...5).map { (8, $0) } + [(8, 7), (8, 8), (7, 8)]
        firstBits += (9..<15).map { (14 - $0, 8) }
        let secondBits: [(Int, Int)] = (0..<8).map { (size - 1 - $0, 8) } + (8..<15).map { (8, size - 15 + $0) }
        for (i, position) in firstBits.enumerated() where dark(position.0, position.1) { first |= 1 << i }
        for (i, position) in secondBits.enumerated() where dark(position.0, position.1) { second |= 1 << i }
        guard let (level, mask) = format(nearest: [first, second]) else { return nil }

        var grid = Grid(version: version)
        grid.drawFunctionPatterns()
        for y in 0..<size {
            for x in 0..<size where !grid.function[y * size + x] { grid.modules[y * size + x] = dark(x, y) }
        }
        grid.applyMask(mask)

        // The codewords, in the encoder's zig-zag order.
        let total = rawDataModules(version) / 8
        var codewords = [UInt8](repeating: 0, count: total)
        var i = 0
        var right = size - 1
        while right >= 1 {
            if right == 6 { right = 5 }
            for vert in 0..<size {
                for j in 0..<2 {
                    let x = right - j
                    let upward = (right + 1) & 2 == 0
                    let y = upward ? size - 1 - vert : vert
                    if !grid.function[y * size + x], i < total * 8 {
                        if grid.modules[y * size + x] { codewords[i >> 3] |= 1 << (7 - UInt8(i & 7)) }
                        i += 1
                    }
                }
            }
            right -= 2
        }

        // Undo the interleaving, then correct each block.
        let blocks = blockCount[level.rawValue][version], ecc = eccPerBlock[level.rawValue][version]
        let shortBlocks = blocks - total % blocks, shortLength = total / blocks
        let dataLengths = (0..<blocks).map { shortLength - ecc + ($0 < shortBlocks ? 0 : 1) }
        var blockData = dataLengths.map { [UInt8](repeating: 0, count: $0 + ecc) }
        var k = 0
        for index in 0..<(dataLengths.max() ?? 0) {
            for b in 0..<blocks where index < dataLengths[b] {
                blockData[b][index] = codewords[k]
                k += 1
            }
        }
        for index in 0..<ecc {
            for b in 0..<blocks {
                blockData[b][dataLengths[b] + index] = codewords[k]
                k += 1
            }
        }
        var data: [UInt8] = []
        for b in 0..<blocks {
            guard let corrected = ReedSolomon.correct(blockData[b], eccCount: ecc) else { return nil }
            data += corrected.prefix(dataLengths[b])
        }
        return Decoded(version: version, level: level, mask: mask, dataCodewords: data,
                       message: Segments.text(data, version: version))
    }

    // MARK: Segments

    enum Segments {
        static let alphanumeric = Array("0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ $%*+-./:")

        /// The message the data codewords hold: numeric, alphanumeric, byte and kanji segments, with ECI for the
        /// byte segments' encoding (UTF-8 when there's none and the bytes are UTF-8, else ISO 8859-1).
        static func text(_ data: [UInt8], version: Int) -> String? {
            var reader = BitReader(bytes: data)
            var result = ""
            var eci: Int?
            let tier = version <= 9 ? 0 : version <= 26 ? 1 : 2
            while reader.remaining >= 4 {
                let mode = reader.read(4)
                switch mode {
                case 0: return result
                case 1:  // numeric
                    var count = reader.read([10, 12, 14][tier])
                    while count >= 3 {
                        guard reader.remaining >= 10 else { return nil }
                        let value = reader.read(10)
                        guard value < 1000 else { return nil }
                        result += String(format: "%03d", value)
                        count -= 3
                    }
                    if count == 2 {
                        let value = reader.read(7)
                        guard value < 100 else { return nil }
                        result += String(format: "%02d", value)
                    } else if count == 1 {
                        let value = reader.read(4)
                        guard value < 10 else { return nil }
                        result += String(value)
                    }
                case 2:  // alphanumeric
                    var count = reader.read([9, 11, 13][tier])
                    while count >= 2 {
                        guard reader.remaining >= 11 else { return nil }
                        let value = reader.read(11)
                        guard value / 45 < 45 else { return nil }
                        result.append(alphanumeric[value / 45])
                        result.append(alphanumeric[value % 45])
                        count -= 2
                    }
                    if count == 1 {
                        let value = reader.read(6)
                        guard value < 45 else { return nil }
                        result.append(alphanumeric[value])
                    }
                case 4:  // bytes
                    let count = reader.read([8, 16, 16][tier])
                    guard reader.remaining >= count * 8 else { return nil }
                    let bytes = (0..<count).map { _ in UInt8(reader.read(8)) }
                    guard let text = string(bytes, eci: eci) else { return nil }
                    result += text
                case 8:  // kanji, as Shift JIS
                    let count = reader.read([8, 10, 12][tier])
                    guard reader.remaining >= count * 13 else { return nil }
                    var bytes: [UInt8] = []
                    for _ in 0..<count {
                        let value = reader.read(13)
                        var assembled = (value / 0xC0) << 8 | value % 0xC0
                        assembled += assembled < 0x1F00 ? 0x8140 : 0xC140
                        bytes += [UInt8(assembled >> 8), UInt8(assembled & 0xFF)]
                    }
                    guard let text = String(data: Data(bytes), encoding: .shiftJIS) else { return nil }
                    result += text
                case 7:  // ECI
                    let first = reader.read(8)
                    if first & 0x80 == 0 { eci = first }
                    else if first & 0xC0 == 0x80 { eci = (first & 0x3F) << 8 | reader.read(8) }
                    else { eci = (first & 0x1F) << 16 | reader.read(16) }
                case 3:  // structured append: the symbol's place in the sequence and the parity
                    _ = reader.read(16)
                case 5:  // FNC1 in the first position
                    break
                case 9:  // FNC1 in the second position, with its application indicator
                    _ = reader.read(8)
                default:
                    return nil
                }
            }
            return result
        }

        static func string(_ bytes: [UInt8], eci: Int?) -> String? {
            let data = Data(bytes)
            switch eci {
            case 26?: return String(data: data, encoding: .utf8)
            case 3?, 1?: return String(data: data, encoding: .isoLatin1)
            case 20?: return String(data: data, encoding: .shiftJIS)
            case 25?: return String(data: data, encoding: .utf16BigEndian)
            default: return String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1)
            }
        }
    }

    struct BitReader {
        let bytes: [UInt8]
        var offset = 0
        var remaining: Int { bytes.count * 8 - offset }

        init(bytes: [UInt8]) { self.bytes = bytes }

        /// The next `count` bits as a number; zeros past the end.
        mutating func read(_ count: Int) -> Int {
            var value = 0
            for _ in 0..<count {
                let bit = offset < bytes.count * 8 ? Int(bytes[offset >> 3] >> (7 - UInt8(offset & 7))) & 1 : 0
                value = value << 1 | bit
                offset += 1
            }
            return value
        }
    }
}

/// Reed-Solomon decoding over GF(256) with QR's polynomial (0x11D) and generator roots α⁰, α¹, ….
enum ReedSolomon {
    static let exp: [UInt8] = {
        var table = [UInt8](repeating: 0, count: 512)
        var x = 1
        for i in 0..<255 {
            table[i] = UInt8(x)
            x <<= 1
            if x & 0x100 != 0 { x ^= 0x11D }
        }
        for i in 255..<512 { table[i] = table[i - 255] }
        return table
    }()

    static let log: [Int] = {
        var table = [Int](repeating: 0, count: 256)
        for i in 0..<255 { table[Int(exp[i])] = i }
        return table
    }()

    static func mul(_ a: UInt8, _ b: UInt8) -> UInt8 {
        a == 0 || b == 0 ? 0 : exp[log[Int(a)] + log[Int(b)]]
    }

    static func div(_ a: UInt8, _ b: UInt8) -> UInt8 {
        a == 0 ? 0 : exp[(log[Int(a)] + 255 - log[Int(b)]) % 255]
    }

    /// α to the power `n` (any integer).
    static func power(_ n: Int) -> UInt8 { exp[((n % 255) + 255) % 255] }

    /// A polynomial's value at `x`; coefficients lowest degree first.
    static func evaluate(_ poly: [UInt8], at x: UInt8) -> UInt8 {
        var result: UInt8 = 0
        for coefficient in poly.reversed() { result = mul(result, x) ^ coefficient }
        return result
    }

    /// The block with its errors corrected (up to `eccCount / 2` of them); nil when there are more.
    static func correct(_ block: [UInt8], eccCount: Int) -> [UInt8]? {
        let n = block.count
        // Syndromes: the received polynomial (first byte is the highest degree) at α^i.
        var syndromes = [UInt8](repeating: 0, count: eccCount)
        var clean = true
        for i in 0..<eccCount {
            var value: UInt8 = 0
            let x = power(i)
            for byte in block { value = mul(value, x) ^ byte }
            syndromes[i] = value
            if value != 0 { clean = false }
        }
        if clean { return block }

        // Berlekamp-Massey: the error locator Λ, lowest degree first.
        var locator: [UInt8] = [1], previous: [UInt8] = [1]
        var length = 0, shift = 1
        var lastDiscrepancy: UInt8 = 1
        for step in 0..<eccCount {
            var discrepancy = syndromes[step]
            for i in 1...max(1, length) where i < locator.count { discrepancy ^= mul(locator[i], syndromes[step - i]) }
            if discrepancy == 0 {
                shift += 1
                continue
            }
            let factor = div(discrepancy, lastDiscrepancy)
            var next = locator
            let needed = previous.count + shift
            if next.count < needed { next += [UInt8](repeating: 0, count: needed - next.count) }
            for (i, coefficient) in previous.enumerated() { next[i + shift] ^= mul(factor, coefficient) }
            if 2 * length <= step {
                previous = locator
                length = step + 1 - length
                lastDiscrepancy = discrepancy
                shift = 1
            } else {
                shift += 1
            }
            locator = next
        }
        while locator.count > 1, locator.last == 0 { locator.removeLast() }
        let errorCount = locator.count - 1
        guard errorCount > 0, errorCount * 2 <= eccCount else { return nil }

        // Chien search: an error at degree p (byte n-1-p) makes Λ(α^-p) zero.
        var positions: [Int] = []
        for p in 0..<n where evaluate(locator, at: power(-p)) == 0 { positions.append(p) }
        guard positions.count == errorCount else { return nil }

        // Forney: Ω = S·Λ mod x^eccCount, and the magnitude at X = α^p is X·Ω(X⁻¹)/Λ'(X⁻¹).
        var evaluator = [UInt8](repeating: 0, count: eccCount)
        for (i, s) in syndromes.enumerated() {
            for (j, l) in locator.enumerated() where i + j < eccCount { evaluator[i + j] ^= mul(s, l) }
        }
        var derivative = [UInt8](repeating: 0, count: max(1, locator.count - 1))
        for i in stride(from: 1, to: locator.count, by: 2) { derivative[i - 1] = locator[i] }
        var corrected = block
        for p in positions {
            let xInverse = power(-p)
            let denominator = evaluate(derivative, at: xInverse)
            guard denominator != 0 else { return nil }
            let magnitude = mul(power(p), div(evaluate(evaluator, at: xInverse), denominator))
            corrected[n - 1 - p] ^= magnitude
        }
        // Check the result.
        for i in 0..<eccCount {
            var value: UInt8 = 0
            let x = power(i)
            for byte in corrected { value = mul(value, x) ^ byte }
            if value != 0 { return nil }
        }
        return corrected
    }
}
