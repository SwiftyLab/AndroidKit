import Foundation

/// A DNS-SD TXT record: keys, each with no value, an empty value or bytes. Keys are matched without regard to case,
/// as DNS-SD says, and kept in the order they were added.
public struct NWTXTRecord: Equatable, Collection, CustomDebugStringConvertible, Sendable {
    /// A key's value.
    public enum Entry: Hashable, CustomDebugStringConvertible, Sendable {
        /// The key alone, without `=`.
        case none
        /// `key=` with nothing after it.
        case empty
        case string(String)
        case data(Data)

        /// `.none` for nil, `.empty` for no bytes, `.string` when the bytes are UTF-8, else `.data`.
        public init(_ data: Data?) {
            guard let data else { self = .none; return }
            if data.isEmpty { self = .empty } else if let text = String(data: data, encoding: .utf8) { self = .string(text) } else { self = .data(data) }
        }

        /// The value's bytes; nil for `.none`.
        public var data: Data? {
            switch self {
            case .none: nil
            case .empty: Data()
            case .string(let text): Data(text.utf8)
            case .data(let data): data
            }
        }

        public var debugDescription: String {
            switch self {
            case .none: "none"
            case .empty: "empty"
            case .string(let text): text
            case .data(let data): "\(data.count) bytes"
            }
        }
    }

    public typealias Element = (key: String, value: NWTXTRecord.Entry)
    public typealias Indices = DefaultIndices<NWTXTRecord>
    public typealias Iterator = IndexingIterator<NWTXTRecord>
    public typealias SubSequence = Slice<NWTXTRecord>

    /// A position in the record.
    public struct Index: Comparable, Sendable {
        fileprivate let offset: Int
        public static func < (lhs: NWTXTRecord.Index, rhs: NWTXTRecord.Index) -> Bool { lhs.offset < rhs.offset }
    }

    private var items: [(key: String, value: Entry)] = [] {
        didSet { wire = nil }
    }
    /// The bytes a parsed record came from, given back by `data` until the record changes, as on iOS: entries
    /// it couldn't read stay in them.
    private var wire: Data?
    /// Each parsed entry's bytes, by key folded to lowercase: written back as they came while the entry is unchanged.
    private var parsedEntries: [String: [UInt8]] = [:]

    public init(_ dictionary: [String: String] = [:]) {
        for key in dictionary.keys.sorted() { setEntry(.string(dictionary[key]!), for: key) }
    }

    public init(_ dataDictionary: [String: Data]) {
        for key in dataDictionary.keys.sorted() { setEntry(Entry(dataDictionary[key]!), for: key) }
    }

    public init(_ entryDictionary: [String: NWTXTRecord.Entry]) {
        for key in entryDictionary.keys.sorted() { setEntry(entryDictionary[key]!, for: key) }
    }

    /// Parses the record's wire form: strings of one length byte and up to 255 bytes, `key`, `key=` or `key=value`.
    /// As on iOS, a key is whatever bytes come before `=` (read as UTF-8, with replacement characters where they
    /// aren't), and when a key comes more than once, the last one counts.
    public init(_ data: Data) {
        let bytes = [UInt8](data)
        var offset = 0
        while offset < bytes.count {
            let length = Int(bytes[offset])
            offset += 1
            guard length > 0, offset + length <= bytes.count else { offset += length; continue }
            let string = bytes[offset..<offset + length]
            offset += length
            let key: String
            let entry: Entry
            if let equals = string.firstIndex(of: UInt8(ascii: "=")) {
                key = String(decoding: string[string.startIndex..<equals], as: UTF8.self)
                entry = Entry(Data(string[(equals + 1)...]))
            } else {
                key = String(decoding: string, as: UTF8.self)
                entry = .none
            }
            if let index = position(of: key) { items[index].value = entry } else { items.append((key, entry)) }
            parsedEntries[key.lowercased()] = Array(string)
        }
        wire = data
    }

    private func position(of key: String) -> Int? {
        let folded = key.lowercased()
        return items.firstIndex { $0.key.lowercased() == folded }
    }

    /// Adds or replaces a key's entry. False when the key is empty, has `=` or isn't printable ASCII.
    @discardableResult
    public mutating func setEntry(_ entry: NWTXTRecord.Entry, for key: String) -> Bool {
        guard !key.isEmpty, key.utf8.allSatisfy({ $0 >= 0x20 && $0 <= 0x7E && $0 != UInt8(ascii: "=") }) else { return false }
        if let index = position(of: key) { items[index].value = entry } else { items.append((key, entry)) }
        parsedEntries[key.lowercased()] = nil
        return true
    }

    /// Removes a key; false when it wasn't there.
    @discardableResult
    public mutating func removeEntry(key: String) -> Bool {
        guard let index = position(of: key) else { return false }
        items.remove(at: index)
        parsedEntries[key.lowercased()] = nil
        return true
    }

    public func getEntry(for key: String) -> NWTXTRecord.Entry? { position(of: key).map { items[$0].value } }

    public var entries: [String: NWTXTRecord.Entry] {
        Dictionary(items.map { ($0.key, $0.value) }, uniquingKeysWith: { first, _ in first })
    }

    /// The keys whose values are text: as on iOS, a key without `=` isn't here, and one with `=` and no value is an
    /// empty string.
    public var dictionary: [String: String] {
        var result: [String: String] = [:]
        for item in items {
            switch item.value {
            case .none: break
            case .empty: result[item.key] = ""
            case .string(let text): result[item.key] = text
            case .data(let data): if let text = String(data: data, encoding: .utf8) { result[item.key] = text }
            }
        }
        return result
    }

    public var dataDictionary: [String: Data] {
        var result: [String: Data] = [:]
        for item in items { result[item.key] = item.value.data ?? Data() }
        return result
    }

    public subscript(key: String) -> String? {
        get {
            switch getEntry(for: key) {
            case nil: nil
            case .none?, .empty?: ""
            case .string(let text)?: text
            case .data(let data)?: String(data: data, encoding: .utf8)
            }
        }
        set {
            if let newValue { setEntry(.string(newValue), for: key) } else { removeEntry(key: key) }
        }
    }

    /// The wire form.
    public var data: Data {
        if let wire { return wire }
        var bytes: [UInt8] = []
        for item in items {
            if let parsed = parsedEntries[item.key.lowercased()] {
                bytes.append(UInt8(parsed.count))
                bytes += parsed
                continue
            }
            var string = [UInt8](item.key.utf8)
            if let value = item.value.data { string.append(UInt8(ascii: "=")); string += value }
            string = Array(string.prefix(255))
            bytes.append(UInt8(string.count))
            bytes += string
        }
        return Data(bytes)
    }

    public var startIndex: NWTXTRecord.Index { Index(offset: 0) }
    public var endIndex: NWTXTRecord.Index { Index(offset: items.count) }
    public func index(after i: NWTXTRecord.Index) -> NWTXTRecord.Index { Index(offset: i.offset + 1) }
    public subscript(position: NWTXTRecord.Index) -> NWTXTRecord.Element { items[position.offset] }

    public static func == (lhs: NWTXTRecord, rhs: NWTXTRecord) -> Bool {
        lhs.items.count == rhs.items.count && lhs.items.allSatisfy { rhs.getEntry(for: $0.key) == $0.value }
    }

    public var debugDescription: String {
        "[" + items.map { "\($0.key)=\($0.value.debugDescription)" }.joined(separator: ", ") + "]"
    }
}
