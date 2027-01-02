// Where messages go: logcat on Android (standard error elsewhere), through CAndroidNDK's `auk_log`, and
// the settings that decide what's written. Not part of Apple's API.

// Hidden from OSLog's clients, which then don't need CAndroidNDK's module map: swift-syntax imports `os`
// whenever it can see it, and AndroidKit's `os` is next to it in a package's build folder.
@_implementationOnly import CAndroidNDK

/// Settings for how AndroidKit writes log messages. Apple's platforms have none of these: there the
/// logging system and its profiles decide.
public enum OSLogSettings {
    private struct State {
        #if DEBUG
        var revealsPrivateValues = true
        #else
        var revealsPrivateValues = false
        #endif
        var minimumType: OSLogType = .debug
        var storeCapacity = 5000
    }

    private static let state = _Locked(State())

    /// Whether values marked private or sensitive (and strings and objects with the automatic privacy)
    /// are written as they are, instead of `<private>` or a hash. On by default in debug builds of the
    /// OSLog module, off in release builds. Safe to change from any thread.
    public static var revealsPrivateValues: Bool {
        get { state.withLock { $0.revealsPrivateValues } }
        set { state.withLock { $0.revealsPrivateValues = newValue } }
    }

    /// The least important level that's written, in the order debug, info, default, error, fault.
    /// Messages below it are dropped without evaluating their interpolated values. `.debug`, so
    /// everything is written, by default.
    public static var minimumType: OSLogType {
        get { state.withLock { $0.minimumType } }
        set { state.withLock { $0.minimumType = newValue } }
    }

    /// How many of the newest messages and signposts `OSLogStore` keeps in memory for the process to read back
    /// (5000 by default). 0 keeps none. Messages below ``minimumType`` and those of disabled logs aren't kept.
    public static var storeCapacity: Int {
        get { state.withLock { $0.storeCapacity } }
        set { state.withLock { $0.storeCapacity = max(0, newValue) } }
    }
}

/// A message as it was written, for tests.
@_spi(Testing) public struct _OSLogRecord: Sendable, Equatable {
    /// The level it was logged at.
    public let type: OSLogType
    /// The logcat priority it was written at.
    public let priority: Int32
    /// The logcat tag.
    public let tag: String
    /// The whole message with its category prefix, before splitting.
    public let message: String
    /// The lines as written, each at most ``_OSLogOutput/maximumEntryBytes`` long with its tag.
    public let entries: [String]
}

/// Captures what's written, for tests.
@_spi(Testing) public enum _OSLogOutput {
    /// Logcat drops entries over about 4 KB (tag and message together); longer messages are split below it.
    public static let maximumEntryBytes = 4000

    private static let capture = _Locked<[_OSLogRecord]?>(nil)

    /// Runs `body`, collecting the messages written meanwhile instead of writing them, and returns them.
    /// Captures from different threads during `body` are collected too.
    public static func capturing(_ body: () throws -> Void) rethrows -> [_OSLogRecord] {
        let previous = capture.withLock { state -> [_OSLogRecord]? in
            defer { state = [] }
            return state
        }
        defer { capture.withLock { $0 = previous } }
        try body()
        return capture.withLock { $0 ?? [] }
    }

    /// Splits a message into logcat entries (see ``_OSLogOutput/split(_:prefix:limit:)``) for a tag, so
    /// each entry with the tag fits in ``maximumEntryBytes``. (A tag of nearly that size itself leaves no
    /// room; entries then get at least 8 bytes each.)
    public static func entries(for message: String, prefix: String, tag: String) -> [String] {
        split(message, prefix: prefix, limit: maximumEntryBytes - tag.utf8.count - 2)
    }

