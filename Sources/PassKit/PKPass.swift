import UIKit

/// The base of PassKit's pass types.
open class PKObject: NSObject {}

/// The kind of a pass.
public enum PKPassType: UInt, Sendable {
    /// A pass with a barcode or NFC payload, read from a `.pkpass` file.
    case barcode = 0
    /// A card in the device's secure element, such as a payment card.
    case secureElement = 1
    case any = 18446744073709551615

    @available(*, deprecated, renamed: "secureElement")
    public static var payment: PKPassType { .secureElement }
}

/// When a pass is relevant: a moment, or a span of time.
open class PKPassRelevantDate: NSObject {
    open private(set) var date: Date?
    open private(set) var interval: DateInterval?

    init(date: Date?, interval: DateInterval?) {
        self.date = date
        self.interval = interval
        super.init()
    }

    open override var description: String { interval.map { "\($0)" } ?? date.map { "\($0)" } ?? "PKPassRelevantDate()" }
}

/// A Wallet pass, read from a `.pkpass` file: the zip archive of `pass.json`, its images, localized strings, a
/// manifest of the files' SHA-1 hashes and the manifest's signature. `init(data:)` checks that the archive has those
/// and that every file matches the manifest; it can't check the signature against Apple's certificates.
open class PKPass: PKObject {
    let _json: [String: Any]
    let _strings: [String: String]
    let _files: [String: Data]
    /// The `.pkpass` file, to hand to a wallet app.
    let _archive: Data

    /// Reads a `.pkpass` file. Throws `PKPassKitError` `.invalidDataError` for a file that isn't a pass, or misses
    /// keys every pass has, `.unsupportedVersionError` for a `formatVersion` other than 1, and `.invalidSignature`
    /// when the manifest or signature is missing or a file doesn't match the manifest.
    public init(data: Data) throws {
        let files: [String: Data]
        do {
            files = try _ZipArchive.entries(of: data)
        } catch {
            throw PKPassKitError(.invalidDataError)
        }
        guard let passData = files["pass.json"],
              let json = (try? JSONSerialization.jsonObject(with: passData)) as? [String: Any] else {
            throw PKPassKitError(.invalidDataError)
        }
        guard (json["formatVersion"] as? NSNumber)?.intValue == 1 else { throw PKPassKitError(.unsupportedVersionError) }
        for key in ["passTypeIdentifier", "serialNumber", "teamIdentifier", "organizationName", "description"] {
            guard json[key] is String else { throw PKPassKitError(.invalidDataError) }
        }
        guard let manifestData = files["manifest.json"], files["signature"] != nil,
              let manifest = (try? JSONSerialization.jsonObject(with: manifestData)) as? [String: String] else {
            throw PKPassKitError(.invalidSignature)
        }
        for (name, contents) in files where name != "manifest.json" && name != "signature" && !name.hasSuffix("/") {
            guard manifest[name]?.lowercased() == _SHA1.hex(contents) else { throw PKPassKitError(.invalidSignature) }
        }
        _json = json
        _files = files
        _archive = data
        _strings = Self._localizedStrings(files)
        super.init()
    }

    init(_copying pass: PKPass) {
        _json = pass._json
        _strings = pass._strings
        _files = pass._files
        _archive = pass._archive
        super.init()
    }

    open var passType: PKPassType { .barcode }
    /// Nil: a pass read from a file is never in the secure element.
    open var secureElementPass: PKSecureElementPass? { self as? PKSecureElementPass }
    @available(*, deprecated, renamed: "secureElementPass")
    open var paymentPass: PKPaymentPass? { self as? PKPaymentPass }

