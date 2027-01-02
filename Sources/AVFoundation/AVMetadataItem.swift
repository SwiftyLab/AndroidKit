import Foundation
import CoreMedia

/// A piece of metadata: a key in a key space (or an identifier that names both) and a value, with its language
/// and time. Assets make them from the file's tags; apps make `AVMutableMetadataItem`s.
open class AVMetadataItem: NSObject, NSCopying, NSMutableCopying, AVAsynchronousKeyValueLoading, _AsyncValueStoring, @unchecked Sendable {
    let _asyncValues = _AsyncValues()
    var _identifier: AVMetadataIdentifier?
    var _key: (any NSCopying & NSObjectProtocol)?
    var _keySpace: AVMetadataKeySpace?
    var _value: (any NSCopying & NSObjectProtocol)?
    var _dataType: String?
    var _extraAttributes: [AVMetadataExtraAttributeKey: Any]?
    var _locale: Locale?
    var _extendedLanguageTag: String?
    var _time: CMTime = .invalid
    var _duration: CMTime = .invalid
    var _startDate: Date?
    /// Set for an item made with `init(propertiesOf:valueLoadingHandler:)` until its value is loaded.
    private var _valueLoader: (@Sendable (AVMetadataItemValueRequest) -> Void)?
    private let lock = NSLock()

    override init() { super.init() }

    /// An item with another's properties whose value the handler provides when it's loaded.
    public init(propertiesOf metadataItem: AVMetadataItem, valueLoadingHandler handler: @escaping @Sendable (AVMetadataItemValueRequest) -> Void) {
        super.init()
        _copyProperties(from: metadataItem)
        _value = nil
        _valueLoader = handler
    }

    @available(*, deprecated, renamed: "init(propertiesOf:valueLoadingHandler:)")
    public convenience init(propertiesOfMetadataItem metadataItem: AVMetadataItem,
                            valueLoadingHandler handler: @escaping @Sendable (AVMetadataItemValueRequest) -> Void) {
        self.init(propertiesOf: metadataItem, valueLoadingHandler: handler)
    }

    func _copyProperties(from other: AVMetadataItem) {
        _identifier = other._identifier
        _key = other._key
        _keySpace = other._keySpace
        _value = other._value
        _dataType = other._dataType
        _extraAttributes = other._extraAttributes
        _locale = other._locale
        _extendedLanguageTag = other._extendedLanguageTag
        _time = other._time
        _duration = other._duration
        _startDate = other._startDate
    }

    open func copy(with zone: NSZone? = nil) -> Any {
        let copy = AVMetadataItem()
        copy._copyProperties(from: self)
        return copy
    }

    open func mutableCopy(with zone: NSZone? = nil) -> Any {
        let copy = AVMutableMetadataItem()
        copy._copyProperties(from: self)
        return copy
    }

    // MARK: Keys

    open var identifier: AVMetadataIdentifier? {
        if let _identifier { return _identifier }
        guard let key = _key, let space = _keySpace else { return nil }
        return Self.identifier(forKey: key, keySpace: space)
    }
    open var key: (any NSCopying & NSObjectProtocol)? {
        if let _key { return _key }
        return _identifier.flatMap { Self.key(forIdentifier: $0) as? (any NSCopying & NSObjectProtocol) }
    }
    open var keySpace: AVMetadataKeySpace? { _keySpace ?? _identifier.flatMap(Self.keySpace(forIdentifier:)) }
    /// The common key the item's key maps to, which `commonMetadata` lists it under.
    open var commonKey: AVMetadataKey? {
        guard let identifier else { return nil }
        if identifier.rawValue.hasPrefix("common/") { return AVMetadataKey(rawValue: String(identifier.rawValue.dropFirst(7))) }
        return _AVMetadataKeys.commonKeys[identifier.rawValue].map(AVMetadataKey.init(rawValue:))
    }

    // MARK: Value

