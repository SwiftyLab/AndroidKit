import Foundation

/// One DER element: its tag, its contents, and the whole encoding (tag, length and contents).
struct DERElement {
    let tag: UInt8
    let contents: ArraySlice<UInt8>
    let encoded: ArraySlice<UInt8>

    var isConstructed: Bool { tag & 0x20 != 0 }

    /// The elements inside a constructed element (a SEQUENCE, a SET or an explicit tag).
    func children() throws -> [DERElement] {
        var reader = DERReader(contents)
        var result: [DERElement] = []
        while !reader.isAtEnd { result.append(try reader.next()) }
        return result
    }

    /// The bytes of a BIT STRING with no unused bits.
    func bitStringBytes() throws -> ArraySlice<UInt8> {
        guard tag == DERTag.bitString, let first = contents.first, first == 0 else { throw DERError.malformed }
        return contents.dropFirst()
    }

    /// An OBJECT IDENTIFIER in dotted form.
    func objectIdentifier() throws -> String {
        guard tag == DERTag.objectIdentifier, !contents.isEmpty else { throw DERError.malformed }
        var parts: [UInt64] = []
        var value: UInt64 = 0
        for byte in contents {
            guard value >> 56 == 0 else { throw DERError.malformed }
            value = value << 7 | UInt64(byte & 0x7F)
            if byte & 0x80 == 0 {
                parts.append(value)
                value = 0
            }
        }
        guard contents.last.map({ $0 & 0x80 == 0 }) == true, let first = parts.first else { throw DERError.malformed }
        let head: [UInt64] = first < 40 ? [0, first] : first < 80 ? [1, first - 40] : [2, first - 80]
        return (head + parts.dropFirst()).map(String.init).joined(separator: ".")
    }

    /// A BOOLEAN.
    func boolean() throws -> Bool {
        guard tag == DERTag.boolean, contents.count == 1 else { throw DERError.malformed }
        return contents.first != 0
    }

    /// A small non-negative INTEGER.
    func integer() throws -> Int {
        guard tag == DERTag.integer, !contents.isEmpty, contents.count <= 8, contents.first! & 0x80 == 0 else {
            throw DERError.malformed
        }
        return contents.reduce(0) { $0 << 8 | Int($1) }
    }

    /// A string type's text (UTF8String, PrintableString, IA5String, TeletexString, BMPString, UniversalString).
    func string() -> String? {
        switch tag {
        case 0x0C, 0x13, 0x16, 0x12, 0x1A, 0x81, 0x82, 0x86:
            return String(decoding: contents, as: UTF8.self)
        case 0x14:
            return String(contents.map { Character(Unicode.Scalar($0)) })
        case 0x1E:
            guard contents.count % 2 == 0 else { return nil }
            let units = stride(from: contents.startIndex, to: contents.endIndex, by: 2).map {
                UInt16(contents[$0]) << 8 | UInt16(contents[$0 + 1])
            }
            return String(decoding: units, as: UTF16.self)
        case 0x1C:
            guard contents.count % 4 == 0 else { return nil }
            var scalars = String.UnicodeScalarView()
            for index in stride(from: contents.startIndex, to: contents.endIndex, by: 4) {
                let value = contents[index..<(index + 4)].reduce(UInt32(0)) { $0 << 8 | UInt32($1) }
                guard let scalar = Unicode.Scalar(value) else { return nil }
                scalars.append(scalar)
            }
            return String(scalars)
        default:
            return nil
        }
    }

    /// A UTCTime or GeneralizedTime.
    func time() throws -> Date {
        let text = String(decoding: contents, as: UTF8.self)
        guard text.hasSuffix("Z") else { throw DERError.malformed }
        var digits = String(text.dropLast())
        if tag == DERTag.utcTime {
            guard digits.count == 12, let year = Int(digits.prefix(2)) else { throw DERError.malformed }
            digits = (year >= 50 ? "19" : "20") + digits
        } else if tag == DERTag.generalizedTime {
            if let dot = digits.firstIndex(of: ".") { digits = String(digits[..<dot]) }
        } else {
            throw DERError.malformed
        }
        guard digits.count == 14, digits.allSatisfy(\.isASCII), digits.allSatisfy(\.isNumber) else { throw DERError.malformed }
        let numbers = stride(from: 0, to: 14, by: 2).map { offset -> Int in
            let start = digits.index(digits.startIndex, offsetBy: offset)
            return Int(digits[start..<digits.index(start, offsetBy: 2)])!
        }
        var components = DateComponents()
        components.year = numbers[0] * 100 + numbers[1]
        components.month = numbers[2]
        components.day = numbers[3]
        components.hour = numbers[4]
        components.minute = numbers[5]
        components.second = numbers[6]
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        guard let date = calendar.date(from: components) else { throw DERError.malformed }
        return date
    }
}

