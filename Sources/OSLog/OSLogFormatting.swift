// Formatting options for interpolated numbers, Booleans, raw bytes and column alignment.

#if canImport(Darwin)
import Darwin
#elseif canImport(Android)
import Android
#elseif canImport(Glibc)
import Glibc
#elseif canImport(Musl)
import Musl
#endif

/// How an interpolated integer is written.
///
/// Counts given as arguments (`minDigits:`) are autoclosures, as on Apple's platforms, read when the message is
/// written.
public struct OSLogIntegerFormatting: @unchecked Sendable {
    enum Radix: Sendable, Equatable { case decimal, hex, octal }

    let radix: Radix
    let explicitPositiveSign: Bool
    let includePrefix: Bool
    let uppercase: Bool
    let minDigits: () -> Int

    private init(radix: Radix, explicitPositiveSign: Bool, includePrefix: Bool, uppercase: Bool, minDigits: @escaping () -> Int = { 0 }) {
        self.radix = radix
        self.explicitPositiveSign = explicitPositiveSign
        self.includePrefix = includePrefix
        self.uppercase = uppercase
        self.minDigits = minDigits
    }

    /// Base 10, e.g. `42`.
    public static var decimal: OSLogIntegerFormatting { .decimal() }
    /// Base 16 in lowercase without a prefix, e.g. `2a`.
    public static var hex: OSLogIntegerFormatting { .hex() }
    /// Base 8 without a prefix, e.g. `52`.
    public static var octal: OSLogIntegerFormatting { .octal() }

    /// Base 10, with `+` before positive numbers if asked.
    public static func decimal(explicitPositiveSign: Bool = false) -> OSLogIntegerFormatting {
        OSLogIntegerFormatting(radix: .decimal, explicitPositiveSign: explicitPositiveSign, includePrefix: false, uppercase: false)
    }

    /// Base 10, padded with zeros to at least `minDigits` digits.
    public static func decimal(explicitPositiveSign: Bool = false, minDigits: @autoclosure @escaping () -> Int) -> OSLogIntegerFormatting {
        OSLogIntegerFormatting(radix: .decimal, explicitPositiveSign: explicitPositiveSign, includePrefix: false, uppercase: false, minDigits: minDigits)
    }

    /// Base 16, optionally with a `0x` prefix and uppercase digits.
    public static func hex(explicitPositiveSign: Bool = false, includePrefix: Bool = false, uppercase: Bool = false) -> OSLogIntegerFormatting {
        OSLogIntegerFormatting(radix: .hex, explicitPositiveSign: explicitPositiveSign, includePrefix: includePrefix, uppercase: uppercase)
    }

    /// Base 16, padded with zeros to at least `minDigits` digits.
    public static func hex(explicitPositiveSign: Bool = false, includePrefix: Bool = false, uppercase: Bool = false,
                           minDigits: @autoclosure @escaping () -> Int) -> OSLogIntegerFormatting {
        OSLogIntegerFormatting(radix: .hex, explicitPositiveSign: explicitPositiveSign, includePrefix: includePrefix, uppercase: uppercase, minDigits: minDigits)
    }

    /// Base 8, optionally with a `0` prefix.
    public static func octal(explicitPositiveSign: Bool = false, includePrefix: Bool = false, uppercase: Bool = false) -> OSLogIntegerFormatting {
        OSLogIntegerFormatting(radix: .octal, explicitPositiveSign: explicitPositiveSign, includePrefix: includePrefix, uppercase: uppercase)
    }

    /// Base 8, padded with zeros to at least `minDigits` digits.
    public static func octal(explicitPositiveSign: Bool = false, includePrefix: Bool = false, uppercase: Bool = false,
                             minDigits: @autoclosure @escaping () -> Int) -> OSLogIntegerFormatting {
        OSLogIntegerFormatting(radix: .octal, explicitPositiveSign: explicitPositiveSign, includePrefix: includePrefix, uppercase: uppercase, minDigits: minDigits)
    }

