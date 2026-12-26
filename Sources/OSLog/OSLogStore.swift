// Reading back what the process logged: `OSLogStore` with the current process's scope, its entries and positions.
//
// Apple's store reads the system's log. Android's log (logcat) holds lines of text, without subsystems, formats or
// signposts, so here the store is the process's own record: every message and signpost this module writes (through
// `Logger`, `os_log`, `OSSignposter` and `os_signpost`) is also kept in memory, up to
// `OSLogSettings.storeCapacity` entries, and `getEntries` reads them back.

#if canImport(Android)
import Android
#elseif canImport(Glibc)
import Glibc
#elseif canImport(Musl)
import Musl
#elseif canImport(Darwin)
import Darwin
#endif

/// An activity's identifier. AndroidKit has no activities, so entries carry 0.
public typealias os_activity_id_t = UInt64

// MARK: Entries

/// An entry of the log store.
open class OSLogEntry: NSObject {
    /// How long the system keeps an entry.
    public enum StoreCategory: Int, Sendable {
        case undefined = 0
        case metadata = 1
        case shortTerm = 2
        case longTermAuto = 3
        case longTerm1 = 4
        case longTerm3 = 5
        case longTerm7 = 6
        case longTerm14 = 7
        case longTerm30 = 8
    }

    private let _date: Date
    private let _message: String

    init(date: Date, composedMessage: String) {
        _date = date
        _message = composedMessage
        super.init()
    }

    /// The message as it was written, with hidden values as they were written.
    open var composedMessage: String { _message }
    /// When it was written.
    open var date: Date { _date }
    /// Where it's kept: in memory only here, so `.shortTerm`.
    open var storeCategory: OSLogEntry.StoreCategory { .shortTerm }

    open override var description: String { "\(type(of: self))(\(_date)): \(_message)" }
}

/// An entry written by a process: which one, and the thread and activity it was on.
public protocol OSLogEntryFromProcess {
    var activityIdentifier: os_activity_id_t { get }
    var process: String { get }
    var processIdentifier: pid_t { get }
    var sender: String { get }
    var threadIdentifier: UInt64 { get }
}

/// An entry with a subsystem, a category and a format string with its arguments.
public protocol OSLogEntryWithPayload {
    var category: String { get }
    var components: [OSLogMessageComponent] { get }
    var formatString: String { get }
    var subsystem: String { get }
}

/// Where and how an entry was written, shared by the entry classes.
struct _EntryOrigin {
    var subsystem: String
    var category: String
    var formatString: String
    var components: [_RenderedComponent]
    var threadIdentifier: UInt64

    var publicComponents: [OSLogMessageComponent] { components.map(OSLogMessageComponent.init) }
}

/// A message logged at a level.
open class OSLogEntryLog: OSLogEntry, OSLogEntryFromProcess, OSLogEntryWithPayload {
    /// The level a message was logged at.
    public enum Level: Int, Sendable {
        case undefined = 0
        case debug = 1
        case info = 2
        case notice = 3
        case error = 4
        case fault = 5
    }

    private let origin: _EntryOrigin
    private let _level: Level

    init(date: Date, message: String, level: Level, origin: _EntryOrigin) {
        self.origin = origin
        _level = level
        super.init(date: date, composedMessage: message)
    }

    open var level: OSLogEntryLog.Level { _level }
    open var activityIdentifier: os_activity_id_t { 0 }
    open var process: String { _processName }
    open var processIdentifier: pid_t { getpid() }
    open var sender: String { _processName }
    open var threadIdentifier: UInt64 { origin.threadIdentifier }
    open var category: String { origin.category }
    open var components: [OSLogMessageComponent] { origin.publicComponents }
    open var formatString: String { origin.formatString }
    open var subsystem: String { origin.subsystem }
}

