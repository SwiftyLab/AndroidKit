import Foundation

/// A player item's access log: one event per stretch of playback, from loading the item to replacing it or to its
/// failure. The player fills it from what Android's `MediaPlayer` reports: when loading started and how long it
/// took, how long the item played, its stalls and seeks. What `MediaPlayer` doesn't report (bytes and bit rates
/// observed on the network, the server's address, dropped frames) is negative or nil, as iOS reports values it
/// doesn't know.
open class AVPlayerItemAccessLog: NSObject, NSCopying, @unchecked Sendable {
    let _events: [AVPlayerItemAccessLogEvent]

    init(_events events: [AVPlayerItemAccessLogEvent]) {
        _events = events
        super.init()
    }

    open var events: [AVPlayerItemAccessLogEvent] { _events }

    /// The log in the W3C Extended Log File Format, one line per event.
    open func extendedLogData() -> Data? { _ExtendedLog.data(Self.fields, _events.map(\._fields)) }

    open var extendedLogDataStringEncoding: UInt { String.Encoding.utf8.rawValue }

    open func copy(with zone: NSZone? = nil) -> Any { AVPlayerItemAccessLog(_events: _events.map { $0.copy() as! AVPlayerItemAccessLogEvent }) }

    static let fields = ["date", "time", "s-ip", "cs-uri", "c-start-time", "c-duration-watched", "c-startup-time",
                         "c-stalls", "c-seeks", "sc-indicated-bitrate", "c-playback-type", "s-playback-session-id"]
}

/// One stretch of an item's playback.
open class AVPlayerItemAccessLogEvent: NSObject, NSCopying, @unchecked Sendable {
    var _uri: String?
    var _playbackSessionID: String?
    var _playbackStartDate: Date?
    var _playbackStartOffset: TimeInterval = 0
    var _playbackType: String?
    var _startupTime: TimeInterval = -1
    var _durationWatched: TimeInterval = 0
    var _numberOfStalls = 0
    var _numberOfSeeks = 0
    var _indicatedBitrate: Double = -1
    var _averageVideoBitrate: Double = -1
    var _averageAudioBitrate: Double = -1
    var _numberOfMediaRequests = 0

    override init() { super.init() }

    open var numberOfMediaRequests: Int { _numberOfMediaRequests }
    open var playbackStartDate: Date? { _playbackStartDate }
    open var uri: String? { _uri }
    /// Nil: `MediaPlayer` doesn't say which address it connected to.
    open var serverAddress: String? { nil }
    open var numberOfServerAddressChanges: Int { 0 }
    open var playbackSessionID: String? { _playbackSessionID }
    open var playbackStartOffset: TimeInterval { _playbackStartOffset }
    /// -1: segment durations aren't reported.
    open var segmentsDownloadedDuration: TimeInterval { -1 }
    open var durationWatched: TimeInterval { _durationWatched }
    open var numberOfStalls: Int { _numberOfStalls }
    /// -1: bytes received aren't reported.
    open var numberOfBytesTransferred: Int64 { -1 }
    open var transferDuration: TimeInterval { -1 }
    open var observedBitrate: Double { -1 }
    open var indicatedBitrate: Double { _indicatedBitrate }
    open var indicatedAverageBitrate: Double { _indicatedBitrate }
    open var averageVideoBitrate: Double { _averageVideoBitrate }
    open var averageAudioBitrate: Double { _averageAudioBitrate }
    /// -1: dropped frames aren't reported.
    open var numberOfDroppedVideoFrames: Int { -1 }
    open var startupTime: TimeInterval { _startupTime }
    open var downloadOverdue: Int { 0 }
    open var observedMaxBitrate: Double { -1 }
    open var observedMinBitrate: Double { -1 }
    open var observedBitrateStandardDeviation: Double { -1 }
    open var playbackType: String? { _playbackType }
    open var mediaRequestsWWAN: Int { 0 }
    open var switchBitrate: Double { -1 }

