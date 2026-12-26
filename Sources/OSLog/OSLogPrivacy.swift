// Privacy options for interpolated values, and how hidden values are written.

/// Whether a value in a log message may be shown.
///
/// Apple's platforms hide private values unless a profile or a debugger reveals them. On Android hidden
/// values are written as `<private>`, or as a hash with ``Mask/hash``, unless
/// ``OSLogSettings/revealsPrivateValues`` is on (by default it is in debug builds of this module).
public struct OSLogPrivacy: Equatable, Hashable, Sendable {
    /// How a hidden value is replaced.
    public struct Mask: Equatable, Hashable, Sendable {
        enum Kind: Hashable, Sendable { case none, hash }
        let kind: Kind

        /// Replaced by a hash of the value, so equal values can be matched up without being shown. The hash
        /// is stable across runs and devices.
        public static let hash = Mask(kind: .hash)
        /// Replaced by `<private>`.
        public static let none = Mask(kind: .none)
    }

    enum Level: Hashable, Sendable { case auto, `public`, `private`, sensitive }

    let level: Level
    let mask: Mask

    /// Shown.
    public static let `public` = OSLogPrivacy(level: .public, mask: .none)
    /// Hidden.
    public static let `private` = OSLogPrivacy(level: .private, mask: .none)
    /// Hidden, and meant to stay hidden even where private values are revealed. AndroidKit treats it like
    /// ``private``: ``OSLogSettings/revealsPrivateValues`` reveals both.
    public static let sensitive = OSLogPrivacy(level: .sensitive, mask: .none)
    /// Hidden for strings, objects and other dynamic values, shown for numbers and Booleans.
    public static let auto = OSLogPrivacy(level: .auto, mask: .none)

    /// Hidden, replaced as `mask` says.
    public static func `private`(mask: Mask) -> OSLogPrivacy { OSLogPrivacy(level: .private, mask: mask) }
    /// Hidden even where private values are revealed, replaced as `mask` says.
    public static func sensitive(mask: Mask) -> OSLogPrivacy { OSLogPrivacy(level: .sensitive, mask: mask) }
    /// As ``auto``, with hidden values replaced as `mask` says.
    public static func auto(mask: Mask) -> OSLogPrivacy { OSLogPrivacy(level: .auto, mask: mask) }

    /// The braces a format string's placeholder carries for this privacy, e.g. `{public}` or `{private, mask.hash}`;
    /// nothing for `.auto` without a mask.
    var placeholderKeywords: String {
        var words: [String] = []
        switch level {
        case .auto: break
        case .public: words.append("public")
        case .private: words.append("private")
        case .sensitive: words.append("sensitive")
        }
        if mask.kind == .hash { words.append("mask.hash") }
        return words.isEmpty ? "" : "{" + words.joined(separator: ", ") + "}"
    }

    /// Whether a value is hidden, given whether `auto` hides values of its kind.
    func hides(autoHides: Bool) -> Bool {
        switch level {
        case .public: false
        case .private, .sensitive: true
        case .auto: autoHides
        }
    }
}

/// Writes `value` as the privacy option says: unchanged when it's shown, otherwise `<private>` or its hash.
/// The value is evaluated even when it's hidden, so a message has the same side effects whatever the
/// settings.
func _applyPrivacy(_ privacy: OSLogPrivacy, autoHides: Bool, reveal: Bool, _ value: () -> String) -> String {
    let text = value()
    guard privacy.hides(autoHides: autoHides), !reveal else { return text }
    switch privacy.mask.kind {
    case .none: return "<private>"
    case .hash: return "<mask.hash: '\(_stableHash(text))'>"
    }
}

/// A 64-bit FNV-1a hash of the UTF-8 bytes, in base64. Not cryptographic: it only lets equal values be
/// matched up in a log.
func _stableHash(_ string: String) -> String {
    var hash: UInt64 = 0xcbf2_9ce4_8422_2325
    for byte in string.utf8 {
        hash ^= UInt64(byte)
        hash = hash &* 0x0000_0100_0000_01b3
    }
    var bytes: [UInt8] = []
    for shift in stride(from: 56, through: 0, by: -8) { bytes.append(UInt8(truncatingIfNeeded: hash >> UInt64(shift))) }
    return _base64(bytes)
}

func _base64(_ bytes: [UInt8]) -> String {
    let alphabet = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/")
    var output = ""
    var index = 0
    while index < bytes.count {
        let b0 = bytes[index]
        let b1 = index + 1 < bytes.count ? bytes[index + 1] : 0
        let b2 = index + 2 < bytes.count ? bytes[index + 2] : 0
        output.append(alphabet[Int(b0 >> 2)])
        output.append(alphabet[Int((b0 & 0x03) << 4 | b1 >> 4)])
        output.append(index + 1 < bytes.count ? alphabet[Int((b1 & 0x0f) << 2 | b2 >> 6)] : "=")
        output.append(index + 2 < bytes.count ? alphabet[Int(b2 & 0x3f)] : "=")
        index += 3
    }
    return output
}