    open var serialNumber: String { _json["serialNumber"] as? String ?? "" }
    open var passTypeIdentifier: String { _json["passTypeIdentifier"] as? String ?? "" }
    open var webServiceURL: URL? { (_json["webServiceURL"] as? String).flatMap(URL.init(string:)) }
    open var authenticationToken: String? { _json["authenticationToken"] as? String }
    /// The icon file's image (`icon.png`, or its `@2x` or `@3x` version), empty when there's none.
    open var icon: UIImage {
        for (name, scale) in [("icon@3x.png", 3.0), ("icon@2x.png", 2.0), ("icon.png", 1.0)] {
            if let data = _localizedFile(name), let image = UIImage(data: data, scale: CGFloat(scale)) { return image }
        }
        return UIImage()
    }
    /// The kind of pass, e.g. "Boarding Pass".
    open var localizedName: String {
        switch _style {
        case "boardingPass": return "Boarding Pass"
        case "coupon": return "Coupon"
        case "eventTicket": return "Event Ticket"
        case "storeCard": return "Store Card"
        default: return "Pass"
        }
    }
    open var localizedDescription: String { _localized(_json["description"] as? String ?? "") }
    open var organizationName: String { _localized(_json["organizationName"] as? String ?? "") }
    @available(*, deprecated, renamed: "relevantDates")
    open var relevantDate: Date? { relevantDates.first?.date ?? relevantDates.first?.interval?.start }
    /// From `relevantDates`, else `relevantDate`.
    open var relevantDates: [PKPassRelevantDate] {
        if let entries = _json["relevantDates"] as? [[String: Any]] {
            return entries.compactMap { entry in
                if let start = (entry["startDate"] as? String).flatMap(Self._date), let end = (entry["endDate"] as? String).flatMap(Self._date),
                   start <= end {
                    return PKPassRelevantDate(date: nil, interval: DateInterval(start: start, end: end))
                }
                return (entry["date"] as? String).flatMap(Self._date).map { PKPassRelevantDate(date: $0, interval: nil) }
            }
        }
        return (_json["relevantDate"] as? String).flatMap(Self._date).map { [PKPassRelevantDate(date: $0, interval: nil)] } ?? []
    }
    open var userInfo: [AnyHashable: Any]? { (_json["userInfo"] as? [String: Any]).map { Dictionary(uniqueKeysWithValues: $0.map { (AnyHashable($0.key), $0.value) }) } }
    /// Nil: the pass isn't in a wallet this app can open.
    open var passURL: URL? { nil }
    /// The device's name.
    open var deviceName: String {
        _PassKitMainQueue.isCurrent ? MainActor.assumeIsolated { UIDevice.current.name } : ""
    }
    /// False: a pass read here is on this device.
    open var isRemotePass: Bool { false }

    /// The value of the field with `key` on the pass's front or back, localized: a string, or the number or date the
    /// field holds.
    open func localizedValue(forFieldKey key: String) -> Any? {
        guard let style = _json[_style] as? [String: Any] else { return nil }
        for group in ["headerFields", "primaryFields", "secondaryFields", "auxiliaryFields", "backFields"] {
            guard let fields = style[group] as? [[String: Any]] else { continue }
            for field in fields where field["key"] as? String == key {
                if let text = field["value"] as? String {
                    if field["dateStyle"] != nil || field["timeStyle"] != nil, let date = Self._date(text) { return date }
                    return _localized(text)
                }
                return field["value"]
            }
        }
        return nil
    }

    /// Passes are the same when their type and serial number are.
    open override func isEqual(_ object: Any?) -> Bool {
        guard let other = object as? PKPass else { return false }
        return other.passTypeIdentifier == passTypeIdentifier && other.serialNumber == serialNumber
    }

    open override var hash: Int { passTypeIdentifier.hashValue ^ serialNumber.hashValue }

    open override var description: String { "PKPass(\(passTypeIdentifier), \(serialNumber), \(organizationName))" }

    private var _style: String {
        ["boardingPass", "coupon", "eventTicket", "storeCard", "generic"].first { _json[$0] != nil } ?? "generic"
    }

    private func _localized(_ text: String) -> String { _strings[text] ?? text }

    private func _localizedFile(_ name: String) -> Data? {
        for folder in Self._preferredFolders(Array(_files.keys)) {
            if let data = _files["\(folder)/\(name)"] { return data }
        }
        return _files[name]
    }

    /// The `.lproj` folders in the order of the user's languages, then English.
    static func _preferredFolders(_ names: [String]) -> [String] {
        let folders = Set(names.compactMap { name -> String? in
            guard let slash = name.firstIndex(of: "/") else { return nil }
            let folder = String(name[..<slash])
            return folder.hasSuffix(".lproj") ? folder : nil
        })
        var result: [String] = []
        for language in Locale.preferredLanguages + ["en"] {
            let candidates = [language, String(language.prefix { $0 != "-" && $0 != "_" })]
            for candidate in candidates {
                let folder = "\(candidate).lproj"
                if folders.contains(folder), !result.contains(folder) { result.append(folder) }
            }
        }
        return result
    }

    static func _localizedStrings(_ files: [String: Data]) -> [String: String] {
        for folder in _preferredFolders(Array(files.keys)) {
            if let data = files["\(folder)/pass.strings"] { return _StringsFile.parse(data) }
        }
        return [:]
    }

