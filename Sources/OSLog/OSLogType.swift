// Log levels, and the logcat priority each is written at.

/// How important a log message is.
///
/// The raw values are the ones Apple's platforms use, so code that stores or compares them keeps working.
/// On Android each level is written at a logcat priority (see ``androidPriority``).
public struct OSLogType: RawRepresentable, Hashable, Sendable, CustomStringConvertible {
    public var rawValue: UInt8

    public init(rawValue: UInt8) { self.rawValue = rawValue }

    /// The level with the raw value `rawValue`.
    public init(_ rawValue: UInt8) { self.rawValue = rawValue }

    /// The level for messages without a more specific one (`Logger.notice` and `Logger.log`).
    public static let `default` = OSLogType(rawValue: 0x00)
    /// Information that helps when troubleshooting.
    public static let info = OSLogType(rawValue: 0x01)
    /// Detailed information for development.
    public static let debug = OSLogType(rawValue: 0x02)
    /// Something went wrong in the process.
    public static let error = OSLogType(rawValue: 0x10)
    /// A bug or an unexpected state the code can't recover from well.
    public static let fault = OSLogType(rawValue: 0x11)

    public var description: String {
        switch self {
        case .debug: "debug"
        case .info: "info"
        case .default: "default"
        case .error: "error"
        case .fault: "fault"
        default: "OSLogType(\(rawValue))"
        }
    }

    /// Orders the levels from least to most important, for ``OSLogSettings/minimumType``. Unknown raw
    /// values count as `default`.
    var severity: Int {
        switch self {
        case .debug: 0
        case .info: 1
        case .error: 3
        case .fault: 4
        default: 2
        }
    }

    /// The `android_LogPriority` this level is written at.
    ///
    /// `debug` is DEBUG (3); `info` and `default` are INFO (4); `error` is ERROR (6); `fault` is FATAL (7).
    /// Writing a FATAL line doesn't end the process: only the NDK's assertion functions do that.
    public var androidPriority: Int32 {
        switch self {
        case .debug: 3
        case .info, .default: 4
        case .error: 6
        case .fault: 7
        default: rawValue >= 0x10 ? 6 : 4
        }
    }
}