    @available(*, deprecated, message: "Use load(.value) instead")
    open var value: (any NSCopying & NSObjectProtocol)? { lock.withLock { _value } }
    /// The value's type (a `kCMMetadataBaseDataType_...` string), or nil.
    open var dataType: String? {
        if let _dataType { return _dataType }
        switch lock.withLock({ _value }) {
        case is NSString: return "com.apple.metadata.datatype.UTF-8"
        case is NSDate: return "com.apple.metadata.datatype.ISO8601"
        case is NSData: return "com.apple.metadata.datatype.raw-data"
        case let number as NSNumber:
            let type = String(cString: number.objCType)
            return type == "d" || type == "f" ? "com.apple.metadata.datatype.float64" : "com.apple.metadata.datatype.int64"
        default: return nil
        }
    }
    @available(*, deprecated, message: "Use load(.stringValue) instead")
    open var stringValue: String? { _stringValue }
    var _stringValue: String? {
        switch lock.withLock({ _value }) {
        case let string as NSString: return string as String
        case let number as NSNumber: return number.stringValue
        case let date as NSDate: return ISO8601DateFormatter().string(from: date as Date)
        default: return nil
        }
    }
    @available(*, deprecated, message: "Use load(.numberValue) instead")
    open var numberValue: NSNumber? { _numberValue }
    var _numberValue: NSNumber? {
        switch lock.withLock({ _value }) {
        case let number as NSNumber: return number
        case let string as NSString: return Double(string as String).map { NSNumber(value: $0) }
        default: return nil
        }
    }
    @available(*, deprecated, message: "Use load(.dateValue) instead")
    open var dateValue: Date? { _dateValue }
    var _dateValue: Date? {
        switch lock.withLock({ _value }) {
        case let date as NSDate: return date as Date
        case let string as NSString: return _AVMetadataKeys.date(string as String)
        default: return nil
        }
    }
    @available(*, deprecated, message: "Use load(.dataValue) instead")
    open var dataValue: Data? { _dataValue }
    var _dataValue: Data? {
        switch lock.withLock({ _value }) {
        case let data as NSData: return data as Data
        case let string as NSString: return Data((string as String).utf8)
        default: return nil
        }
    }
    @available(*, deprecated, message: "Use load(.extraAttributes) instead")
    open var extraAttributes: [AVMetadataExtraAttributeKey: Any]? { _extraAttributes }

    open var locale: Locale? { _locale }
    open var extendedLanguageTag: String? { _extendedLanguageTag ?? _locale?.identifier.replacingOccurrences(of: "_", with: "-") }
    open var time: CMTime { _time }
    open var duration: CMTime { _duration }
    open var startDate: Date? { _startDate }

    // MARK: Loading

    @available(*, deprecated, message: "Use status(of:) instead")
    open func statusOfValue(forKey key: String, error outError: UnsafeMutablePointer<NSError?>?) -> AVKeyValueStatus {
        lock.withLock { _valueLoader == nil } ? .loaded : .unknown
    }

    @available(*, deprecated, message: "Use load(_:) instead")
    open func loadValuesAsynchronously(forKeys keys: [String], completionHandler handler: (@Sendable () -> Void)? = nil) {
        Task {
            try? await self._loadValue()
            handler?()
        }
    }

    /// Asks the value-loading handler for the value, once.
    func _loadValue() async throws {
        guard let loader = lock.withLock({ _valueLoader }) else { return }
        let request = AVMetadataItemValueRequest(item: self)
        let result: Result<(any NSCopying & NSObjectProtocol), any Error> = await withCheckedContinuation { continuation in
            request._completion = { continuation.resume(returning: $0) }
            loader(request)
        }
        switch result {
        case .success(let value):
            lock.withLock {
                _value = value
                _valueLoader = nil
            }
        case .failure(let error):
            throw error
        }
    }

    // MARK: Identifiers

    /// The identifier for a key in a key space: `keySpace/key`, the key percent-escaped.
    open class func identifier(forKey key: Any, keySpace: AVMetadataKeySpace) -> AVMetadataIdentifier? {
        let prefix: String
        switch keySpace {
        case .common: prefix = "common"
        case .id3: prefix = "id3"
        default: prefix = keySpace.rawValue
        }
        let bytes: [UInt8]
        if let number = key as? NSNumber {
            let code = UInt32(truncatingIfNeeded: number.int64Value)
            bytes = [UInt8(code >> 24), UInt8(code >> 16 & 0xFF), UInt8(code >> 8 & 0xFF), UInt8(code & 0xFF)]
        } else if let string = (key as? String) ?? (key as? NSString).map({ $0 as String }) ?? (key as? AVMetadataKey)?.rawValue {
            bytes = _AVMetadataKeys.keyBytes(string, keySpace: keySpace)
        } else {
            return nil
        }
        return AVMetadataIdentifier(rawValue: prefix + "/" + _AVMetadataKeys.escape(bytes))
    }