    /// The printf conversion of a 64-bit value in this format, for the log store's format string.
    func conversion(signed: Bool) -> String {
        let flags = (explicitPositiveSign ? "+" : "") + (includePrefix && radix != .decimal ? "#" : "")
        switch radix {
        case .decimal: return flags + (signed ? "lld" : "llu")
        case .hex: return flags + (uppercase ? "llX" : "llx")
        case .octal: return flags + "llo"
        }
    }

    func format<T: BinaryInteger>(_ value: T) -> String {
        let magnitude = value.magnitude
        var digits: String
        switch radix {
        case .decimal: digits = String(magnitude, radix: 10)
        case .hex: digits = String(magnitude, radix: 16, uppercase: uppercase)
        case .octal: digits = String(magnitude, radix: 8)
        }
        let minDigits = self.minDigits()
        if digits.count < minDigits { digits = String(repeating: "0", count: minDigits - digits.count) + digits }
        if includePrefix {
            switch radix {
            case .decimal: break
            case .hex: digits = (uppercase ? "0X" : "0x") + digits
            case .octal: if !digits.hasPrefix("0") { digits = "0" + digits }
            }
        }
        if value < 0 { return "-" + digits }
        return explicitPositiveSign ? "+" + digits : digits
    }
}

/// How an interpolated floating-point number is written. A `precision:` argument is an autoclosure, as on Apple's
/// platforms, read when the message is written.
public struct OSLogFloatFormatting: @unchecked Sendable {
    enum Style: Sendable, Equatable { case fixed, hex, exponential, hybrid }

    let style: Style
    let precision: (() -> Int)?
    let explicitPositiveSign: Bool
    let uppercase: Bool

    /// Fixed-point with six decimal places, e.g. `3.141593`.
    public static var fixed: OSLogFloatFormatting { .fixed() }
    /// Hexadecimal floating point, e.g. `0x1.8p+1`.
    public static var hex: OSLogFloatFormatting { .hex() }
    /// Scientific notation, e.g. `3.141593e+00`.
    public static var exponential: OSLogFloatFormatting { .exponential() }
    /// Fixed-point or scientific notation, whichever is shorter, e.g. `3.14159`.
    public static var hybrid: OSLogFloatFormatting { .hybrid() }

    /// Fixed-point with `precision` decimal places.
    public static func fixed(precision: @autoclosure @escaping () -> Int, explicitPositiveSign: Bool = false, uppercase: Bool = false) -> OSLogFloatFormatting {
        OSLogFloatFormatting(style: .fixed, precision: precision, explicitPositiveSign: explicitPositiveSign, uppercase: uppercase)
    }

    /// Fixed-point with six decimal places, with the sign and case options.
    public static func fixed(explicitPositiveSign: Bool = false, uppercase: Bool = false) -> OSLogFloatFormatting {
        OSLogFloatFormatting(style: .fixed, precision: nil, explicitPositiveSign: explicitPositiveSign, uppercase: uppercase)
    }

    /// Hexadecimal floating point, with the sign and case options.
    public static func hex(explicitPositiveSign: Bool = false, uppercase: Bool = false) -> OSLogFloatFormatting {
        OSLogFloatFormatting(style: .hex, precision: nil, explicitPositiveSign: explicitPositiveSign, uppercase: uppercase)
    }

    /// Scientific notation with `precision` digits after the point.
    public static func exponential(precision: @autoclosure @escaping () -> Int, explicitPositiveSign: Bool = false, uppercase: Bool = false) -> OSLogFloatFormatting {
        OSLogFloatFormatting(style: .exponential, precision: precision, explicitPositiveSign: explicitPositiveSign, uppercase: uppercase)
    }

    /// Scientific notation, with the sign and case options.
    public static func exponential(explicitPositiveSign: Bool = false, uppercase: Bool = false) -> OSLogFloatFormatting {
        OSLogFloatFormatting(style: .exponential, precision: nil, explicitPositiveSign: explicitPositiveSign, uppercase: uppercase)
    }