    /// An ISO 8601 date, with or without seconds.
    static func _date(_ text: String) -> Date? {
        let formatter = ISO8601DateFormatter()
        if let date = formatter.date(from: text) { return date }
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = formatter.date(from: text) { return date }
        // Without seconds, e.g. "2026-12-24T10:00-05:00".
        let parser = DateFormatter()
        parser.locale = Locale(identifier: "en_US_POSIX")
        parser.dateFormat = "yyyy-MM-dd'T'HH:mmXXXXX"
        return parser.date(from: text)
    }
}

/// A card in the device's secure element. Android's wallets don't share theirs with other apps, so PassKit never
/// returns one.
open class PKSecureElementPass: PKPass {
    public enum PassActivationState: Int, Sendable {
        case activated = 0, requiresActivation, activating, suspended, deactivated
    }

    open override var passType: PKPassType { .secureElement }
    open var primaryAccountIdentifier: String { "" }
    open var primaryAccountNumberSuffix: String { "" }
    open var deviceAccountIdentifier: String { "" }
    open var deviceAccountNumberSuffix: String { "" }
    open var passActivationState: PKSecureElementPass.PassActivationState { .activated }
    open var devicePassIdentifier: String? { nil }
    open var pairedTerminalIdentifier: String? { nil }
    open var isProvisioningAvailable: Bool { false }
}

/// The older form of `PKSecureElementPass.PassActivationState`.
@available(*, deprecated, renamed: "PKSecureElementPass.PassActivationState")
public enum PKPaymentPassActivationState: UInt, Sendable {
    case activated = 0, requiresActivation, activating, suspended, deactivated
}

/// A payment card in the device's secure element. PassKit never returns one on Android.
open class PKPaymentPass: PKSecureElementPass {
    @available(*, deprecated, renamed: "passActivationState")
    open var activationState: PKPaymentPassActivationState {
        PKPaymentPassActivationState(rawValue: UInt(passActivationState.rawValue)) ?? .activated
    }
}

// MARK: Reading the archive

/// The files of a zip archive, stored or deflated, by path.
enum _ZipArchive {
    struct Malformed: Error {}

    static func entries(of data: Data) throws -> [String: Data] {
        let bytes = [UInt8](data)
        func u16(_ at: Int) throws -> Int {
            guard at >= 0, at + 2 <= bytes.count else { throw Malformed() }
            return Int(bytes[at]) | Int(bytes[at + 1]) << 8
        }
        func u32(_ at: Int) throws -> Int {
            guard at >= 0, at + 4 <= bytes.count else { throw Malformed() }
            return Int(bytes[at]) | Int(bytes[at + 1]) << 8 | Int(bytes[at + 2]) << 16 | Int(bytes[at + 3]) << 24
        }
        // The end of central directory record, in the last 64 KiB.
        guard bytes.count >= 22 else { throw Malformed() }
        var end = -1
        var at = bytes.count - 22
        while at >= max(0, bytes.count - 22 - 65_535) {
            if try u32(at) == 0x0605_4B50 { end = at; break }
            at -= 1
        }
        guard end >= 0 else { throw Malformed() }
        let count = try u16(end + 10)
        var entry = try u32(end + 16)
        var result: [String: Data] = [:]
        for _ in 0..<count {
            guard try u32(entry) == 0x0201_4B50 else { throw Malformed() }
            let method = try u16(entry + 10)
            let compressedSize = try u32(entry + 20)
            let size = try u32(entry + 24)
            let nameLength = try u16(entry + 28)
            let extraLength = try u16(entry + 30)
            let commentLength = try u16(entry + 32)
            let local = try u32(entry + 42)
            guard entry + 46 + nameLength <= bytes.count else { throw Malformed() }
            let name = String(decoding: bytes[(entry + 46)..<(entry + 46 + nameLength)], as: UTF8.self)
            entry += 46 + nameLength + extraLength + commentLength

            guard try u32(local) == 0x0403_4B50 else { throw Malformed() }
            let start = local + 30 + (try u16(local + 26)) + (try u16(local + 28))
            guard start + compressedSize <= bytes.count else { throw Malformed() }
            let stored = Array(bytes[start..<(start + compressedSize)])
            if name.hasSuffix("/") || name.hasPrefix("__MACOSX/") { continue }
            switch method {
            case 0: result[name] = Data(stored)
            case 8: result[name] = try _Inflate.raw(stored, expectedSize: size)
            default: throw Malformed()
            }
        }
        return result
    }
}

/// The SHA-1 digest the pass manifest lists for each file.
enum _SHA1 {
    static func hex(_ data: Data) -> String {
        digest([UInt8](data)).map { String(format: "%02x", $0) }.joined()
    }