    /// The key an identifier names: a four-character code as an `NSNumber` in the key spaces that use them, else a string.
    open class func key(forIdentifier identifier: AVMetadataIdentifier) -> Any? {
        guard let space = keySpace(forIdentifier: identifier), let slash = identifier.rawValue.firstIndex(of: "/") else { return nil }
        let bytes = _AVMetadataKeys.unescape(String(identifier.rawValue[identifier.rawValue.index(after: slash)...]))
        if _AVMetadataKeys.fourCCSpaces.contains(space), bytes.count == 4 {
            let code = bytes.reduce(UInt32(0)) { $0 << 8 | UInt32($1) }
            return NSNumber(value: Int32(bitPattern: code))
        }
        return String(decoding: bytes, as: UTF8.self) as NSString
    }

    open class func keySpace(forIdentifier identifier: AVMetadataIdentifier) -> AVMetadataKeySpace? {
        guard let slash = identifier.rawValue.firstIndex(of: "/") else { return nil }
        let prefix = String(identifier.rawValue[..<slash])
        switch prefix {
        case "": return nil
        case "common": return .common
        case "id3": return .id3
        default: return AVMetadataKeySpace(rawValue: prefix)
        }
    }

    // MARK: Filtering

    open class func metadataItems(from metadataItems: [AVMetadataItem], withKey key: Any?, keySpace: AVMetadataKeySpace?) -> [AVMetadataItem] {
        metadataItems.filter { item in
            if let keySpace, item.keySpace != keySpace { return false }
            guard let key else { return true }
            guard let own = item.key else { return false }
            if let space = item.keySpace ?? keySpace,
               let a = identifier(forKey: key, keySpace: space), let b = identifier(forKey: own, keySpace: space) {
                return a == b
            }
            return own.isEqual(key)
        }
    }

    open class func metadataItems(from metadataItems: [AVMetadataItem], filteredByIdentifier identifier: AVMetadataIdentifier) -> [AVMetadataItem] {
        metadataItems.filter { $0.identifier == identifier }
    }

    open class func metadataItems(from metadataItems: [AVMetadataItem], with locale: Locale) -> [AVMetadataItem] {
        metadataItems.filter { $0.locale?.identifier == locale.identifier }
    }

    /// The items whose language best matches the preferred languages, best first; items without a language match any.
    open class func metadataItems(from metadataItems: [AVMetadataItem],
                                  filteredAndSortedAccordingToPreferredLanguages preferredLanguages: [String]) -> [AVMetadataItem] {
        func language(_ tag: String) -> String { String(tag.lowercased().split(whereSeparator: { $0 == "-" || $0 == "_" }).first ?? "") }
        func rank(_ item: AVMetadataItem) -> Int? {
            guard let tag = item.extendedLanguageTag, !tag.isEmpty else { return preferredLanguages.count }
            if let exact = preferredLanguages.firstIndex(where: { $0.lowercased() == tag.lowercased() }) { return exact }
            return preferredLanguages.firstIndex { language($0) == language(tag) }
        }
        return metadataItems.compactMap { item in rank(item).map { (item, $0) } }
            .enumerated().sorted { ($0.element.1, $0.offset) < ($1.element.1, $1.offset) }.map(\.element.0)
    }

    open class func metadataItems(from metadataItems: [AVMetadataItem], filteredBy metadataItemFilter: AVMetadataItemFilter) -> [AVMetadataItem] {
        metadataItems.filter(metadataItemFilter._keeps)
    }

    open override var description: String {
        "<AVMetadataItem identifier=\(identifier?.rawValue ?? "nil") value=\(lock.withLock { _value }.map { "\($0)" } ?? "nil")>"
    }

    // MARK: Made from files