    /// Fixed-point or scientific notation with `precision` significant digits.
    public static func hybrid(precision: @autoclosure @escaping () -> Int, explicitPositiveSign: Bool = false, uppercase: Bool = false) -> OSLogFloatFormatting {
        OSLogFloatFormatting(style: .hybrid, precision: precision, explicitPositiveSign: explicitPositiveSign, uppercase: uppercase)
    }

    /// Fixed-point or scientific notation, with the sign and case options.
    public static func hybrid(explicitPositiveSign: Bool = false, uppercase: Bool = false) -> OSLogFloatFormatting {
        OSLogFloatFormatting(style: .hybrid, precision: nil, explicitPositiveSign: explicitPositiveSign, uppercase: uppercase)
    }

    /// The printf conversion, for the log store's format string.
    var conversion: String {
        let letter: String
        switch style {
        case .fixed: letter = "f"
        case .hex: letter = "a"
        case .exponential: letter = "e"
        case .hybrid: letter = "g"
        }
        return (explicitPositiveSign ? "+" : "") + (uppercase ? letter.uppercased() : letter)
    }

    func format(_ value: Double) -> String {
        var spec = "%"
        if explicitPositiveSign { spec += "+" }
        if let precision { spec += ".\(max(0, precision()))" }
        let conversion: String
        switch style {
        case .fixed: conversion = "f"
        case .hex: conversion = "a"
        case .exponential: conversion = "e"
        case .hybrid: conversion = "g"
        }
        spec += uppercase ? conversion.uppercased() : conversion
        return _cFormat(spec, value)
    }
}

/// How an interpolated Boolean is written.
public struct OSLogBoolFormat: Sendable, Hashable {
    let words: (yes: String, no: String)

    /// `true` or `false`.
    public static let truth = OSLogBoolFormat(words: ("true", "false"))
    /// `YES` or `NO`.
    public static let answer = OSLogBoolFormat(words: ("YES", "NO"))

    public static func == (lhs: OSLogBoolFormat, rhs: OSLogBoolFormat) -> Bool { lhs.words == rhs.words }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(words.yes)
        hasher.combine(words.no)
    }
}

/// Pads an interpolated value to a number of columns (characters).
public struct OSLogStringAlignment: @unchecked Sendable {
    enum Side: Sendable, Equatable { case left, right }

    let side: Side
    /// Read when the message is written, as on Apple's platforms.
    let columns: () -> Int

    /// No padding.
    public static var none: OSLogStringAlignment { OSLogStringAlignment(side: .left, columns: { 0 }) }

    /// Padded with spaces before the value, to at least `columns` characters.
    public static func right(columns: @autoclosure @escaping () -> Int) -> OSLogStringAlignment { OSLogStringAlignment(side: .right, columns: columns) }
    /// Padded with spaces after the value, to at least `columns` characters.
    public static func left(columns: @autoclosure @escaping () -> Int) -> OSLogStringAlignment { OSLogStringAlignment(side: .left, columns: columns) }

    func apply(_ text: String) -> String {
        let columns = self.columns()
        let count = text.count
        guard columns > count else { return text }
        let padding = String(repeating: " ", count: columns - count)
        return side == .right ? padding + text : text + padding
    }
}

