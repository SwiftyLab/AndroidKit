// Signposts: `OSSignposter`, `OSSignpostID` and `os_signpost`. Each one goes to Android's system trace through the
// NDK's ATrace calls (an interval as an async section, which may end on another thread; an event as an empty
// section), where Perfetto and Android Studio's profiler show it while a trace is recording, and to the process's
// `OSLogStore` as an `OSLogEntrySignpost`.

/// A signpost's identifier.
public typealias os_signpost_id_t = UInt64

/// The metadata a signpost carries: a log message.
public typealias SignpostMetadata = OSLogMessage

/// Whether a signpost begins an interval, ends one, or marks a point.
public struct OSSignpostType: RawRepresentable, Hashable, Sendable {
    public var rawValue: UInt8

    public init(_ rawValue: UInt8) { self.rawValue = rawValue }
    public init(rawValue: UInt8) { self.rawValue = rawValue }

    /// A point of interest.
    public static let event = OSSignpostType(0x00)
    /// The start of an interval.
    public static let begin = OSSignpostType(0x01)
    /// The end of an interval.
    public static let end = OSSignpostType(0x02)
}

/// Marks a signpost as the start of an animation interval.
public enum OSSignpostAnimationBegin: Hashable, Sendable {
    case animationBegin
}

/// The format strings `os_signpost` takes for animation intervals.
public enum AnimationFormatString {
    /// A format string literal for an animation interval's begin signpost.
    @frozen public struct OSLogMessage: ExpressibleByStringLiteral {
        public typealias StringLiteralType = String
        public typealias ExtendedGraphemeClusterLiteralType = String
        public typealias UnicodeScalarLiteralType = String

        let format: String

        public init(stringLiteral value: String) { format = value }
        public init(extendedGraphemeClusterLiteral value: String) { format = value }
        public init(unicodeScalarLiteral value: String) { format = value }
    }
}

/// Identifies a signpost interval, so that its begin and end pair up when intervals of the same name overlap.
public struct OSSignpostID: Comparable, Sendable {
    public let rawValue: os_signpost_id_t

    /// The ID with the value `value`.
    public init(_ value: UInt64) { rawValue = value }

    /// A new ID, unique in the process (`.null` for a disabled log).
    public init(log: OSLog) {
        self.init(log.isEnabled ? _nextSignpostID() : 0)
    }

    /// The ID for `object`, the same each time for the same object (`.null` for a disabled log).
    public init(log: OSLog, object: AnyObject) {
        self.init(log.isEnabled ? _signpostID(for: object) : 0)
    }

    /// For intervals that never overlap within their name: no ID is needed to pair them.
    public static let exclusive = OSSignpostID(0xEEEE_B0B5_B2B2_EEEE)
    /// An ID that isn't valid.
    public static let invalid = OSSignpostID(~0)
    /// No ID (what a disabled log gives).
    public static let null = OSSignpostID(0)

    public static func < (a: OSSignpostID, b: OSSignpostID) -> Bool { a.rawValue < b.rawValue }
    public static func == (a: OSSignpostID, b: OSSignpostID) -> Bool { a.rawValue == b.rawValue }
}

private let _signpostCounter = _Locked<UInt64>(0)

/// A new process-unique ID: never null, invalid or exclusive.
private func _nextSignpostID() -> UInt64 {
    _signpostCounter.withLock { counter in
        repeat { counter &+= 1 } while counter == 0 || counter == ~0 || counter == OSSignpostID.exclusive.rawValue
        return counter
    }
}

/// An object's address, as its ID.
private func _signpostID(for object: AnyObject) -> UInt64 {
    UInt64(UInt(bitPattern: Unmanaged.passUnretained(object).toOpaque()))
}

/// An interval a signposter began, to hand back when it ends.
public class OSSignpostIntervalState: Codable, @unchecked Sendable {
    let id: OSSignpostID
    /// Whether it's still open: ending it again does nothing.
    private let open = _Locked(true)

    init(id: OSSignpostID) { self.id = id }

    /// The state of an interval that began elsewhere with `id` (in another process, or decoded).
    public static func beginState(id: OSSignpostID) -> OSSignpostIntervalState { OSSignpostIntervalState(id: id) }

    private enum CodingKeys: String, CodingKey { case id }