    /// An item read from a file's `ilst`, `keys` or user data: the value decoded by its well-known type.
    convenience init(_key key: String, keySpace: AVMetadataKeySpace, rawType: UInt32, payload: Data, locale: UInt32, fourCC: UInt32?) {
        self.init()
        _keySpace = keySpace
        if let fourCC {
            _identifier = AVMetadataItem.identifier(forKey: NSNumber(value: Int32(bitPattern: fourCC)), keySpace: keySpace)
            _key = NSNumber(value: Int32(bitPattern: fourCC))
        } else {
            _identifier = AVMetadataItem.identifier(forKey: key, keySpace: keySpace)
            _key = key as NSString
        }
        _value = _AVMetadataKeys.decode(type: rawType, payload: payload, key: key)
        switch rawType {
        case 1, 2: _dataType = "com.apple.metadata.datatype.UTF-8"
        case 13: _dataType = "public.jpeg"
        case 14: _dataType = "public.png"
        case 27: _dataType = "com.microsoft.bmp"
        case 21, 22, 65, 66, 67, 74, 75, 76, 77, 78: _dataType = (_value is NSNumber) ? "com.apple.metadata.datatype.int64" : nil
        case 23, 24: _dataType = "com.apple.metadata.datatype.float64"
        default: _dataType = nil
        }
        // A packed ISO 639-2 code in user data (the Macintosh codes below 0x400 aren't languages AndroidKit names).
        if keySpace != .iTunes, keySpace != .quickTimeMetadata, locale >= 0x400, locale <= 0x7FFF {
            let chars = [(locale >> 10) & 31, (locale >> 5) & 31, locale & 31].map { Character(Unicode.Scalar(UInt8($0 + 0x60))) }
            let code = String(chars)
            if code != "und" {
                _extendedLanguageTag = _AssetInfo.languageTag(code)
                _locale = Locale(identifier: _extendedLanguageTag!)
            }
        }
    }

    /// An item in the common key space, for the tags the platform reads.
    convenience init(_common key: AVMetadataKey, value: any NSCopying & NSObjectProtocol) {
        self.init()
        _keySpace = .common
        _key = key.rawValue as NSString
        _identifier = AVMetadataItem.identifier(forKey: key.rawValue, keySpace: .common)
        _value = value
    }

    /// The item under its common key, for `commonMetadata`.
    func _asCommon() -> AVMetadataItem? {
        guard let common = commonKey else { return nil }
        if keySpace == .common { return self }
        let item = AVMetadataItem()
        item._copyProperties(from: self)
        item._keySpace = .common
        item._key = common.rawValue as NSString
        item._identifier = AVMetadataIdentifier(rawValue: "common/" + common.rawValue)
        return item
    }

    /// The format of the item's key space.
    var _format: AVMetadataFormat {
        switch keySpace {
        case .iTunes?: return .iTunesMetadata
        case .quickTimeMetadata?: return .quickTimeMetadata
        case .quickTimeUserData?: return .quickTimeUserData
        case .isoUserData?: return .isoUserData
        case .id3?: return .id3Metadata
        default: return .unknown
        }
    }
}

/// An item whose properties can be set.
open class AVMutableMetadataItem: AVMetadataItem, @unchecked Sendable {
    public override init() { super.init() }

    // The value readers aren't deprecated on the mutable class, whose value is set synchronously.
    open override var stringValue: String? { _stringValue }
    open override var numberValue: NSNumber? { _numberValue }
    open override var dateValue: Date? { _dateValue }
    open override var dataValue: Data? { _dataValue }

    open override var identifier: AVMetadataIdentifier? {
        get { super.identifier }
        set {
            _identifier = newValue
            _key = newValue.flatMap { AVMetadataItem.key(forIdentifier: $0) as? (any NSCopying & NSObjectProtocol) }
            _keySpace = newValue.flatMap(AVMetadataItem.keySpace(forIdentifier:))
        }
    }
    open override var key: (any NSCopying & NSObjectProtocol)? {
        get { super.key }
        set {
            _key = newValue
            _identifier = nil
        }
    }
    open override var keySpace: AVMetadataKeySpace? {
        get { super.keySpace }
        set {
            _keySpace = newValue
            _identifier = nil
        }
    }
    open override var value: (any NSCopying & NSObjectProtocol)? {
        get { _value }
        set { _value = newValue }
    }
    open override var dataType: String? {
        get { super.dataType }
        set { _dataType = newValue }
    }
    open override var extraAttributes: [AVMetadataExtraAttributeKey: Any]? {
        get { _extraAttributes }
        set { _extraAttributes = newValue }
    }
    open override var locale: Locale? {
        get { _locale }
        set { _locale = newValue }
    }
    open override var extendedLanguageTag: String? {
        get { super.extendedLanguageTag }
        set { _extendedLanguageTag = newValue }
    }
    open override var time: CMTime {
        get { _time }
        set { _time = newValue }
    }
    open override var duration: CMTime {
        get { _duration }
        set { _duration = newValue }
    }
    open override var startDate: Date? {
        get { _startDate }
        set { _startDate = newValue }
    }
}