/// A signpost: a point of interest, or the start or end of an interval.
open class OSLogEntrySignpost: OSLogEntry, OSLogEntryFromProcess, OSLogEntryWithPayload {
    /// What a signpost marks.
    public enum SignpostType: Int, Sendable {
        case undefined = 0
        case intervalBegin = 1
        case intervalEnd = 2
        case event = 3
    }

    private let origin: _EntryOrigin
    private let _identifier: os_signpost_id_t
    private let _name: String
    private let _type: SignpostType

    init(date: Date, message: String, identifier: os_signpost_id_t, name: String, type: SignpostType, origin: _EntryOrigin) {
        self.origin = origin
        _identifier = identifier
        _name = name
        _type = type
        super.init(date: date, composedMessage: message)
    }

    open var signpostIdentifier: os_signpost_id_t { _identifier }
    open var signpostName: String { _name }
    open var signpostType: OSLogEntrySignpost.SignpostType { _type }
    open var activityIdentifier: os_activity_id_t { 0 }
    open var process: String { _processName }
    open var processIdentifier: pid_t { getpid() }
    open var sender: String { _processName }
    open var threadIdentifier: UInt64 { origin.threadIdentifier }
    open var category: String { origin.category }
    open var components: [OSLogMessageComponent] { origin.publicComponents }
    open var formatString: String { origin.formatString }
    open var subsystem: String { origin.subsystem }
}

/// The start of an activity. AndroidKit records no activities, so the store never returns one.
open class OSLogEntryActivity: OSLogEntry, OSLogEntryFromProcess {
    open var parentActivityIdentifier: os_activity_id_t { 0 }
    open var activityIdentifier: os_activity_id_t { 0 }
    open var process: String { _processName }
    open var processIdentifier: pid_t { getpid() }
    open var sender: String { _processName }
    open var threadIdentifier: UInt64 { 0 }
}

/// A marker between parts of the log, such as a boot. The store here never returns one.
open class OSLogEntryBoundary: OSLogEntry {}

private let _processName = ProcessInfo.processInfo.processName

// MARK: Message components

/// One placeholder of an entry's format string, with the literal text before it and its argument.
open class OSLogMessageComponent: NSObject {
    /// The kind of an argument.
    public enum ArgumentCategory: Int, Sendable {
        case undefined = 0
        case data = 1
        case double = 2
        case int64 = 3
        case string = 4
        case uInt64 = 5
    }

    /// An argument's value. Hidden (private) values are `.undefined`.
    public enum Argument {
        case undefined
        case data(Data)
        case double(Double)
        case signed(Int64)
        case string(String)
        case unsigned(UInt64)
    }

    private let _formatSubstring: String
    private let _placeholder: String
    private let _argument: Argument

    init(_ component: _RenderedComponent) {
        _formatSubstring = component.formatSubstring
        _placeholder = component.placeholder
        _argument = component.argument
        super.init()
    }

    /// The literal text before the placeholder.
    open var formatSubstring: String { _formatSubstring }
    /// The placeholder, e.g. `%{public}s`; empty for the text after the last one.
    open var placeholder: String { _placeholder }

    public var argument: OSLogMessageComponent.Argument { _argument }

    open var argumentCategory: OSLogMessageComponent.ArgumentCategory {
        switch _argument {
        case .undefined: .undefined
        case .data: .data
        case .double: .double
        case .signed: .int64
        case .string: .string
        case .unsigned: .uInt64
        }
    }

    open var argumentDataValue: Data? {
        if case .data(let value) = _argument { return value }
        return nil
    }

    open var argumentDoubleValue: Double {
        if case .double(let value) = _argument { return value }
        return 0
    }

    open var argumentInt64Value: Int64 {
        switch _argument {
        case .signed(let value): value
        case .unsigned(let value): Int64(truncatingIfNeeded: value)
        default: 0
        }
    }

    open var argumentUInt64Value: UInt64 {
        switch _argument {
        case .unsigned(let value): value
        case .signed(let value): UInt64(truncatingIfNeeded: value)
        default: 0
        }
    }