    public required init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = OSSignpostID(try container.decode(UInt64.self, forKey: .id))
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id.rawValue, forKey: .id)
    }

    /// Closes it; false if it was already closed.
    func close() -> Bool {
        open.withLock { isOpen in
            defer { isOpen = false }
            return isOpen
        }
    }
}

/// Marks intervals and points of interest for a subsystem and category, for profiling.
public struct OSSignposter: Sendable {
    let subsystem: String
    let category: String
    let enabled: Bool

    /// A signposter for `category` within `subsystem`.
    public init(subsystem: String, category: String) {
        self.subsystem = subsystem
        self.category = category
        enabled = true
    }

    /// A signposter for one of the special categories, written as an ordinary category.
    public init(subsystem: String, category: OSLog.Category) {
        self.init(subsystem: subsystem, category: category.rawValue)
    }

    /// A signposter without a subsystem or category.
    public init() {
        self.init(subsystem: "", category: "")
    }

    /// A signposter for where `logHandle` writes.
    public init(logHandle: OSLog) {
        subsystem = logHandle.subsystem
        category = logHandle.category
        enabled = logHandle.isEnabled
    }

    /// A signposter for where `logger` writes.
    public init(logger: Logger) {
        subsystem = logger.subsystem
        category = logger.category
        enabled = logger.isEnabled
    }

    /// A signposter that records nothing.
    public static var disabled: OSSignposter { OSSignposter(logHandle: .disabled) }

    /// Whether its signposts are recorded: false only for ``disabled``.
    public var isEnabled: Bool { enabled }

    /// A new ID, unique in the process.
    public func makeSignpostID() -> OSSignpostID {
        enabled ? OSSignpostID(_nextSignpostID()) : .null
    }

    /// The ID for `object`, the same each time for the same object.
    public func makeSignpostID(from object: AnyObject) -> OSSignpostID {
        enabled ? OSSignpostID(_signpostID(for: object)) : .null
    }

    /// Marks a point of interest.
    public func emitEvent(_ name: StaticString, id: OSSignpostID = .exclusive, _ message: SignpostMetadata) {
        record(.event, name, id) { message.renderParts(revealingPrivateValues: OSLogSettings.revealsPrivateValues) }
    }

    /// Marks a point of interest without metadata.
    public func emitEvent(_ name: StaticString, id: OSSignpostID = .exclusive) {
        record(.event, name, id) { _RenderedMessage() }
    }

    /// Begins an interval; end it with ``endInterval(_:_:_:)``, with the same name.
    public func beginInterval(_ name: StaticString, id: OSSignpostID = .exclusive, _ message: SignpostMetadata) -> OSSignpostIntervalState {
        record(.intervalBegin, name, id) { message.renderParts(revealingPrivateValues: OSLogSettings.revealsPrivateValues) }
        return OSSignpostIntervalState(id: id)
    }

    /// Begins an interval without metadata.
    public func beginInterval(_ name: StaticString, id: OSSignpostID = .exclusive) -> OSSignpostIntervalState {
        record(.intervalBegin, name, id) { _RenderedMessage() }
        return OSSignpostIntervalState(id: id)
    }

    /// Begins an interval during which an animation runs. Android's trace has no animation intervals, so it's an
    /// ordinary one.
    public func beginAnimationInterval(_ name: StaticString, id: OSSignpostID = .exclusive) -> OSSignpostIntervalState {
        beginInterval(name, id: id)
    }

    /// Begins an animation interval with metadata, as an ordinary interval.
    public func beginAnimationInterval(_ name: StaticString, id: OSSignpostID = .exclusive, _ message: SignpostMetadata) -> OSSignpostIntervalState {
        beginInterval(name, id: id, message)
    }

    /// Ends the interval `state` came from. Ending it a second time does nothing.
    public func endInterval(_ name: StaticString, _ state: OSSignpostIntervalState, _ message: SignpostMetadata) {
        guard state.close() else { return }
        record(.intervalEnd, name, state.id) { message.renderParts(revealingPrivateValues: OSLogSettings.revealsPrivateValues) }
    }

    /// Ends the interval `state` came from, without metadata.
    public func endInterval(_ name: StaticString, _ state: OSSignpostIntervalState) {
        guard state.close() else { return }
        record(.intervalEnd, name, state.id) { _RenderedMessage() }
    }