/// A request for an item's value, given to the handler of `AVMetadataItem(propertiesOf:valueLoadingHandler:)`.
open class AVMetadataItemValueRequest: NSObject, @unchecked Sendable {
    open private(set) weak var metadataItem: AVMetadataItem?
    var _completion: ((Result<(any NSCopying & NSObjectProtocol), any Error>) -> Void)?
    private let lock = NSLock()

    init(item: AVMetadataItem) {
        metadataItem = item
        super.init()
    }

    private func finish(_ result: Result<(any NSCopying & NSObjectProtocol), any Error>) {
        let completion = lock.withLock { () -> ((Result<(any NSCopying & NSObjectProtocol), any Error>) -> Void)? in
            defer { _completion = nil }
            return _completion
        }
        completion?(result)
    }

    open func respond(value: any NSCopying & NSObjectProtocol) { finish(.success(value)) }
    open func respond(error: any Error) { finish(.failure(error)) }
}

/// Picks the metadata that's fine to share: it drops what identifies a person, device or place.
open class AVMetadataItemFilter: NSObject, @unchecked Sendable {
    private let dropped: Set<String>

    init(dropping keys: Set<String>) {
        dropped = keys
        super.init()
    }

    /// Drops locations, device makes and models, and the people and software who made the media.
    open class func forSharing() -> AVMetadataItemFilter {
        AVMetadataItemFilter(dropping: ["location", "make", "model", "software", "author", "creator", "contributor", "identifier"])
    }

    func _keeps(_ item: AVMetadataItem) -> Bool {
        if let common = item.commonKey, dropped.contains(common.rawValue) { return false }
        let raw = item.identifier?.rawValue.lowercased() ?? ""
        return !(raw.contains("location") || raw.contains("%a9xyz") || raw.contains("camera") || raw.contains("lens"))
    }
}

/// A collection of metadata items.
open class AVMetadataGroup: NSObject, @unchecked Sendable {
    var _items: [AVMetadataItem]
    override init() {
        _items = []
        super.init()
    }
    init(items: [AVMetadataItem]) {
        _items = items
        super.init()
    }
    open var items: [AVMetadataItem] { _items }
    open var classifyingLabel: String? { nil }
    open var uniqueID: String? { nil }
}

/// Metadata items that apply between two dates, as a stream's date ranges (`EXT-X-DATERANGE`) carry them.
open class AVDateRangeMetadataGroup: AVMetadataGroup, NSCopying, NSMutableCopying, @unchecked Sendable {
    var _startDate: Date
    var _endDate: Date?

    public init(items: [AVMetadataItem], start startDate: Date, end endDate: Date?) {
        _startDate = startDate
        _endDate = endDate
        super.init(items: items)
    }

    @available(*, deprecated, renamed: "init(items:start:end:)")
    public convenience init(items: [AVMetadataItem], startDate: Date, endDate: Date?) {
        self.init(items: items, start: startDate, end: endDate)
    }

    open var startDate: Date { _startDate }
    open var endDate: Date? { _endDate }
    open override var items: [AVMetadataItem] { _items }

    open func copy(with zone: NSZone? = nil) -> Any { AVDateRangeMetadataGroup(items: _items, start: _startDate, end: _endDate) }
    open func mutableCopy(with zone: NSZone? = nil) -> Any { AVMutableDateRangeMetadataGroup(items: _items, start: _startDate, end: _endDate) }
}

open class AVMutableDateRangeMetadataGroup: AVDateRangeMetadataGroup, @unchecked Sendable {
    open override var startDate: Date {
        get { _startDate }
        set { _startDate = newValue }
    }
    open override var endDate: Date? {
        get { _endDate }
        set { _endDate = newValue }
    }
    open override var items: [AVMetadataItem] {
        get { _items }
        set { _items = newValue }
    }
}

/// Metadata items that apply over a time range, such as a chapter's title and artwork.
open class AVTimedMetadataGroup: AVMetadataGroup, NSCopying, NSMutableCopying, @unchecked Sendable {
    var _timeRange: CMTimeRange