/// Extended ways of writing an interpolated `Int32`.
///
/// These are rendered as text here, approximating what Apple's log viewers show. `darwinErrno` and
/// `darwinSignal` use the descriptions of the platform the app runs on (Android's errno and signal
/// numbers mostly match Darwin's for the common values, not all), and `machErrno`, which has no
/// equivalent off Apple's platforms, is written as a hexadecimal number.
public enum OSLogInt32ExtendedFormat: Hashable, Sendable {
    /// An IPv4 address in network byte order, e.g. `192.168.0.1`.
    case ipv4Address
    /// A time as seconds since 1970, in UTC, e.g. `2024-05-01 12:00:00+0000`.
    case secondsSince1970
    /// An errno value with its description, e.g. `[2: No such file or directory]`.
    case darwinErrno
    /// File mode bits, e.g. `drwxr-xr-x`.
    case darwinMode
    /// A signal number with its description, e.g. `[11: Segmentation fault]`.
    case darwinSignal
    /// A Mach error code, e.g. `0x10000003`.
    case machErrno
    /// A bit rate in powers of 1000, e.g. `1.5 Mbps`.
    case bitrate
    /// A bit rate in powers of 1024, e.g. `1.5 Mibps`.
    case bitrateIEC
    /// A byte count in powers of 1000, e.g. `1.5 MB`.
    case byteCount
    /// A byte count in powers of 1024, e.g. `1.5 MiB`.
    case byteCountIEC
    /// `true` or `false`.
    case truth
    /// `YES` or `NO`.
    case answer

    func format(_ value: Int32) -> String {
        switch self {
        case .ipv4Address:
            return withUnsafeBytes(of: value) { $0.map { String($0) }.joined(separator: ".") }
        case .secondsSince1970: return _utcTimestamp(Int(value))
        case .darwinErrno: return "[\(value): \(_cDescription(strerror(value)) ?? "Unknown error")]"
        case .darwinMode: return _fileMode(UInt32(bitPattern: value))
        case .darwinSignal: return "[\(value): \(_cDescription(strsignal(value)) ?? "Unknown signal")]"
        case .machErrno: return "0x" + String(UInt32(bitPattern: value), radix: 16)
        case .bitrate: return _scaled(Double(value), base: 1000, units: ["bps", "kbps", "Mbps", "Gbps", "Tbps"])
        case .bitrateIEC: return _scaled(Double(value), base: 1024, units: ["bps", "Kibps", "Mibps", "Gibps", "Tibps"])
        case .byteCount: return _scaled(Double(value), base: 1000, units: ["bytes", "KB", "MB", "GB", "TB"])
        case .byteCountIEC: return _scaled(Double(value), base: 1024, units: ["bytes", "KiB", "MiB", "GiB", "TiB"])
        case .truth: return value != 0 ? "true" : "false"
        case .answer: return value != 0 ? "YES" : "NO"
        }
    }
}

/// Extended ways of writing an interpolated `Int`, as for ``OSLogInt32ExtendedFormat``.
public enum OSLogIntExtendedFormat: Hashable, Sendable {
    /// A bit rate in powers of 1000, e.g. `1.5 Mbps`.
    case bitrate
    /// A bit rate in powers of 1024, e.g. `1.5 Mibps`.
    case bitrateIEC
    /// A byte count in powers of 1000, e.g. `1.5 MB`.
    case byteCount
    /// A byte count in powers of 1024, e.g. `1.5 MiB`.
    case byteCountIEC
    /// A time as seconds since 1970, in UTC, e.g. `2024-05-01 12:00:00+0000`.
    case secondsSince1970

    func format(_ value: Int) -> String {
        switch self {
        case .bitrate: _scaled(Double(value), base: 1000, units: ["bps", "kbps", "Mbps", "Gbps", "Tbps", "Pbps"])
        case .bitrateIEC: _scaled(Double(value), base: 1024, units: ["bps", "Kibps", "Mibps", "Gibps", "Tibps", "Pibps"])
        case .byteCount: _scaled(Double(value), base: 1000, units: ["bytes", "KB", "MB", "GB", "TB", "PB"])
        case .byteCountIEC: _scaled(Double(value), base: 1024, units: ["bytes", "KiB", "MiB", "GiB", "TiB", "PiB"])
        case .secondsSince1970: _utcTimestamp(value)
        }
    }
}