    /// Runs `task` inside an interval, ending it however `task` returns.
    public func withIntervalSignpost<T>(_ name: StaticString, id: OSSignpostID = .exclusive, _ message: SignpostMetadata,
                                        around task: () throws -> T) rethrows -> T {
        let state = beginInterval(name, id: id, message)
        defer { endInterval(name, state) }
        return try task()
    }

    /// Runs `task` inside an interval without metadata.
    public func withIntervalSignpost<T>(_ name: StaticString, id: OSSignpostID = .exclusive, around task: () throws -> T) rethrows -> T {
        let state = beginInterval(name, id: id)
        defer { endInterval(name, state) }
        return try task()
    }

    private func record(_ type: OSLogEntrySignpost.SignpostType, _ name: StaticString, _ id: OSSignpostID,
                        _ message: () -> _RenderedMessage) {
        _signpost(type, enabled: enabled, subsystem: subsystem, category: category, name: name.description, id: id.rawValue, message)
    }
}

/// Sends a signpost to the trace and the store.
func _signpost(_ type: OSLogEntrySignpost.SignpostType, enabled: Bool, subsystem: String, category: String, name: String,
               id: os_signpost_id_t, _ message: () -> _RenderedMessage) {
    guard enabled, id != OSSignpostID.null.rawValue, id != OSSignpostID.invalid.rawValue else { return }
    switch type {
    case .intervalBegin: _traceBegin(name, category: category, id: id)
    case .intervalEnd: _traceEnd(name, category: category, id: id)
    default: _traceInstant(name, category: category)
    }
    _OSLogStoreBuffer.recordSignpost(type: type, id: id, name: name, subsystem: subsystem, category: category, message: message())
}

private func _signpostEntryType(_ type: OSSignpostType) -> OSLogEntrySignpost.SignpostType {
    switch type {
    case .begin: .intervalBegin
    case .end: .intervalEnd
    case .event: .event
    default: .undefined
    }
}

/// Emits a signpost of `type` named `name` to `log`. `dso` is accepted and unused.
public func os_signpost(_ type: OSSignpostType, dso: UnsafeRawPointer = #dsohandle, log: OSLog, name: StaticString,
                        signpostID: OSSignpostID = .exclusive) {
    _signpost(_signpostEntryType(type), enabled: log.isEnabled, subsystem: log.subsystem, category: log.category,
              name: name.description, id: signpostID.rawValue) { _RenderedMessage() }
}

/// Emits a signpost with a printf-style message, formatted as `os_log` formats it.
public func os_signpost(_ type: OSSignpostType, dso: UnsafeRawPointer = #dsohandle, log: OSLog, name: StaticString,
                        signpostID: OSSignpostID = .exclusive, _ format: StaticString, _ arguments: any CVarArg...) {
    _signpost(_signpostEntryType(type), enabled: log.isEnabled, subsystem: log.subsystem, category: log.category,
              name: name.description, id: signpostID.rawValue) {
        _formatLogMessageParts(format.description, arguments, revealingPrivateValues: OSLogSettings.revealsPrivateValues)
    }
}

/// Begins an animation interval: an ordinary interval here.
public func os_signpost(_ animationBegin: OSSignpostAnimationBegin, dso: UnsafeRawPointer = #dsohandle, log: OSLog,
                        name: StaticString, signpostID: OSSignpostID = .exclusive) {
    os_signpost(.begin, dso: dso, log: log, name: name, signpostID: signpostID)
}

/// Begins an animation interval with a printf-style message: an ordinary interval here.
public func os_signpost(_ animationBegin: OSSignpostAnimationBegin, dso: UnsafeRawPointer = #dsohandle, log: OSLog,
                        name: StaticString, signpostID: OSSignpostID = .exclusive, _ format: AnimationFormatString.OSLogMessage,
                        _ arguments: any CVarArg...) {
    _signpost(.intervalBegin, enabled: log.isEnabled, subsystem: log.subsystem, category: log.category,
              name: name.description, id: signpostID.rawValue) {
        _formatLogMessageParts(format.format, arguments, revealingPrivateValues: OSLogSettings.revealsPrivateValues)
    }
}