    public init(items: [AVMetadataItem], timeRange: CMTimeRange) {
        _timeRange = timeRange
        super.init(items: items)
    }

    open override var items: [AVMetadataItem] { _items }
    open var timeRange: CMTimeRange { _timeRange }

    open func copy(with zone: NSZone? = nil) -> Any { AVTimedMetadataGroup(items: items, timeRange: timeRange) }
    open func mutableCopy(with zone: NSZone? = nil) -> Any { AVMutableTimedMetadataGroup(items: items, timeRange: timeRange) }
}

/// A timed metadata group whose items and range can change.
open class AVMutableTimedMetadataGroup: AVTimedMetadataGroup, @unchecked Sendable {
    open override var items: [AVMetadataItem] {
        get { _items }
        set { _items = newValue }
    }
    open override var timeRange: CMTimeRange {
        get { _timeRange }
        set { _timeRange = newValue }
    }
}

// MARK: Keys and values

enum _AVMetadataKeys {
    /// The key spaces whose keys are four-character codes.
    static let fourCCSpaces: Set<AVMetadataKeySpace> = [.iTunes, .quickTimeUserData, .isoUserData, .id3]

    static func keyBytes(_ key: String, keySpace: AVMetadataKeySpace) -> [UInt8] {
        if fourCCSpaces.contains(keySpace), key.unicodeScalars.count == 4 {
            // `@` and `©` stand for the byte 0xA9 that starts many QuickTime and iTunes keys.
            return key.unicodeScalars.enumerated().map { i, s in
                if i == 0 && (s == "@" || s == "\u{A9}") { return 0xA9 }
                return s.value < 256 ? UInt8(s.value) : UInt8(ascii: "?")
            }
        }
        return Array(key.utf8)
    }

    static func escape(_ bytes: [UInt8]) -> String {
        var out = ""
        for b in bytes {
            let c = Character(Unicode.Scalar(b))
            if (b >= 0x30 && b <= 0x39) || (b >= 0x41 && b <= 0x5A) || (b >= 0x61 && b <= 0x7A) || "-._~".contains(c) {
                out.append(c)
            } else {
                out += String(format: "%%%02X", b)
            }
        }
        return out
    }

    static func unescape(_ text: String) -> [UInt8] {
        var bytes: [UInt8] = []
        var utf8 = Array(text.utf8)[...]
        while let b = utf8.popFirst() {
            if b == UInt8(ascii: "%"), utf8.count >= 2, let v = UInt8(String(decoding: utf8.prefix(2), as: UTF8.self), radix: 16) {
                bytes.append(v)
                utf8 = utf8.dropFirst(2)
            } else {
                bytes.append(b)
            }
        }
        return bytes
    }