    /// Splits `message` into pieces of at most `limit` UTF-8 bytes, each starting with `prefix`. A piece
    /// ends after the last line break that fits (the break itself, LF or CRLF, is dropped), otherwise at
    /// the last whole character (extended grapheme cluster, or Unicode scalar for a single cluster longer
    /// than the room) that fits. A prefix longer than half the limit is cut to that, at a character
    /// boundary, so the message always has room. `limit` is taken as at least 8. NULs, which would end the
    /// C string early, become U+FFFD.
    public static func split(_ message: String, prefix: String, limit: Int) -> [String] {
        let message = message.contains("\0") ? String(message.map { $0 == "\0" ? "\u{FFFD}" : $0 }) : message
        let limit = max(limit, 8)
        let prefix = _truncated(prefix, toBytes: limit / 2)
        // At least 4 bytes, so any one scalar fits.
        let room = limit - prefix.utf8.count
        if message.utf8.count <= room { return [prefix + message] }

        var pieces: [String] = []
        var rest = Substring(message)
        while !rest.isEmpty {
            if rest.utf8.count <= room {
                pieces.append(prefix + rest)
                break
            }
            // The longest run of whole characters that fits.
            var end = rest.startIndex
            var bytes = 0
            var lastBreak: Substring.Index?
            for index in rest.indices {
                let size = rest[index].utf8.count
                if bytes + size > room { break }
                bytes += size
                end = rest.index(after: index)
                if rest[index] == "\n" || rest[index] == "\r\n" { lastBreak = end }
            }
            if end == rest.startIndex {
                // A single character larger than the room: cut it between scalars.
                var scalarEnd = rest.unicodeScalars.startIndex
                var scalarBytes = 0
                for index in rest.unicodeScalars.indices {
                    let size = String(rest.unicodeScalars[index]).utf8.count
                    if scalarBytes + size > room { break }
                    scalarBytes += size
                    scalarEnd = rest.unicodeScalars.index(after: index)
                }
                end = scalarEnd == rest.startIndex ? rest.unicodeScalars.index(after: rest.startIndex) : scalarEnd
            } else if let lastBreak, lastBreak < end {
                end = lastBreak
            }
            var piece = rest[rest.startIndex..<end]
            if let last = piece.last, last == "\n" || last == "\r\n" { piece = piece.dropLast() }
            pieces.append(prefix + piece)
            rest = rest[end...]
        }
        return pieces
    }

    /// The longest run of whole characters of `text` (whole scalars, for a character that alone is too
    /// long) within `bytes` UTF-8 bytes.
    static func _truncated(_ text: String, toBytes bytes: Int) -> String {
        guard text.utf8.count > bytes else { return text }
        var result = ""
        var used = 0
        for character in text {
            let size = character.utf8.count
            if used + size > bytes {
                for scalar in character.unicodeScalars {
                    let scalarSize = String(scalar).utf8.count
                    guard used + scalarSize <= bytes else { break }
                    result.unicodeScalars.append(scalar)
                    used += scalarSize
                }
                break
            }
            result.append(character)
            used += size
        }
        return result
    }

    /// Writes one message: logcat tag `subsystem` (or `OSLog` when it's empty) and `[category] ` before
    /// each entry (nothing when the category is empty).
    static func write(type: OSLogType, subsystem: String, category: String, message: String) {
        let tag = subsystem.isEmpty ? "OSLog" : subsystem
        let prefix = category.isEmpty ? "" : "[\(category)] "
        let entries = entries(for: message, prefix: prefix, tag: tag)
        let priority = type.androidPriority
        let captured = capture.withLock { records -> Bool in
            guard records != nil else { return false }
            records?.append(_OSLogRecord(type: type, priority: priority, tag: tag, message: prefix + message, entries: entries))
            return true
        }
        guard !captured else { return }
        for entry in entries {
            tag.withCString { tagPointer in
                entry.withCString { auk_log(priority, tagPointer, $0) }
            }
        }
    }
}

/// Writes `message` if `type` is at or above the minimum and the log is enabled, and keeps it for `OSLogStore`.
/// Renders it only then.
func _emit(type: OSLogType, subsystem: String, category: String, enabled: Bool, _ message: () -> _RenderedMessage) {
    guard enabled, type.severity >= OSLogSettings.minimumType.severity else { return }
    let rendered = message()
    _OSLogOutput.write(type: type, subsystem: subsystem, category: category, message: rendered.text)
    _OSLogStoreBuffer.recordLog(type: type, subsystem: subsystem, category: category, message: rendered)
}

// Signposts, to Android's system trace (Perfetto, systrace) through the NDK's ATrace calls.

/// Whether the system is recording a trace.
func _traceEnabled() -> Bool { auk_trace_enabled() != 0 }

/// A section name for the trace: `category:name`, or just the name.
private func _traceName(_ name: String, category: String) -> String {
    category.isEmpty ? name : category + ":" + name
}

/// The async-section cookie for a signpost ID (ATrace takes 32 bits).
private func _traceCookie(_ id: UInt64) -> Int32 {
    Int32(truncatingIfNeeded: id ^ (id >> 32))
}

func _traceInstant(_ name: String, category: String) {
    _traceName(name, category: category).withCString { auk_trace_instant($0) }
}

func _traceBegin(_ name: String, category: String, id: UInt64) {
    _traceName(name, category: category).withCString { auk_trace_begin_async($0, _traceCookie(id)) }
}

func _traceEnd(_ name: String, category: String, id: UInt64) {
    _traceName(name, category: category).withCString { auk_trace_end_async($0, _traceCookie(id)) }
}