    static func digest(_ message: [UInt8]) -> [UInt8] {
        var h: [UInt32] = [0x6745_2301, 0xEFCD_AB89, 0x98BA_DCFE, 0x1032_5476, 0xC3D2_E1F0]
        var bytes = message
        let bitLength = UInt64(message.count) * 8
        bytes.append(0x80)
        while bytes.count % 64 != 56 { bytes.append(0) }
        for shift in stride(from: 56, through: 0, by: -8) { bytes.append(UInt8(truncatingIfNeeded: bitLength >> UInt64(shift))) }
        var w = [UInt32](repeating: 0, count: 80)
        for chunk in stride(from: 0, to: bytes.count, by: 64) {
            for i in 0..<16 {
                let b = chunk + i * 4
                w[i] = UInt32(bytes[b]) << 24 | UInt32(bytes[b + 1]) << 16 | UInt32(bytes[b + 2]) << 8 | UInt32(bytes[b + 3])
            }
            for i in 16..<80 {
                let x = w[i - 3] ^ w[i - 8] ^ w[i - 14] ^ w[i - 16]
                w[i] = x << 1 | x >> 31
            }
            var (a, b, c, d, e) = (h[0], h[1], h[2], h[3], h[4])
            for i in 0..<80 {
                let f: UInt32, k: UInt32
                switch i {
                case 0..<20: (f, k) = ((b & c) | (~b & d), 0x5A82_7999)
                case 20..<40: (f, k) = (b ^ c ^ d, 0x6ED9_EBA1)
                case 40..<60: (f, k) = ((b & c) | (b & d) | (c & d), 0x8F1B_BCDC)
                default: (f, k) = (b ^ c ^ d, 0xCA62_C1D6)
                }
                let t = (a << 5 | a >> 27) &+ f &+ e &+ k &+ w[i]
                (e, d, c, b, a) = (d, c, b << 30 | b >> 2, a, t)
            }
            h[0] = h[0] &+ a; h[1] = h[1] &+ b; h[2] = h[2] &+ c; h[3] = h[3] &+ d; h[4] = h[4] &+ e
        }
        return h.flatMap { v in [24, 16, 8, 0].map { UInt8(truncatingIfNeeded: v >> UInt32($0)) } }
    }
}

/// A `.strings` file: `"key" = "value";` lines with comments, in UTF-16 (with its byte order mark) or UTF-8.
enum _StringsFile {
    static func parse(_ data: Data) -> [String: String] {
        let text: String
        if data.starts(with: [0xFF, 0xFE]) || data.starts(with: [0xFE, 0xFF]) {
            text = String(data: data, encoding: .utf16) ?? ""
        } else {
            text = String(decoding: data, as: UTF8.self)
        }
        var scalars = Array(text.unicodeScalars)
        if scalars.first == "\u{FEFF}" { scalars.removeFirst() }
        var i = 0
        func skip() {
            while i < scalars.count {
                if scalars[i].properties.isWhitespace { i += 1; continue }
                if scalars[i] == "/", i + 1 < scalars.count, scalars[i + 1] == "*" {
                    i += 2
                    while i + 1 < scalars.count, !(scalars[i] == "*" && scalars[i + 1] == "/") { i += 1 }
                    i += 2
                    continue
                }
                if scalars[i] == "/", i + 1 < scalars.count, scalars[i + 1] == "/" {
                    while i < scalars.count, scalars[i] != "\n" { i += 1 }
                    continue
                }
                break
            }
        }
        func quoted() -> String? {
            skip()
            guard i < scalars.count, scalars[i] == "\"" else { return nil }
            i += 1
            var out = String.UnicodeScalarView()
            while i < scalars.count, scalars[i] != "\"" {
                if scalars[i] == "\\", i + 1 < scalars.count {
                    i += 1
                    switch scalars[i] {
                    case "n": out.append("\n")
                    case "t": out.append("\t")
                    case "r": out.append("\r")
                    case "U", "u":
                        let hex = String(String.UnicodeScalarView(scalars[(i + 1)..<min(i + 5, scalars.count)]))
                        if let value = UInt32(hex, radix: 16), let scalar = Unicode.Scalar(value) {
                            out.append(scalar)
                            i += 4
                        }
                    default: out.append(scalars[i])
                    }
                } else {
                    out.append(scalars[i])
                }
                i += 1
            }
            i += 1
            return String(out)
        }
        var result: [String: String] = [:]
        while i < scalars.count {
            guard let key = quoted() else { break }
            skip()
            guard i < scalars.count, scalars[i] == "=" else { break }
            i += 1
            guard let value = quoted() else { break }
            skip()
            if i < scalars.count, scalars[i] == ";" { i += 1 }
            result[key] = value
            skip()
        }
        return result
    }
}