    static func date(_ text: String) -> Date? {
        let iso = ISO8601DateFormatter()
        for options: ISO8601DateFormatter.Options in [[.withInternetDateTime], [.withInternetDateTime, .withFractionalSeconds], [.withFullDate]] {
            iso.formatOptions = options
            if let date = iso.date(from: text) { return date }
        }
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "UTC")
        for format in ["yyyy-MM-dd'T'HH:mm:ssZ", "yyyyMMdd'T'HHmmss.SSS'Z'", "yyyyMMdd'T'HHmmss'Z'", "yyyy-MM-dd", "yyyy"] {
            f.dateFormat = format
            if let date = f.date(from: text) { return date }
        }
        return nil
    }

    /// A value of one of the well-known types of QuickTime and iTunes metadata.
    static func decode(type: UInt32, payload: Data, key: String) -> (any NSCopying & NSObjectProtocol)? {
        func integer(signed: Bool) -> NSNumber? {
            guard [1, 2, 3, 4, 8].contains(payload.count) else { return nil }
            var value: UInt64 = 0
            for b in payload { value = value << 8 | UInt64(b) }
            if signed {
                let shift = UInt64(64 - payload.count * 8)
                return NSNumber(value: Int64(bitPattern: value << shift) >> Int64(shift))
            }
            return NSNumber(value: value)
        }
        switch type {
        case 1: return String(decoding: payload, as: UTF8.self) as NSString
        case 2: return (String(data: payload, encoding: .utf16BigEndian) ?? "") as NSString
        case 21, 65, 66, 67, 74: return integer(signed: true)
        case 22, 75, 76, 77, 78: return integer(signed: false)
        case 23 where payload.count == 4:
            return NSNumber(value: Float(bitPattern: payload.reduce(UInt32(0)) { $0 << 8 | UInt32($1) }))
        case 24 where payload.count == 8:
            return NSNumber(value: Double(bitPattern: payload.reduce(UInt64(0)) { $0 << 8 | UInt64($1) }))
        default:
            return payload as NSData
        }
    }

    static let commonKeys: [String: String] = [
        "icy/StreamTitle": "title",
        "id3/APIC": "artwork",
        "id3/TALB": "albumName",
        "id3/TCOM": "creator",
        "id3/TCON": "type",
        "id3/TCOP": "copyrights",
        "id3/TDAT": "creationDate",
        "id3/TEXT": "author",
        "id3/TFLT": "format",
        "id3/TIT1": "subject",
        "id3/TIT2": "title",
        "id3/TIT3": "description",
        "id3/TLAN": "language",
        "id3/TOFN": "source",
        "id3/TOPE": "contributor",
        "id3/TPE1": "artist",
        "id3/TPUB": "publisher",
        "id3/UFID": "identifier",
        "itsk/%A9ART": "artist",
        "itsk/%A9alb": "albumName",
        "itsk/%A9aut": "author",
        "itsk/%A9des": "description",
        "itsk/%A9dir": "contributor",
        "itsk/%A9nam": "title",
        "itsk/%A9ope": "contributor",
        "itsk/%A9prd": "contributor",
        "itsk/%A9prf": "contributor",
        "itsk/%A9pub": "publisher",
        "itsk/%A9src": "source",
        "itsk/%A9too": "software",
        "itsk/covr": "artwork",
        "itsk/cprt": "copyrights",
        "itsk/gnre": "type",
        "mdta/com.apple.quicktime.accessibility.description": "accessibilityDescription",
        "mdta/com.apple.quicktime.album": "albumName",
        "mdta/com.apple.quicktime.artist": "artist",
        "mdta/com.apple.quicktime.artwork": "artwork",
        "mdta/com.apple.quicktime.author": "author",
        "mdta/com.apple.quicktime.content.identifier": "identifier",
        "mdta/com.apple.quicktime.copyright": "copyrights",
        "mdta/com.apple.quicktime.creationdate": "creationDate",
        "mdta/com.apple.quicktime.description": "description",
        "mdta/com.apple.quicktime.director": "contributor",
        "mdta/com.apple.quicktime.displayname": "title",
        "mdta/com.apple.quicktime.information": "description",
        "mdta/com.apple.quicktime.keywords": "subject",
        "mdta/com.apple.quicktime.location.ISO6709": "location",
        "mdta/com.apple.quicktime.make": "make",
        "mdta/com.apple.quicktime.model": "model",
        "mdta/com.apple.quicktime.originalartist": "contributor",
        "mdta/com.apple.quicktime.performer": "contributor",
        "mdta/com.apple.quicktime.producer": "contributor",
        "mdta/com.apple.quicktime.publisher": "publisher",
        "mdta/com.apple.quicktime.software": "software",
        "mdta/com.apple.quicktime.title": "title",
        "udta/%A9ART": "artist",
        "udta/%A9ade": "accessibilityDescription",
        "udta/%A9alb": "albumName",
        "udta/%A9aut": "author",
        "udta/%A9cpy": "copyrights",
        "udta/%A9day": "creationDate",
        "udta/%A9des": "description",
        "udta/%A9dir": "contributor",
        "udta/%A9fmt": "format",
        "udta/%A9gen": "type",
        "udta/%A9inf": "description",
        "udta/%A9key": "subject",
        "udta/%A9mak": "make",
        "udta/%A9mod": "model",
        "udta/%A9nam": "title",
        "udta/%A9ope": "contributor",
        "udta/%A9prd": "contributor",
        "udta/%A9prf": "contributor",
        "udta/%A9pub": "publisher",
        "udta/%A9src": "source",
        "udta/%A9swr": "software",
        "udta/%A9xyz": "location",
        "udta/tnam": "title",
        "uiso/ades": "accessibilityDescription",
        "uiso/auth": "author",
        "uiso/cprt": "copyrights",
        "uiso/date": "creationDate",
        "uiso/dscp": "description",
        "uiso/loci": "location",
        "uiso/perf": "contributor",
        "uiso/thmb": "artwork",
        "uiso/titl": "title",
    ]
}