    open var argumentNumberValue: NSNumber? {
        switch _argument {
        case .double(let value): NSNumber(value: value)
        case .signed(let value): NSNumber(value: value)
        case .unsigned(let value): NSNumber(value: value)
        default: nil
        }
    }

    open var argumentStringValue: String? {
        if case .string(let value) = _argument { return value }
        return nil
    }
}

// MARK: The store

/// A place in the store to read from.
open class OSLogPosition: NSObject {
    let date: Date

    init(date: Date) {
        self.date = date
        super.init()
    }

    open override func isEqual(_ object: Any?) -> Bool { (object as? OSLogPosition)?.date == date }
    open override var hash: Int { date.hashValue }
}

/// Goes through a snapshot of the store's entries.
open class OSLogEnumerator: NSEnumerator, @unchecked Sendable {
    /// How to go through the entries.
    public struct Options: OptionSet, Sendable {
        public let rawValue: UInt
        public init(rawValue: UInt) { self.rawValue = rawValue }

        /// From the newest entry to the oldest.
        public static var reverse: OSLogEnumerator.Options { Options(rawValue: 0x01) }
    }

    private var entries: IndexingIterator<[OSLogEntry]>

    init(_ entries: [OSLogEntry]) {
        self.entries = entries.makeIterator()
        super.init()
    }

    open override func nextObject() -> Any? { entries.next() }
}

/// Errors from opening a store.
enum _OSLogStoreError: Error, CustomStringConvertible {
    case archivesNotSupported(URL)

    var description: String {
        switch self {
        case .archivesNotSupported(let url): "Log archives can't be read on Android: \(url.path)"
        }
    }
}

/// The log entries of the current process that this module wrote.
open class OSLogStore: NSObject {
    /// Which entries a store holds.
    public enum Scope: Int, Sendable {
        /// The current process's entries.
        case currentProcessIdentifier = 1
    }

    private let scope: Scope

    init(_scope scope: Scope) {
        self.scope = scope
        super.init()
    }

    /// A store of the current process's entries: those `Logger`, `os_log`, `OSSignposter` and `os_signpost` wrote
    /// since the process started, up to `OSLogSettings.storeCapacity` of the newest.
    public convenience init(scope: OSLogStore.Scope) throws {
        self.init(_scope: scope)
    }

    /// A store read from a `.logarchive`, which only Apple's tools write.
    @available(Android, unavailable, message: "Not available on Android: there are no log archives to open")
    public convenience init(url: URL) throws {
        throw _OSLogStoreError.archivesNotSupported(url)
    }

    /// The same as `init(url:)`.
    @available(Android, unavailable, message: "Not available on Android: there are no log archives to open")
    public convenience init(URL url: URL) throws {
        throw _OSLogStoreError.archivesNotSupported(url)
    }

    /// The entries in order of time (newest first with `.reverse`), from `position` on (back from it, with
    /// `.reverse`), that `predicate` accepts. `NSPredicate(block:)` works; format predicates need Foundation's
    /// support for them.
    public func getEntries(with options: OSLogEnumerator.Options = [], at position: OSLogPosition? = nil,
                           matching predicate: NSPredicate? = nil) throws -> AnySequence<OSLogEntry> {
        var entries = _OSLogStoreBuffer.snapshot()
        let reverse = options.contains(.reverse)
        if let position {
            entries = entries.filter { reverse ? $0.date <= position.date : $0.date >= position.date }
        }
        if let predicate { entries = entries.filter { predicate.evaluate(with: $0) } }
        if reverse { entries.reverse() }
        // A new enumerator for each pass, so the sequence can be read more than once.
        return AnySequence { () -> AnyIterator<OSLogEntry> in
            let enumerator = OSLogEnumerator(entries)
            return AnyIterator { enumerator.nextObject() as? OSLogEntry }
        }
    }

    /// The position at `date`.
    public func position(date: Date) -> OSLogPosition { OSLogPosition(date: date) }