/// How the bytes of an interpolated buffer or pointer are written.
///
/// `ipv6Address` and `uuid` apply to 16 bytes, and write other lengths in hexadecimal. `timeval`,
/// `timespec` and `sockaddr`, whose layouts differ between platforms, are written in hexadecimal here.
public enum OSLogPointerFormat: Hashable, Sendable {
    /// An IPv6 address as eight colon-separated groups, e.g. `fe80:0000:…:0001` (without `::` shortening).
    case ipv6Address
    /// A `timeval` (written in hexadecimal here).
    case timeval
    /// A `timespec` (written in hexadecimal here).
    case timespec
    /// A UUID, e.g. `E621E1F8-C36C-495A-93FC-0C247A3E6E5F`.
    case uuid
    /// A socket address (written in hexadecimal here).
    case sockaddr
    /// The bytes in hexadecimal, e.g. `0a1b2c`.
    case none

    func format(_ buffer: UnsafeRawBufferPointer) -> String {
        func hex(_ bytes: some Sequence<UInt8>, uppercase: Bool = false) -> String {
            bytes.map { byte in
                let digits = String(byte, radix: 16, uppercase: uppercase)
                return byte < 16 ? "0" + digits : digits
            }.joined()
        }
        let bytes = Array(buffer)
        switch self {
        case .uuid where bytes.count == 16:
            return [0..<4, 4..<6, 6..<8, 8..<10, 10..<16].map { hex(bytes[$0], uppercase: true) }.joined(separator: "-")
        case .ipv6Address where bytes.count == 16:
            return stride(from: 0, to: 16, by: 2).map { hex(bytes[$0..<($0 + 2)]) }.joined(separator: ":")
        default:
            return hex(bytes)
        }
    }
}

/// `value` divided by the largest power of `base` that leaves at least 1, with one decimal place, and the
/// unit for that power; values below `base` are written whole.
func _scaled(_ value: Double, base: Double, units: [String]) -> String {
    var scaled = value
    var unit = 0
    while abs(scaled) >= base && unit < units.count - 1 {
        scaled /= base
        unit += 1
    }
    let number = unit == 0 ? String(Int64(value)) : _cFormat("%.1f", scaled)
    return number + " " + units[unit]
}

/// `seconds` since 1970 as a UTC date and time, e.g. `2024-05-01 12:00:00+0000`.
func _utcTimestamp(_ seconds: Int) -> String {
    var time = time_t(seconds)
    var parts = tm()
    guard gmtime_r(&time, &parts) != nil else { return String(seconds) }
    var buffer = [CChar](repeating: 0, count: 64)
    let count = strftime(&buffer, buffer.count, "%Y-%m-%d %H:%M:%S+0000", &parts)
    return count > 0 ? _string(fromNulTerminated: buffer) : String(seconds)
}

/// File mode bits as `ls -l` writes them, e.g. `-rw-r--r--`.
func _fileMode(_ mode: UInt32) -> String {
    let kind: Character
    switch mode & 0o170000 {
    case 0o040000: kind = "d"
    case 0o120000: kind = "l"
    case 0o100000: kind = "-"
    case 0o020000: kind = "c"
    case 0o060000: kind = "b"
    case 0o010000: kind = "p"
    case 0o140000: kind = "s"
    default: kind = "?"
    }
    var text = String(kind)
    // Owner, group, others: read, write, and execute or its special form (setuid, setgid, sticky).
    for (shift, special, specialMark) in [(6, 0o4000, "s"), (3, 0o2000, "s"), (0, 0o1000, "t")] as [(UInt32, UInt32, String)] {
        let bits = (mode >> shift) & 0o7
        text += bits & 0o4 != 0 ? "r" : "-"
        text += bits & 0o2 != 0 ? "w" : "-"
        let executable = bits & 0o1 != 0
        if mode & special != 0 {
            text += executable ? specialMark : specialMark.uppercased()
        } else {
            text += executable ? "x" : "-"
        }
    }
    return text
}

/// A C string the C library returns, as a `String`.
func _cDescription(_ pointer: UnsafePointer<CChar>?) -> String? {
    pointer.map { String(cString: $0) }
}

func _cDescription(_ pointer: UnsafeMutablePointer<CChar>?) -> String? {
    pointer.map { String(cString: $0) }
}
