// Why the app's earlier processes ended: what MetricKit turns into crash and hang diagnostics and termination
// counts. Android keeps them for the app (`ActivityManager.getHistoricalProcessExitReasons`, Android 11 and later),
// which only Java can read, so AndroidJNIServices provides them through JNI and NDKPlatform adopts
// `AppExitServicesProviding`. Without them MetricKit reports no diagnostics. `AppExitServices.override` takes
// precedence, for tests.

import Foundation

/// One ended process of the app, as Android's `ApplicationExitInfo` describes it.
public struct AppExitRecord: Equatable, Sendable {
    /// `ApplicationExitInfo.REASON_*`.
    public enum Reason: Int32, Sendable {
        case unknown = 0, exitSelf = 1, signaled = 2, lowMemory = 3, crash = 4, crashNative = 5, anr = 6
        case initializationFailure = 7, permissionChange = 8, excessiveResourceUsage = 9, userRequested = 10
        case userStopped = 11, dependencyDied = 12, other = 13, freezer = 14, packageStateChange = 15
        case packageUpdated = 16
    }

    /// When the process ended.
    public var timestamp: Date
    public var reason: Reason
    /// The exit status for `exitSelf`, the signal for `signaled` and `crashNative`.
    public var status: Int32
    /// `RunningAppProcessInfo.IMPORTANCE_*` when it ended: 100 foreground, 125 foreground service, 200 visible,
    /// higher is further in the background.
    public var importance: Int32
    /// The system's description, e.g. the exception of a Java crash.
    public var description: String?
    public var pid: Int32
    /// The resident set size when it ended, in kilobytes, or 0 when unknown.
    public var rssKilobytes: Int64
    /// The process's name (the package name for the main process).
    public var processName: String?

    public init(timestamp: Date, reason: Reason, status: Int32 = 0, importance: Int32 = 100, description: String? = nil,
                pid: Int32 = 0, rssKilobytes: Int64 = 0, processName: String? = nil) {
        self.timestamp = timestamp
        self.reason = reason
        self.status = status
        self.importance = importance
        self.description = description
        self.pid = pid
        self.rssKilobytes = rssKilobytes
        self.processName = processName
    }

    /// Whether the app was in the foreground (visible, or a foreground service) when it ended.
    public var wasForeground: Bool { importance <= 200 }
}

public protocol AppExitService: AnyObject {
    /// The app's ended processes Android still keeps, newest first.
    func exitRecords() -> [AppExitRecord]
}

/// A platform that knows why the app's earlier processes ended.
public protocol AppExitServicesProviding: AnyObject {
    var appExits: (any AppExitService)? { get }
}

/// Where MetricKit finds the exit records: the override (tests), else `Platforms.current` when it adopts
/// `AppExitServicesProviding`. Read on the main thread.
public enum AppExitServices {
    nonisolated(unsafe) public static var override: (any AppExitService)?

    public static var current: (any AppExitService)? {
        override ?? (Platforms.current as? any AppExitServicesProviding)?.appExits
    }
}