    open func copy(with zone: NSZone? = nil) -> Any {
        let copy = AVPlayerItemAccessLogEvent()
        copy._uri = _uri
        copy._playbackSessionID = _playbackSessionID
        copy._playbackStartDate = _playbackStartDate
        copy._playbackStartOffset = _playbackStartOffset
        copy._playbackType = _playbackType
        copy._startupTime = _startupTime
        copy._durationWatched = _durationWatched
        copy._numberOfStalls = _numberOfStalls
        copy._numberOfSeeks = _numberOfSeeks
        copy._indicatedBitrate = _indicatedBitrate
        copy._averageVideoBitrate = _averageVideoBitrate
        copy._averageAudioBitrate = _averageAudioBitrate
        copy._numberOfMediaRequests = _numberOfMediaRequests
        return copy
    }

    var _fields: [String] {
        let (date, time) = _ExtendedLog.dateTime(_playbackStartDate)
        return [date, time, "-", _uri ?? "-", String(_playbackStartOffset), String(_durationWatched), String(_startupTime),
                String(_numberOfStalls), String(_numberOfSeeks), String(_indicatedBitrate), _playbackType ?? "-", _playbackSessionID ?? "-"]
    }
}

/// A player item's error log: the failures of its playback, newest last.
open class AVPlayerItemErrorLog: NSObject, NSCopying, @unchecked Sendable {
    let _events: [AVPlayerItemErrorLogEvent]

    init(_events events: [AVPlayerItemErrorLogEvent]) {
        _events = events
        super.init()
    }

    open var events: [AVPlayerItemErrorLogEvent] { _events }

    /// The log in the W3C Extended Log File Format, one line per event.
    open func extendedLogData() -> Data? { _ExtendedLog.data(Self.fields, _events.map(\._fields)) }

    open var extendedLogDataStringEncoding: UInt { String.Encoding.utf8.rawValue }

    open func copy(with zone: NSZone? = nil) -> Any { AVPlayerItemErrorLog(_events: _events) }

    static let fields = ["date", "time", "s-ip", "cs-uri", "status", "domain", "comment", "s-playback-session-id"]
}

/// One failure of an item's playback. `errorStatusCode` is `MediaPlayer`'s `extra` code (an HTTP status for
/// network failures where Android reports one, else its `MEDIA_ERROR_*` value), and `errorDomain` names Android's
/// player.
open class AVPlayerItemErrorLogEvent: NSObject, NSCopying, @unchecked Sendable {
    let _date: Date
    let _uri: String?
    let _statusCode: Int
    let _domain: String
    let _comment: String?
    let _sessionID: String?

    init(date: Date, uri: String?, statusCode: Int, domain: String, comment: String?, sessionID: String?) {
        _date = date
        _uri = uri
        _statusCode = statusCode
        _domain = domain
        _comment = comment
        _sessionID = sessionID
        super.init()
    }

    open var date: Date? { _date }
    open var uri: String? { _uri }
    open var serverAddress: String? { nil }
    open var playbackSessionID: String? { _sessionID }
    open var errorStatusCode: Int { _statusCode }
    open var errorDomain: String { _domain }
    open var errorComment: String? { _comment }
    /// Nil: `MediaPlayer` doesn't pass on the response's headers.
    open var allHTTPResponseHeaderFields: [String: String]? { nil }

    open func copy(with zone: NSZone? = nil) -> Any { self }

    var _fields: [String] {
        let (date, time) = _ExtendedLog.dateTime(_date)
        return [date, time, "-", _uri ?? "-", String(_statusCode), _domain, _comment ?? "-", _sessionID ?? "-"]
    }
}

enum _ExtendedLog {
    static func dateTime(_ date: Date?) -> (String, String) {
        guard let date else { return ("-", "-") }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "UTC")
        formatter.dateFormat = "yyyy-MM-dd"
        let day = formatter.string(from: date)
        formatter.dateFormat = "HH:mm:ss.SSS"
        return (day, formatter.string(from: date))
    }

    static func data(_ fields: [String], _ rows: [[String]]) -> Data? {
        var text = "#Version: 1.0\n#Software: AndroidKit\n#Fields: \(fields.joined(separator: " "))\n"
        for row in rows {
            text += row.map { $0.contains(" ") || $0.isEmpty ? "\"\($0.replacingOccurrences(of: "\"", with: "'"))\"" : $0 }
                .joined(separator: " ") + "\n"
        }
        return Data(text.utf8)
    }
}