    /// The position `seconds` from now, the end of the store (negative for earlier).
    public func position(timeIntervalSinceEnd seconds: TimeInterval) -> OSLogPosition {
        OSLogPosition(date: Date().addingTimeInterval(seconds))
    }

    /// The position `seconds` after the device last booted.
    public func position(timeIntervalSinceLatestBoot seconds: TimeInterval) -> OSLogPosition {
        OSLogPosition(date: _bootDate().addingTimeInterval(seconds))
    }
}

/// When the device booted: now, less the time since boot (suspended time included).
func _bootDate() -> Date {
    #if canImport(Darwin)
    let uptime = ProcessInfo.processInfo.systemUptime
    #else
    var time = timespec()
    clock_gettime(CLOCK_BOOTTIME, &time)
    let uptime = TimeInterval(time.tv_sec) + TimeInterval(time.tv_nsec) / 1_000_000_000
    #endif
    return Date().addingTimeInterval(-uptime)
}

/// The calling thread's identifier.
func _threadIdentifier() -> UInt64 {
    #if canImport(Android)
    UInt64(truncatingIfNeeded: gettid())
    #elseif canImport(Darwin)
    var id: UInt64 = 0
    pthread_threadid_np(nil, &id)
    return id
    #else
    UInt64(truncatingIfNeeded: pthread_self())
    #endif
}

/// The entries the store returns, newest last, at most `OSLogSettings.storeCapacity`.
enum _OSLogStoreBuffer {
    private struct Ring {
        var entries: [OSLogEntry] = []
        /// Where the oldest entry is, once the ring is full.
        var start = 0
    }

    private static let ring = _Locked(Ring())

    static func append(_ entry: OSLogEntry) {
        let capacity = OSLogSettings.storeCapacity
        guard capacity > 0 else { return }
        ring.withLock { ring in
            if ring.entries.count > capacity {
                // The capacity shrank: keep the newest.
                ring.entries = Array((ring.entries[ring.start...] + ring.entries[..<ring.start]).suffix(capacity))
                ring.start = 0
            }
            if ring.entries.count < capacity {
                ring.entries.append(entry)
            } else {
                ring.entries[ring.start] = entry
                ring.start = (ring.start + 1) % capacity
            }
        }
    }

    static func snapshot() -> [OSLogEntry] {
        ring.withLock { ring in Array(ring.entries[ring.start...] + ring.entries[..<ring.start]) }
    }

    /// Empties the store (for tests).
    static func removeAll() {
        ring.withLock { $0 = Ring() }
    }

    static func recordLog(type: OSLogType, subsystem: String, category: String, message: _RenderedMessage) {
        guard OSLogSettings.storeCapacity > 0 else { return }
        let level: OSLogEntryLog.Level = switch type {
        case .debug: .debug
        case .info: .info
        case .error: .error
        case .fault: .fault
        default: .notice
        }
        let origin = _EntryOrigin(subsystem: subsystem, category: category, formatString: message.format,
                                  components: message.components, threadIdentifier: _threadIdentifier())
        append(OSLogEntryLog(date: Date(), message: message.text, level: level, origin: origin))
    }

    static func recordSignpost(type: OSLogEntrySignpost.SignpostType, id: os_signpost_id_t, name: String, subsystem: String,
                               category: String, message: _RenderedMessage) {
        guard OSLogSettings.storeCapacity > 0 else { return }
        let origin = _EntryOrigin(subsystem: subsystem, category: category, formatString: message.format,
                                  components: message.components, threadIdentifier: _threadIdentifier())
        append(OSLogEntrySignpost(date: Date(), message: message.text, identifier: id, name: name, type: type, origin: origin))
    }
}

extension OSLogStore {
    /// Empties the store of the current process. AndroidKit only, for tests.
    @_spi(Testing) public static func _removeAllEntries() { _OSLogStoreBuffer.removeAll() }
}
