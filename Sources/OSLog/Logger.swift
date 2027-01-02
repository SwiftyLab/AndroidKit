// `Logger`: writes messages for a subsystem and category at a level, to logcat on Android.

/// Writes log messages for a subsystem (usually the app's bundle identifier) and a category (the part of
/// the app).
///
/// On Android each message becomes a logcat line tagged with the subsystem (`OSLog` when it's empty),
/// reading `[category] message`, at the priority its level maps to (see ``OSLogType/androidPriority``).
/// Extend it with static members for the categories an app uses, as on Apple's platforms.
public struct Logger: Sendable {
    /// The subsystem the messages are tagged with.
    let subsystem: String
    /// The category each message is prefixed with.
    let category: String
    /// False for a logger made from ``OSLog/disabled``, which writes nothing.
    let isEnabled: Bool

    /// A logger for `category` within `subsystem`.
    public init(subsystem: String, category: String) {
        self.subsystem = subsystem
        self.category = category
        isEnabled = true
    }

    /// A logger that writes where `log` does.
    public init(_ logObj: OSLog) {
        let log = logObj
        subsystem = log.subsystem
        category = log.category
        isEnabled = log.isEnabled
    }

    /// A logger without a subsystem or category, tagged `OSLog` in logcat.
    public init() {
        self.init(subsystem: "", category: "")
    }

    /// Writes `message` at `level`.
    public func log(level: OSLogType, _ message: OSLogMessage) {
        _emit(type: level, subsystem: subsystem, category: category, enabled: isEnabled) {
            message.renderParts(revealingPrivateValues: OSLogSettings.revealsPrivateValues)
        }
    }

    /// A logger that writes nothing.
    public static var disabled: Logger { Logger(OSLog.disabled) }

    /// Whether a message at `type` would be written: false for ``disabled`` and for levels below
    /// ``OSLogSettings/minimumType``.
    public func isEnabled(type: OSLogType) -> Bool {
        isEnabled && type.severity >= OSLogSettings.minimumType.severity
    }

    /// Writes `message` at the default level.
    public func log(_ message: OSLogMessage) { log(level: .default, message) }

    /// Writes `message` at the debug level, like ``debug(_:)``.
    public func trace(_ message: OSLogMessage) { log(level: .debug, message) }

    /// Writes `message` at the debug level.
    public func debug(_ message: OSLogMessage) { log(level: .debug, message) }

    /// Writes `message` at the info level.
    public func info(_ message: OSLogMessage) { log(level: .info, message) }

    /// Writes `message` at the default level.
    public func notice(_ message: OSLogMessage) { log(level: .default, message) }

    /// Writes `message` at the error level, like ``error(_:)``.
    public func warning(_ message: OSLogMessage) { log(level: .error, message) }

    /// Writes `message` at the error level.
    public func error(_ message: OSLogMessage) { log(level: .error, message) }

    /// Writes `message` at the fault level, like ``fault(_:)``.
    public func critical(_ message: OSLogMessage) { log(level: .fault, message) }

    /// Writes `message` at the fault level.
    public func fault(_ message: OSLogMessage) { log(level: .fault, message) }
}