enum DERTag {
    static let boolean: UInt8 = 0x01
    static let integer: UInt8 = 0x02
    static let bitString: UInt8 = 0x03
    static let octetString: UInt8 = 0x04
    static let null: UInt8 = 0x05
    static let objectIdentifier: UInt8 = 0x06
    static let utf8String: UInt8 = 0x0C
    static let utcTime: UInt8 = 0x17
    static let generalizedTime: UInt8 = 0x18
    static let sequence: UInt8 = 0x30
    static let set: UInt8 = 0x31
}

enum DERError: Error { case malformed }

/// Reads DER elements one after another.
struct DERReader {
    private var bytes: ArraySlice<UInt8>

    init(_ bytes: ArraySlice<UInt8>) { self.bytes = bytes }
    init(_ data: Data) { bytes = ArraySlice([UInt8](data)) }

    var isAtEnd: Bool { bytes.isEmpty }

    mutating func next() throws -> DERElement {
        let start = bytes.startIndex
        guard bytes.count >= 2 else { throw DERError.malformed }
        let tag = bytes[start]
        // Multi-byte tags don't occur in what's read here.
        guard tag & 0x1F != 0x1F else { throw DERError.malformed }
        var index = start + 1
        let first = bytes[index]
        index += 1
        var length = 0
        if first < 0x80 {
            length = Int(first)
        } else {
            let count = Int(first & 0x7F)
            guard count > 0, count <= 4, bytes.endIndex - index >= count else { throw DERError.malformed }
            for _ in 0..<count {
                length = length << 8 | Int(bytes[index])
                index += 1
            }
            guard length >= 0x80 else { throw DERError.malformed }
        }
        guard bytes.endIndex - index >= length else { throw DERError.malformed }
        let element = DERElement(tag: tag, contents: bytes[index..<(index + length)], encoded: bytes[start..<(index + length)])
        bytes = bytes[(index + length)...]
        return element
    }

    /// The next element, which must have `tag`.
    mutating func next(_ tag: UInt8) throws -> DERElement {
        let element = try next()
        guard element.tag == tag else { throw DERError.malformed }
        return element
    }

    /// The next element if it has `tag`, otherwise nil (and nothing is read).
    mutating func optional(_ tag: UInt8) throws -> DERElement? {
        guard let first = bytes.first, first == tag else { return nil }
        return try next()
    }

    /// One element that must fill `data` exactly.
    static func single(_ bytes: ArraySlice<UInt8>) throws -> DERElement {
        var reader = DERReader(bytes)
        let element = try reader.next()
        guard reader.isAtEnd else { throw DERError.malformed }
        return element
    }
}

/// DER encoding, for the few structures written here.
enum DER {
    static func encode(_ tag: UInt8, _ contents: [UInt8]) -> [UInt8] {
        var out = [tag]
        let count = contents.count
        if count < 0x80 {
            out.append(UInt8(count))
        } else {
            var lengthBytes: [UInt8] = []
            var remaining = count
            while remaining > 0 {
                lengthBytes.insert(UInt8(remaining & 0xFF), at: 0)
                remaining >>= 8
            }
            out.append(0x80 | UInt8(lengthBytes.count))
            out += lengthBytes
        }
        return out + contents
    }

    static func sequence(_ parts: [[UInt8]]) -> [UInt8] { encode(DERTag.sequence, parts.flatMap { $0 }) }

    /// A non-negative INTEGER from big-endian magnitude bytes.
    static func integer(_ magnitude: [UInt8]) -> [UInt8] {
        var bytes = Array(magnitude.drop { $0 == 0 })
        if bytes.isEmpty { bytes = [0] }
        if bytes[0] & 0x80 != 0 { bytes.insert(0, at: 0) }
        return encode(DERTag.integer, bytes)
    }

    static func objectIdentifier(_ dotted: String) -> [UInt8] {
        let parts = dotted.split(separator: ".").compactMap { UInt64($0) }
        guard parts.count >= 2 else { return encode(DERTag.objectIdentifier, []) }
        var body: [UInt8] = []
        for value in [parts[0] * 40 + parts[1]] + parts.dropFirst(2) {
            var chunk: [UInt8] = [UInt8(value & 0x7F)]
            var rest = value >> 7
            while rest > 0 {
                chunk.insert(UInt8(rest & 0x7F) | 0x80, at: 0)
                rest >>= 7
            }
            body += chunk
        }
        return encode(DERTag.objectIdentifier, body)
    }

    static func bitString(_ bytes: [UInt8]) -> [UInt8] { encode(DERTag.bitString, [0] + bytes) }
}

/// PEM blocks' contents, for text that holds certificates.
enum PEM {
    /// The DER of every block labeled `label` in `text`, in order.
    static func blocks(_ text: String, label: String = "CERTIFICATE") -> [Data] {
        let begin = "-----BEGIN \(label)-----"
        let end = "-----END \(label)-----"
        var result: [Data] = []
        var rest = Substring(text)
        while let start = rest.range(of: begin), let stop = rest.range(of: end, range: start.upperBound..<rest.endIndex) {
            let body = rest[start.upperBound..<stop.lowerBound].filter { !$0.isWhitespace }
            if let data = Data(base64Encoded: String(body)) { result.append(data) }
            rest = rest[stop.upperBound...]
        }
        return result
    }
}