/// What a player item records for its logs as it plays. Changed on the main thread, where player events arrive.
final class _PlaybackLogRecorder: @unchecked Sendable {
    private let lock = NSLock()
    private var access: [AVPlayerItemAccessLogEvent] = []
    private var errors: [AVPlayerItemErrorLogEvent] = []
    private var current: AVPlayerItemAccessLogEvent?
    private var loadStarted: Date?
    private var playingSince: Date?
    let sessionID = UUID().uuidString

    var accessLog: AVPlayerItemAccessLog? {
        lock.withLock {
            flushWatched()
            return access.isEmpty ? nil : AVPlayerItemAccessLog(_events: access.map { $0.copy() as! AVPlayerItemAccessLogEvent })
        }
    }

    var errorLog: AVPlayerItemErrorLog? { lock.withLock { errors.isEmpty ? nil : AVPlayerItemErrorLog(_events: errors) } }

    private func flushWatched() {
        if let since = playingSince, let current {
            let now = Date()
            current._durationWatched += now.timeIntervalSince(since)
            playingSince = now
        }
    }

    /// The item started loading into a player.
    func loading(uri: String, isLocal: Bool, isStream: Bool, offset: TimeInterval, bitRates: (video: Double, audio: Double)) -> AVPlayerItemAccessLogEvent {
        lock.withLock {
            flushWatched()
            playingSince = nil
            let event = AVPlayerItemAccessLogEvent()
            event._uri = uri
            event._playbackSessionID = sessionID
            event._playbackStartDate = Date()
            event._playbackStartOffset = offset
            event._playbackType = isLocal ? "File" : (isStream ? "LIVE" : "VOD")
            event._numberOfMediaRequests = 1
            event._averageVideoBitrate = bitRates.video
            event._averageAudioBitrate = bitRates.audio
            let total = max(0, bitRates.video) + max(0, bitRates.audio)
            event._indicatedBitrate = total > 0 ? total : -1
            access.append(event)
            current = event
            loadStarted = Date()
            return event
        }
    }

    func prepared(isLive: Bool) {
        lock.withLock {
            guard let current, let started = loadStarted else { return }
            current._startupTime = Date().timeIntervalSince(started)
            if isLive, current._playbackType == "VOD" { current._playbackType = "LIVE" }
            loadStarted = nil
        }
    }

    func playing(_ isPlaying: Bool) {
        lock.withLock {
            flushWatched()
            playingSince = isPlaying && current != nil ? (playingSince ?? Date()) : nil
        }
    }

    func stalled() { lock.withLock { current?._numberOfStalls += 1 } }

    func sought() { lock.withLock { current?._numberOfSeeks += 1 } }

    /// The item left its player.
    func ended() {
        lock.withLock {
            flushWatched()
            playingSince = nil
            current = nil
        }
    }

    func failed(uri: String?, what: Int, extra: Int, comment: String) -> AVPlayerItemErrorLogEvent {
        lock.withLock {
            flushWatched()
            playingSince = nil
            let event = AVPlayerItemErrorLogEvent(date: Date(), uri: uri, statusCode: extra != 0 ? extra : what,
                                                  domain: "android.media.MediaPlayer", comment: comment, sessionID: sessionID)
            errors.append(event)
            return event
        }
    }
}

extension AVPlayerItem {
    /// The item's access log, or nil before it has been loaded into a player.
    @available(*, deprecated, message: "Use fetchAccessLog(completionHandler:) instead")
    open func accessLog() -> AVPlayerItemAccessLog? { _log.accessLog }

    /// The item's error log, or nil while nothing has failed.
    @available(*, deprecated, message: "Use fetchErrorLog(completionHandler:) instead")
    open func errorLog() -> AVPlayerItemErrorLog? { _log.errorLog }

    open func fetchAccessLog(completionHandler: @escaping @Sendable (AVPlayerItemAccessLog?) -> Void) {
        let log = _log.accessLog
        DispatchQueue.global().async { completionHandler(log) }
    }

    open func fetchErrorLog(completionHandler: @escaping @Sendable (AVPlayerItemErrorLog?) -> Void) {
        let log = _log.errorLog
        DispatchQueue.global().async { completionHandler(log) }
    }
}
